#' Generate Raw STUDCOMP Data
#'
#' Generate Raw STUDCOMP based on `STUDCOMP.yaml` from `gsm.mapping`.
#'
#' @inheritParams Raw_STUDY
#' @returns a data.frame pertaining to the raw dataset plugged into `STUDCOMP.yaml`
#' @family internal
#' @keywords internal
#' @noRd

Raw_STUDCOMP <- function(data, previous_data, spec, startDate, ...) {
  # Function body for Raw_SDRGCOMP
  inps <- list(...)

  curr_spec <- spec$Raw_STUDCOMP

  if ("Raw_STUDCOMP" %in% names(previous_data)) {
    dataset <- previous_data$Raw_STUDCOMP
    previous_row_num <- nrow(dataset)
  } else {
    dataset <- NULL
    previous_row_num <- 0
  }

  n <- inps$n - previous_row_num
  # Appended Confirmed non-starter rows can push previous data past the target.
  if (n <= 0) {
    return(dataset)
  }

  if (all(c("subjid", "invid") %in% names(curr_spec))) {
    curr_spec$subjid_invid_unique <- list(required = TRUE)
    curr_spec$subjid <- NULL
    curr_spec$invid <- NULL
  }

  args <- list(
    subjid_invid_unique = list(
      n,
      data$Raw_SUBJ,
      previous_data$Raw_STUDCOMP,
      replace = FALSE
    ),
    studyid = list(n, data$Raw_STUDY$protocol_number[[1]]),
    default = list(n, startDate)
  )

  res <- add_new_var_data(dataset, curr_spec, args, spec$Raw_STUDCOMP, ...)

  return(res)
}

Raw_StudyCompletion <- function(
  data,
  previous_data,
  spec,
  startDate = Sys.Date(),
  ...
) {
  # Function body for Raw_StudyCompletion
  inps <- list(...)

  curr_spec <- spec$Raw_StudyCompletion

  if ("Raw_StudyCompletion" %in% names(previous_data)) {
    dataset <- previous_data$Raw_StudyCompletion
    previous_row_num <- nrow(dataset)
  } else {
    dataset <- NULL
    previous_row_num <- 0
  }

  n <- inps$n - previous_row_num
  if (n == 0) {
    return(dataset)
  }

  args <- list(
    subjid = list(n, data$Raw_SUBJ$subjid, replace = FALSE),
    default = list(n, startDate)
  )

  res <- add_new_var_data(
    dataset,
    curr_spec,
    args,
    spec$Raw_StudyCompletion,
    ...
  )

  return(res)
}

subjid_invid_unique <- function(
  n,
  Raw_SUBJ_data,
  previous_STUDCOMP_data,
  replace = TRUE,
  ...
) {
  eligible_subj_data <- Raw_SUBJ_data[
    !(Raw_SUBJ_data$subjid %in% previous_STUDCOMP_data$subjid),
    c("subjid", "invid")
  ]
  res <- eligible_subj_data[
    sample(nrow(eligible_subj_data), n, replace = replace),
    c("subjid", "invid")
  ]
  return(list(
    subjid = res$subjid,
    invid = res$invid
  ))
}

compyn <- function(n, ...) {
  # Function body for compyn
  sample(c(NA, "N", "Y"), size = n, prob = c(0.7, 0.1, 0.2), replace = TRUE)
}

compreas <- function(n, ...) {
  sample(
    c(
      "",
      "Lost to Follow-Up",
      "Death",
      "Withdrew Consent",
      "Physician Decision"
    ),
    size = n,
    prob = c(0.8, 0.05, 0.05, 0.05, 0.05),
    replace = TRUE
  )
}

completion_date <- function(n, ...) {
  rep(as.Date(Sys.Date()), n)
}

