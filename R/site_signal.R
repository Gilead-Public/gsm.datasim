# DEMO-ONLY site-level signal (demo/cod-e2e) --------------------------------
#
# Everything in this file is inert unless a caller passes `site_signal` to
# create_longitudinal_study() (or a portfolio helper). Defaults are unchanged.
# It is a lightweight stand-in for the scenario specs proposed in
# Gilead-BioStats/gsm.roadmap#693 (level 2: per-group distribution targets):
# each metric gets its own deterministic set of outlier sites whose event rate
# is a multiple of the rate at the remaining sites.

.site_signal_metrics <- c(
  "ae",
  "pd",
  "discontinuation",
  "death",
  "screen_failure",
  "ineligible"
)

#' Default site-level signal settings
#'
#' DEMO-ONLY. Returns the settings used when `site_signal = TRUE` is passed to
#' [create_longitudinal_study()]. See the `site_signal` argument there.
#'
#' @returns A named list: `dPctOutlier` (share of sites flagged as outliers,
#'   drawn independently per metric), one rate multiplier per metric (`ae`,
#'   `pd`, `discontinuation`, `death`, `screen_failure`, `ineligible`), and
#'   `dDeathRate` (cumulative share of randomized participants who die).
#'
#' @examples
#' default_site_signal()
#'
#' @export
default_site_signal <- function() {
  list(
    dPctOutlier = 0.1,
    ae = 2.5,
    pd = 2.5,
    discontinuation = 3,
    death = 3,
    screen_failure = 2,
    ineligible = 3,
    dDeathRate = 0.04
  )
}

normalize_site_signal <- function(site_signal) {
  if (is.null(site_signal) || isFALSE(site_signal)) {
    return(NULL)
  }
  if (isTRUE(site_signal)) {
    return(default_site_signal())
  }
  if (!is.list(site_signal) || is.null(names(site_signal))) {
    stop("`site_signal` must be NULL, TRUE, or a named list")
  }
  unknown <- setdiff(names(site_signal), names(default_site_signal()))
  if (length(unknown) > 0) {
    stop(
      "Unknown `site_signal` field(s): ",
      paste(unknown, collapse = ", "),
      ". Valid fields: ",
      paste(names(default_site_signal()), collapse = ", ")
    )
  }
  out <- utils::modifyList(default_site_signal(), site_signal)
  bad <- !vapply(
    out,
    function(x) is.numeric(x) && length(x) == 1 && !is.na(x) && x >= 0,
    logical(1)
  )
  if (any(bad)) {
    stop(
      "`site_signal` fields must be single non-negative numbers: ",
      paste(names(out)[bad], collapse = ", ")
    )
  }
  if (out$dPctOutlier > 1 || out$dDeathRate > 1) {
    stop("`site_signal$dPctOutlier` and `$dDeathRate` must be in [0, 1]")
  }
  out
}

# Site roster in first-appearance order, which is append-only across snapshots.
.site_signal_roster <- function(data) {
  sites <- c(
    if (!is.null(data$Raw_SITE)) as.character(data$Raw_SITE$pi_number),
    if (!is.null(data$Raw_SUBJ)) as.character(data$Raw_SUBJ$invid)
  )
  unique(sites[!is.na(sites)])
}

# Named list: metric -> character vector of outlier site IDs. Allocation is
# keyed by study and metric, so bands are stable across snapshots and do not
# consume the ambient RNG.
site_signal_outliers <- function(data, site_signal, study_id, total_sites) {
  roster <- .site_signal_roster(data)
  stats::setNames(
    lapply(.site_signal_metrics, function(metric) {
      if (length(roster) == 0 || site_signal[[metric]] == 1) {
        return(character(0))
      }
      bands <- allocate_site_risk(
        roster,
        dPctRed = site_signal$dPctOutlier,
        dPctAmber = 0,
        nTotalSites = total_sites,
        strSeedKey = paste("site_signal", study_id, metric, sep = ":")
      )
      names(bands)[bands == "red"]
    }),
    .site_signal_metrics
  )
}

.subject_sites <- function(subj, subjids) {
  subj$invid[match(subjids, subj$subjid)]
}

# Sample subjects with weight `multiplier` at outlier sites and 1 elsewhere.
.weighted_subjects <- function(candidates, sites, outliers, multiplier, n,
                               replace = TRUE) {
  if (length(candidates) == 0 || n <= 0) {
    return(character(0))
  }
  if (!replace) {
    n <- min(n, length(candidates))
  }
  w <- ifelse(sites %in% outliers, multiplier, 1)
  if (sum(w) == 0) {
    w <- rep(1, length(candidates))
  }
  candidates[sample.int(length(candidates), n, replace = replace, prob = w)]
}

