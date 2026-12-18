Raw_Death <- function(data, previous_data, spec, startDate, ...) {
  inps <- list(...)

  curr_spec <- spec$Raw_Death

  if ("Raw_Death" %in% names(previous_data)) {
    dataset <- previous_data$Raw_Death
    previous_row_num <- nrow(dataset)
  } else {
    dataset <- NULL
    previous_row_num <- 0
  }

  n <- inps$n - previous_row_num
  if (n <= 0) {
    return(dataset)
  }

  if (all(c("death_dt") %in% names(curr_spec))) {
    curr_spec$death_dt <- list(required = TRUE)
  }

  args <- list(
    subjid = list(
      n,
      external_subjid = setdiff(data$Raw_SUBJ$subjid, dataset$subjid),
      replace = FALSE
    ),
    studyid = list(n, data$Raw_STUDY$protocol_number[[1]]),
    death_dt = list(n, startDate),
    deathcls = list(n),
    default = list(n)
  )

  res <- add_new_var_data(dataset, curr_spec, args, spec$Raw_Death, ...)

  return(res)
}

death_dt <- function(n, start_date, ...) {
  as.Date(sample(
    seq(from = start_date, to = start_date + 27, by = 1),
    n,
    replace = TRUE
  ))
}

deathcls <- function(n, ...) {
  sample(
    c(
      "Progressive Disease",
      "Adverse Event",
      "Disease Recurrence",
      "Not related to disease",
      "Related to long-term follow-up and not related to study drug"
    ),
    size = n,
    prob = c(0.40, 0.25, 0.15, 0.10, 0.10),
    replace = TRUE
  )
}

# Keep completion reasons and the configured cumulative death count consistent.
.reconcile_death_records <- function(death, studcomp, subj, n_previous = 0L) {
  if (
    is.null(death) || is.null(studcomp) || is.null(subj) ||
      !("subjid" %in% names(death)) ||
      !all(c("subjid", "compyn", "compreas") %in% names(studcomp)) ||
      !all(c("subjid", "enrollyn") %in% names(subj))
  ) {
    return(list(death = death, studcomp = studcomp))
  }
  eligible <- as.character(subj$subjid[subj$enrollyn %in% "Y"])
  required <- unique(as.character(studcomp$subjid[
    studcomp$compyn %in% "N" & studcomp$compreas %in% "Death" &
      studcomp$subjid %in% eligible
  ]))
  needed <- setdiff(required, as.character(death$subjid))
  slots <- which(seq_len(nrow(death)) > n_previous &
    !(as.character(death$subjid) %in% required))
  count <- min(length(needed), length(slots))
  if (count > 0L) {
    death$subjid[slots[seq_len(count)]] <- needed[seq_len(count)]
  }
  unbacked <- setdiff(required, as.character(death$subjid))
  studcomp$compreas[
    studcomp$subjid %in% unbacked & studcomp$compyn %in% "N" &
      studcomp$compreas %in% "Death"
  ] <- "Physician Decision"
  list(death = death, studcomp = studcomp)
}