#' Align study completion with IP non-starter status
#'
#' Adds missing Confirmed records with `compyn = "N"`, clears Potential
#' completion values, and repairs reasons and timestamps without RNG draws.
#' Frames whose columns carry `source_col` names pass through unchanged.
#'
#' @param studcomp A `Raw_STUDCOMP` frame, or `NULL`.
#' @param subj The snapshot's `Raw_SUBJ` after [apply_ipns_derivations()].
#' @param endDate Snapshot date.
#' @param nConsentWithdrawnShare Share of replacement Confirmed reasons set
#'   to "Withdrew Consent".
#' @param nOtherShare Share of replacement Confirmed reasons set to
#'   "Physician Decision" (a "Study Discontinuation: Other" disposition).
#'   Remaining reasons are "Lost to Follow-Up".
#' @param allow_death Whether "Death" may remain a completion reason. Set to
#'   `FALSE` when no `Raw_Death` records are generated (`death_rate = 0`), so
#'   every "Death" reason is replaced with a non-death reason.
#' @returns Aligned `studcomp`, including missing Confirmed records, or `NULL`.
#' @keywords internal
#' @noRd
apply_ipns_studcomp <- function(
  studcomp,
  subj,
  endDate,
  nConsentWithdrawnShare = 0.3,
  nOtherShare = 0.2,
  allow_death = TRUE
) {
  if (
    !all(
      c("subjid", "compyn", "compreas", "mincreated_dts") %in% names(studcomp)
    ) ||
      !("drv_ip_nonstarter_status" %in% names(subj))
  ) {
    return(studcomp)
  }

  confirmed <- subj$subjid[
    subj$drv_ip_nonstarter_status %in% "Confirmed Non-Starter"
  ]
  missing <- setdiff(confirmed, studcomp$subjid)
  if (length(missing) > 0) {
    studcomp <- dplyr::bind_rows(
      studcomp,
      subj[match(missing, subj$subjid), c("studyid", "invid", "subjid")]
    )
  }

  i <- match(studcomp$subjid, subj$subjid)
  status <- subj$drv_ip_nonstarter_status[i]
  id <- as.integer(sub("^S", "", studcomp$subjid))
  blank <- is.na(studcomp$compreas) | studcomp$compreas == ""
  confirmed <- status %in% "Confirmed Non-Starter"
  potential <- grepl("^Potential", status)
  dosed <- status %in% "Dosed"

  # complete_death() turns a "Death" reason into a death record, so a
  # never-dosed subject never gets one.
  studcomp$compyn[confirmed] <- "N"
  fix <- confirmed & (blank | studcomp$compreas %in% "Death")
  bucket <- (id[fix] %/% 1000L) %% 100L
  studcomp$compreas[fix] <- dplyr::case_when(
    bucket < round(nConsentWithdrawnShare * 100) ~ "Withdrew Consent",
    bucket >= 100 - round(nOtherShare * 100) ~ "Physician Decision",
    TRUE ~ "Lost to Follow-Up"
  )

  studcomp$compyn[potential] <- NA_character_
  studcomp$compreas[potential] <- ""

  fix <- dosed & studcomp$compyn %in% "N" & blank
  # "Physician Decision" yields the "Study Discontinuation: Other" disposition.
  reasons <- c(
    "Lost to Follow-Up",
    "Death",
    "Withdrew Consent",
    "Physician Decision"
  )
  studcomp$compreas[fix] <- reasons[(id[fix] %/% 10L) %% 4L + 1L]
  # With death_rate = 0 there is no Raw_Death record to back a "Death" reason.
  if (!allow_death) {
    fix <- studcomp$compreas %in% "Death"
    studcomp$compreas[fix] <- setdiff(reasons, "Death")[
      (id[fix] %/% 10L) %% 3L + 1L
    ]
  }
  studcomp$compreas[dosed & !(studcomp$compyn %in% "N")] <- ""

  anchor <- dplyr::coalesce(
    subj$drv_ip_first_dose_dt[i],
    subj$drv_enrollment_dt[i]
  )
  created <- as.Date(studcomp$mincreated_dts)
  fix <- !is.na(status) &
    (is.na(created) | created < anchor | created > as.Date(endDate))
  studcomp$mincreated_dts[fix] <- as.POSIXct(pmin(
    anchor[fix] + id[fix] %% 15L,
    as.Date(endDate)
  ))

  studcomp
}