.new_rows <- function(df, previous) {
  if (is.null(df) || nrow(df) == 0) {
    return(integer(0))
  }
  n_prev <- if (is.null(previous)) 0L else nrow(previous)
  if (nrow(df) <= n_prev) {
    return(integer(0))
  }
  seq.int(n_prev + 1L, nrow(df))
}

# Screen failures: flip new enrollment rows at outlier sites to "N" so the
# screen-failure rate there is ~`screen_failure` times the baseline. Runs
# before the Raw_ENROLL -> Raw_SUBJ upsert.
apply_site_signal_enroll <- function(data, previous_data, site_signal,
                                     outliers) {
  enroll <- data$Raw_ENROLL
  idx <- .new_rows(enroll, previous_data$Raw_ENROLL)
  sites <- outliers$screen_failure
  if (length(idx) == 0 || length(sites) == 0) {
    return(enroll)
  }
  base <- mean(enroll$enrollyn %in% "N")
  target <- min(0.85, base * site_signal$screen_failure)
  p_flip <- if (base >= 1) 0 else max(0, (target - base) / (1 - base))
  at_outlier <- idx[enroll$invid[idx] %in% sites & enroll$enrollyn[idx] %in% "Y"]
  flip <- at_outlier[stats::runif(length(at_outlier)) < p_flip]
  enroll$enrollyn[flip] <- "N"
  enroll
}

# Per-subject treatment-discontinuation share for apply_ptd_derivations().
site_signal_ptd_share <- function(subj, site_signal, outliers,
                                  base_share = 0.3) {
  ifelse(
    subj$invid %in% outliers$discontinuation,
    min(0.9, base_share * site_signal$discontinuation),
    base_share
  )
}

.site_signal_sample <- function(values, prob, n) {
  sample(values, n, replace = TRUE, prob = prob)
}

# Demo dispositions for new Raw_STUDCOMP rows: enrolled subjects only, weighted
# toward discontinuation-outlier sites, with a mix that exercises every
# drv_study_disposition category. Withdrawals get a matching Raw_Consents
# record so they derive to "Withdrawal by Participant".
apply_site_signal_studcomp <- function(data, previous_data, site_signal,
                                       outliers, start_date, end_date) {
  comp <- data$Raw_STUDCOMP
  subj <- data$Raw_SUBJ
  idx <- .new_rows(comp, previous_data$Raw_STUDCOMP)
  if (length(idx) == 0 || is.null(subj)) {
    return(data)
  }
  enrolled <- subj$subjid[subj$enrollyn %in% "Y"]
  candidates <- setdiff(enrolled, comp$subjid[-idx])
  picked <- .weighted_subjects(
    candidates,
    .subject_sites(subj, candidates),
    outliers$discontinuation,
    site_signal$discontinuation,
    length(idx),
    replace = FALSE
  )
  if (length(picked) < length(idx)) {
    drop <- idx[seq.int(length(picked) + 1L, length(idx))]
    comp <- comp[-drop, , drop = FALSE]
    idx <- idx[seq_along(picked)]
  }
  if (length(idx) == 0) {
    data$Raw_STUDCOMP <- comp
    return(data)
  }
  comp$subjid[idx] <- picked
  if ("invid" %in% names(comp)) {
    comp$invid[idx] <- .subject_sites(subj, picked)
  }
  outcome <- .site_signal_sample(
    c(
      "ongoing",
      "Study Completion",
      "Withdrew Consent",
      "Lost to Follow-Up",
      "Physician Decision",
      "Adverse Event",
      "Other"
    ),
    c(0.30, 0.15, 0.20, 0.13, 0.08, 0.08, 0.06),
    length(idx)
  )
  comp$compyn[idx] <- dplyr::case_when(
    outcome == "ongoing" ~ NA_character_,
    outcome == "Study Completion" ~ "Y",
    TRUE ~ "N"
  )
  comp$compreas[idx] <- ifelse(
    outcome %in% c("ongoing", "Study Completion"),
    "",
    outcome
  )
  data$Raw_STUDCOMP <- comp

  withdrew <- picked[outcome == "Withdrew Consent"]
  if (length(withdrew) > 0 && !is.null(data$Raw_Consents)) {
    span <- max(0L, as.integer(as.Date(end_date) - as.Date(start_date)))
    data$Raw_Consents <- dplyr::bind_rows(
      data$Raw_Consents,
      data.frame(
        studyid = subj$studyid[match(withdrew, subj$subjid)],
        subjid = withdrew,
        cons_dt = as.Date(start_date) + sample.int(span + 1L, length(withdrew),
                                                   replace = TRUE) - 1L,
        constype = "WITHDRAWAL OF CONSENT",
        conscat = "MAIN STUDY CONSENT",
        stringsAsFactors = FALSE
      )
    )
  }
  data
}