#' Time deaths relative to enrollment
#'
#' `death_dt()` draws dates within the snapshot window independently of
#' enrollment, so deaths can precede enrollment and none fall 31-90 days
#' after it. This dates each death added in the current snapshot from the
#' subject's enrollment, without RNG draws. Every third death record (by row
#' position) is moved to the lowest-numbered enrolled subject without a death
#' who has been enrolled at least 31 days, and dated 31-90 days after
#' enrollment. The others are dated 1-30 days after enrollment. Dates never
#' pass `endDate`. Deaths of subjects who are not enrolled keep their date,
#' and a third death keeps its subject when nobody has been enrolled 31 days.
#'
#' When `studcomp` is given, each enrolled subject whose study completion
#' reason is "Death" but who has no death record gets one appended, dated
#' 1-30 days after enrollment, so the disposition derivation can confirm it.
#'
#' @param death A `Raw_Death` frame with `subjid` and a Date `death_dt`, or
#'   `NULL`.
#' @param subj The snapshot's `Raw_SUBJ` with `subjid`, `enrollyn` and
#'   `drv_enrollment_dt` (or `enrolldt`).
#' @param endDate Snapshot date.
#' @param n_previous Number of leading rows carried over from the previous
#'   snapshot; they are left unchanged.
#' @param studcomp Optional `Raw_STUDCOMP` with `subjid`, `compyn` and
#'   `compreas`.
#' @returns `death` with re-timed rows, or unchanged when it cannot be aligned.
#' @keywords internal
#' @noRd
apply_death_timing <- function(death, subj, endDate, n_previous = 0L,
                               studcomp = NULL) {
  enrl_col <- intersect(c("drv_enrollment_dt", "enrolldt"), names(subj))
  if (
    is.null(death) || nrow(death) == 0 ||
      !all(c("subjid", "death_dt") %in% names(death)) ||
      !inherits(death$death_dt, "Date") ||
      is.null(subj) || length(enrl_col) == 0 ||
      !all(c("subjid", "enrollyn") %in% names(subj))
  ) {
    return(death)
  }

  endDate <- as.Date(endDate)
  enrl_dt <- as.Date(subj[[enrl_col[[1]]]])
  enrl_dt[!(subj$enrollyn %in% "Y")] <- as.Date(NA)
  subj_id <- as.character(subj$subjid)
  num_id <- function(x) suppressWarnings(as.integer(gsub("\\D", "", x)))

  # Subjects enrolled at least 31 days who have not died, lowest id first.
  avail_all <- as.integer(endDate - enrl_dt) + 1L
  pool <- subj_id[!is.na(avail_all) & avail_all >= 31L]
  pool <- setdiff(pool, as.character(death$subjid))
  pool <- pool[order(num_id(pool))]
  required <- if (!is.null(studcomp) &&
      all(c("subjid", "compyn", "compreas") %in% names(studcomp))) {
    as.character(studcomp$subjid[
      studcomp$compyn %in% "N" & studcomp$compreas %in% "Death"
    ])
  } else {
    character()
  }
  required_hits <- match(required, subj_id)
  required <- required[
    !is.na(required_hits) & !is.na(avail_all[required_hits]) &
      avail_all[required_hits] >= 1L
  ]

  for (i in seq_len(nrow(death))[seq_len(nrow(death)) > n_previous]) {
    late <- i %% 3L == 0L && length(pool) > 0 &&
      !(as.character(death$subjid[[i]]) %in% required)
    if (late) {
      death$subjid[[i]] <- pool[[1]]
      pool <- pool[-1]
    }
    hit <- match(as.character(death$subjid[[i]]), subj_id)
    avail <- avail_all[hit]
    if (is.na(avail) || avail < 1L) {
      next
    }
    id <- num_id(death$subjid[[i]])
    id <- if (is.na(id)) i else id
    offset <- if (late) {
      31L + id %% (min(90L, avail) - 30L)
    } else {
      1L + id %% min(30L, avail)
    }
    death$death_dt[[i]] <- enrl_dt[[hit]] + offset - 1L
  }

  if (!is.null(studcomp) && all(c("subjid", "compyn", "compreas") %in% names(studcomp))) {
    reported <- as.character(studcomp$subjid[
      studcomp$compyn %in% "N" & studcomp$compreas %in% "Death"
    ])
    hit <- match(reported, subj_id)
    keep <- !is.na(hit) & !is.na(avail_all[hit]) & avail_all[hit] >= 1L &
      !(reported %in% as.character(death$subjid))
    reported <- unique(reported[keep])
    if (length(reported) > 0) {
      hit <- match(reported, subj_id)
      added <- death[rep(nrow(death), length(reported)), , drop = FALSE]
      added$subjid <- reported
      id <- num_id(reported)
      id[is.na(id)] <- seq_along(reported)[is.na(id)]
      added$death_dt <- enrl_dt[hit] + id %% pmin(30L, avail_all[hit])
      death <- rbind(death, added)
      rownames(death) <- NULL
    }
  }

  death
}

# Number of Raw_Death rows for a cumulative subject count. `death_rate` is the
# expected share of participants who die; the default of 1/85 is the
# historical hard-coded rate. Rounding guards against floating-point error at
# exact multiples (e.g. 85 * (1 / 85)).
.death_count <- function(subject_count, death_rate = NULL) {
  if (is.null(death_rate)) {
    death_rate <- 1 / 85
  }
  ceiling(round(subject_count * death_rate, 8))
}

.validate_death_rate <- function(death_rate) {
  if (
    !is.numeric(death_rate) ||
      length(death_rate) != 1 ||
      is.na(death_rate) ||
      death_rate < 0 ||
      death_rate > 1
  ) {
    stop("death_rate must be a single numeric value between 0 and 1")
  }
  invisible(TRUE)
}