# Reassign the subjects of new event rows (AE, PD) toward outlier sites, and
# relabel a share of new PDs as "Stratification error".
apply_site_signal_events <- function(data, previous_data, site_signal,
                                     outliers) {
  subj <- data$Raw_SUBJ
  if (is.null(subj)) {
    return(data)
  }
  enrolled <- subj$subjid[subj$enrollyn %in% "Y"]
  enrolled_sites <- .subject_sites(subj, enrolled)

  idx <- .new_rows(data$Raw_AE, previous_data$Raw_AE)
  if (length(idx) > 0 && length(enrolled) > 0) {
    data$Raw_AE$subjid[idx] <- .weighted_subjects(
      enrolled, enrolled_sites, outliers$ae, site_signal$ae, length(idx)
    )
  }

  pd <- data$Raw_PD
  idx <- .new_rows(pd, previous_data$Raw_PD)
  subj_col <- intersect(c("subjectenrollmentnumber", "subjid"), names(pd))[1]
  if (length(idx) > 0 && length(enrolled) > 0 && !is.na(subj_col)) {
    pd[[subj_col]][idx] <- .weighted_subjects(
      enrolled, enrolled_sites, outliers$pd, site_signal$pd, length(idx)
    )
    cat_col <- intersect(c("crocategory", "dvdecod"), names(pd))[1]
    if (!is.na(cat_col)) {
      strat <- idx[stats::runif(length(idx)) < 0.08]
      pd[[cat_col]][strat] <- "Stratification error"
      if ("deemedimportant" %in% names(pd)) {
        pd$deemedimportant[strat] <- ifelse(
          stats::runif(length(strat)) < 0.7, "Yes", "No"
        )
      }
    }
    data$Raw_PD <- pd
  }
  data
}

# Deaths: top up to `dDeathRate` of randomized participants, pick subjects
# weighted toward death-outlier sites, and time each new death relative to
# randomization (1-30, 31-90, or >90 days) so death_dy windows are populated.
apply_site_signal_deaths <- function(data, previous_data, site_signal,
                                     outliers, end_date) {
  death <- data$Raw_Death
  rand <- data$Raw_Randomization
  subj <- data$Raw_SUBJ
  if (is.null(death) || is.null(rand) || nrow(rand) == 0 || is.null(subj)) {
    return(data)
  }
  end_date <- as.Date(end_date)
  n_prev <- if (is.null(previous_data$Raw_Death)) 0L else
    nrow(previous_data$Raw_Death)
  n_prev <- min(n_prev, nrow(death))
  kept <- death[seq_len(n_prev), , drop = FALSE]

  rand <- rand[!is.na(rand$rgmn_dt) & as.Date(rand$rgmn_dt) < end_date, ]
  rand <- rand[rand$subjid %in% subj$subjid[subj$enrollyn %in% "Y"], ]
  rand <- rand[!(rand$subjid %in% kept$subjid), ]
  target <- max(
    nrow(death) - n_prev,
    ceiling(site_signal$dDeathRate * length(unique(c(rand$subjid, kept$subjid)))) -
      n_prev
  )
  if (target <= 0 || nrow(rand) == 0) {
    data$Raw_Death <- kept
    return(data)
  }
  picked <- .weighted_subjects(
    rand$subjid,
    .subject_sites(subj, rand$subjid),
    outliers$death,
    site_signal$death,
    target,
    replace = FALSE
  )
  rgmn <- as.Date(rand$rgmn_dt[match(picked, rand$subjid)])
  room <- as.integer(end_date - rgmn)
  bucket <- .site_signal_sample(1:3, c(0.4, 0.35, 0.25), length(picked))
  lo <- c(1L, 31L, 91L)[bucket]
  hi <- c(30L, 90L, 365L)[bucket]
  hi <- pmax(1L, pmin(hi, room))
  lo <- pmin(lo, hi)
  offset <- lo + floor(stats::runif(length(picked)) * (hi - lo + 1L))
  new_rows <- data.frame(
    studyid = subj$studyid[match(picked, subj$subjid)],
    subjid = picked,
    death_dt = rgmn + offset,
    deathcls = .site_signal_sample(
      c(
        "Progressive Disease",
        "Adverse Event",
        "Disease Recurrence",
        "Not related to disease",
        "Related to long-term follow-up and not related to study drug"
      ),
      c(0.35, 0.30, 0.10, 0.15, 0.10),
      length(picked)
    ),
    stringsAsFactors = FALSE
  )
  new_rows <- new_rows[, intersect(names(new_rows), names(death)), drop = FALSE]
  data$Raw_Death <- dplyr::bind_rows(kept, new_rows)
  data
}

# Ineligibility: give a share of enrolled subjects at ineligibility-outlier
# sites an I/E violation. Raw_IE holds one row per subject (its generator
# relies on that), so existing rows are flipped to a violation and only
# subjects without a row get a new one. Raw_IE is re-sampled every snapshot,
# so this runs after that step.
apply_site_signal_ie <- function(data, site_signal, outliers) {
  ie <- data$Raw_IE
  subj <- data$Raw_SUBJ
  sites <- outliers$ineligible
  if (is.null(ie) || is.null(subj) || length(sites) == 0) {
    return(data)
  }
  enrolled <- subj[subj$enrollyn %in% "Y", c("studyid", "subjid", "invid")]
  if (nrow(enrolled) == 0) {
    return(data)
  }
  is_excl_row <- grepl("excl", ie$ietestcd, ignore.case = TRUE)
  violation <- (is_excl_row & ie$ieorres %in% "Yes") |
    (!is_excl_row & ie$ieorres %in% "No")
  base <- mean(enrolled$subjid %in% ie$subjid[violation])
  target <- min(0.8, max(base, 0.05) * site_signal$ineligible)
  pool <- enrolled[
    enrolled$invid %in% sites & !(enrolled$subjid %in% ie$subjid[violation]),
  ]
  n_add <- round(max(0, target - base) * nrow(pool))
  if (n_add == 0) {
    return(data)
  }
  pool <- pool[sample.int(nrow(pool), n_add), ]

  flip <- which(ie$subjid %in% pool$subjid)
  ie$ieorres[flip] <- ifelse(is_excl_row[flip], "Yes", "No")

  absent <- pool[!(pool$subjid %in% ie$subjid), ]
  if (nrow(absent) > 0) {
    is_excl <- stats::runif(nrow(absent)) < 0.5
    code <- paste0(
      ifelse(is_excl, "excl", "incl"),
      sample.int(10, nrow(absent), TRUE)
    )
    new_rows <- data.frame(
      studyid = absent$studyid,
      subjid = absent$subjid,
      tiver = "A1",
      ietestcd = code,
      ietest = code,
      ieorres = ifelse(is_excl, "Yes", "No"),
      iecat = ifelse(is_excl, "Exclusion", "Inclusion"),
      stringsAsFactors = FALSE
    )
    new_rows <- new_rows[, intersect(names(new_rows), names(ie)), drop = FALSE]
    ie <- dplyr::bind_rows(ie, new_rows)
  }
  data$Raw_IE <- ie
  data
}

# DEMO-ONLY screen-failure reason (gsm.mapping#179 has no upstream product).
# Deterministic from subjid so it neither consumes RNG nor changes between
# snapshots. Only populated when the installed gsm.mapping spec requests
# `sf_reason` (gsm.mapping demo/cod-e2e).
.sf_reason_values <- c(
  "Inclusion/Exclusion criteria not met",
  "Inclusion/Exclusion criteria not met",
  "Inclusion/Exclusion criteria not met",
  "Inclusion/Exclusion criteria not met",
  "Inclusion/Exclusion criteria not met",
  "Withdrew consent",
  "Withdrew consent",
  "Lost to follow-up",
  "Other",
  "Other"
)

apply_sf_reason <- function(enroll) {
  if (is.null(enroll) || !("sf_reason" %in% names(enroll))) {
    return(enroll)
  }
  k <- suppressWarnings(as.integer(sub("^\\D*", "", enroll$subjid)))
  k[is.na(k)] <- 0L
  enroll$sf_reason <- ifelse(
    enroll$enrollyn %in% "N",
    .sf_reason_values[(k %/% 7L) %% length(.sf_reason_values) + 1L],
    NA_character_
  )
  enroll
}

# Placeholder generator so the spec column does not fall back to a random
# type-based draw (which would consume RNG); apply_sf_reason() fills it.
sf_reason <- function(n, ...) rep(NA_character_, n)

# Overwrite Raw_STUDY columns in every snapshot with caller-supplied values.
apply_study_attributes <- function(raw_data, study_attributes) {
  if (is.null(study_attributes) || length(study_attributes) == 0) {
    return(raw_data)
  }
  if (!is.list(study_attributes) || is.null(names(study_attributes)) ||
    any(names(study_attributes) == "")) {
    stop("`study_attributes` must be a fully named list")
  }
  lapply(raw_data, function(snapshot) {
    if (!is.null(snapshot$Raw_STUDY)) {
      for (col in names(study_attributes)) {
        snapshot$Raw_STUDY[[col]] <- study_attributes[[col]]
      }
    }
    snapshot
  })
}
