#' Generate Raw Consents Data
#'
#' Generate Raw Consents Data based on `Consents.yaml` from `gsm.mapping`.
#'
#' @inheritParams Raw_STUDY
#' @param startDate The beginning of dates to which the changes in consent can occur.
#' @returns a data.frame pertaining to the raw dataset plugged into `Consents.yaml`
#' @family internal
#' @keywords internal
#' @noRd
Raw_Consents <- function(data, previous_data, spec, startDate, ...) {
  inps <- list(...)

  curr_spec <- spec$Raw_Consents

  if ("Raw_Consents" %in% names(previous_data)) {
    dataset <- .consent_withdrawal_rows(previous_data$Raw_Consents)
    previous_row_num <- nrow(dataset)
  } else {
    dataset <- NULL
    previous_row_num <- 0
  }

  n <- inps$n - previous_row_num
  if (n <= 0) {
    return(dataset)
  }

  if (all(c("cons_dt", "constype", "conscat") %in% names(curr_spec))) {
    curr_spec$cons_dt <- list(required = TRUE)
    curr_spec$constype <- list(required = TRUE)
    curr_spec$conscat <- list(required = TRUE)
  }

  args <- list(
    # Skip subjects that already have a withdrawal row.
    subjid = list(
      n,
      external_subjid = setdiff(data$Raw_SUBJ$subjid, dataset$subjid),
      ordered = TRUE
    ),
    studyid = list(n, data$Raw_STUDY$protocol_number[[1]]),
    cons_dt = list(n, startDate),
    default = list(n)
  )

  res <- add_new_var_data(dataset, curr_spec, args, spec$Raw_Consents, ...)

  return(res)
}

constype <- function(n, ...) {
  rep("WITHDRAWAL OF CONSENT", n)
}

conscat <- function(n, ...) {
  rep("MAIN STUDY CONSENT", n)
}

cons_dt <- function(n, startDate, ...) {
  as.Date(startDate)
}

# Withdrawal rows of a carried-over `Raw_Consents`. Initial main-study consents
# are rebuilt on every snapshot by apply_main_study_consents(), so generators
# and withdrawal alignment count and extend withdrawals only.
.consent_withdrawal_rows <- function(consents) {
  if (is.null(consents) || !("constype" %in% names(consents))) {
    return(consents)
  }
  keep <- toupper(as.character(consents$constype)) %in% "WITHDRAWAL OF CONSENT"
  if (all(keep)) {
    return(consents)
  }
  consents <- consents[keep, , drop = FALSE]
  rownames(consents) <- NULL
  consents
}

#' Add initial main-study consents for enrolled subjects
#'
#' `Raw_Consents()` only simulates consent withdrawals, so without this the
#' SAE exposure period has no main-study consent to start from. This appends
#' one "CONSENT" / "MAIN STUDY CONSENT" row, dated on the enrollment date, for
#' every subject enrolled by `endDate` who has no non-withdrawal main-study
#' consent. The `Consents` mapping keeps only withdrawals, so mapped data is
#' unchanged. No RNG draws are made.
#'
#' @param consents A `Raw_Consents` frame with `subjid`, a Date `cons_dt`,
#'   `constype` and `conscat`, or `NULL`.
#' @param subj The snapshot's `Raw_SUBJ` with `subjid`, `enrollyn` and
#'   `drv_enrollment_dt` (or `enrolldt`).
#' @param endDate Snapshot date.
#' @returns `consents` with appended rows, or unchanged when it cannot be
#'   aligned.
#' @keywords internal
#' @noRd
apply_main_study_consents <- function(consents, subj, endDate) {
  enrl_col <- intersect(c("drv_enrollment_dt", "enrolldt"), names(subj))
  if (
    is.null(consents) ||
      !all(c("subjid", "cons_dt", "constype", "conscat") %in% names(consents)) ||
      !inherits(consents$cons_dt, "Date") ||
      is.null(subj) || length(enrl_col) == 0 ||
      !all(c("subjid", "enrollyn") %in% names(subj))
  ) {
    return(consents)
  }

  endDate <- as.Date(endDate)
  subj_id <- as.character(subj$subjid)
  enrl_dt <- as.Date(subj[[enrl_col[[1]]]])
  enrolled <- subj$enrollyn %in% "Y" & !is.na(enrl_dt) & enrl_dt <= endDate
  main <- toupper(as.character(consents$conscat)) %in% "MAIN STUDY CONSENT" &
    !(toupper(as.character(consents$constype)) %in% "WITHDRAWAL OF CONSENT") &
    !is.na(consents$cons_dt)
  ids <- setdiff(subj_id[enrolled], as.character(consents$subjid[main]))
  if (length(ids) == 0) {
    return(consents)
  }

  hit <- match(ids, subj_id)
  added <- consents[rep(NA_integer_, length(ids)), , drop = FALSE]
  added$subjid <- ids
  added$cons_dt <- enrl_dt[hit]
  added$constype <- "CONSENT"
  added$conscat <- "MAIN STUDY CONSENT"
  if ("studyid" %in% names(added)) {
    study <- consents$studyid[!is.na(consents$studyid)]
    added$studyid <- if (length(study) > 0) {
      study[[1]]
    } else if ("studyid" %in% names(subj)) {
      subj$studyid[hit]
    } else {
      NA
    }
  }
  consents <- dplyr::bind_rows(consents, added)
  rownames(consents) <- NULL
  consents
}

#' Align consent withdrawals with enrolled subjects
#'
#' `Raw_Consents()` takes placeholder subjects in `Raw_SUBJ` order, without RNG
#' draws, and dates every withdrawal at the snapshot start. This moves each
#' withdrawal added in the current snapshot onto an enrolled subject and
#' dates it after enrollment, so it derives a "Withdrawal by Participant"
#' disposition. Subjects whose `Raw_STUDCOMP` reason is "Withdrew Consent"
#' are used first, then enrolled subjects without a `Raw_STUDCOMP` record,
#' highest subject number first. Subjects enrolled after `endDate` or already
#' withdrawn are skipped. Rows left without a candidate keep their subject and
#' date. Any "Withdrew Consent" subject still without a withdrawal gets an
#' appended row, so `Raw_STUDCOMP` reasons always have a supporting record. No
#' RNG draws are made.
#'
#' @param consents A `Raw_Consents` frame with `subjid` and a Date `cons_dt`,
#'   or `NULL`.
#' @param subj The snapshot's `Raw_SUBJ` with `subjid`, `enrollyn` and
#'   `drv_enrollment_dt` (or `enrolldt`).
#' @param studcomp The snapshot's `Raw_STUDCOMP`, or `NULL`.
#' @param endDate Snapshot date.
#' @param n_previous Number of leading rows carried over from the previous
#'   snapshot; they are left unchanged.
#' @returns `consents` with re-assigned and appended rows, or unchanged when
#'   it cannot be aligned.
#' @keywords internal
#' @noRd
apply_consent_withdrawals <- function(
  consents,
  subj,
  studcomp,
  endDate,
  n_previous = 0L
) {
  enrl_col <- intersect(c("drv_enrollment_dt", "enrolldt"), names(subj))
  if (
    is.null(consents) || nrow(consents) == 0 ||
      !all(c("subjid", "cons_dt") %in% names(consents)) ||
      !inherits(consents$cons_dt, "Date") ||
      is.null(subj) || length(enrl_col) == 0 ||
      !all(c("subjid", "enrollyn") %in% names(subj))
  ) {
    return(consents)
  }

  endDate <- as.Date(endDate)
  subj_id <- as.character(subj$subjid)
  enrl_dt <- as.Date(subj[[enrl_col[[1]]]])
  enrolled <- subj$enrollyn %in% "Y" & !is.na(enrl_dt) & enrl_dt <= endDate
  num_id <- function(x) suppressWarnings(as.integer(gsub("\\D", "", x)))

  withdrew <- character(0)
  recorded <- character(0)
  if (!is.null(studcomp) && all(c("subjid", "compreas") %in% names(studcomp))) {
    recorded <- as.character(studcomp$subjid)
    withdrew <- recorded[toupper(studcomp$compreas) %in% "WITHDREW CONSENT"]
  }
  taken <- as.character(consents$subjid[seq_len(n_previous)])
  first <- subj_id[enrolled & subj_id %in% withdrew]
  rest <- subj_id[enrolled & !(subj_id %in% recorded)]
  rest <- rest[order(num_id(rest), decreasing = TRUE)]
  pool <- setdiff(c(first, rest), taken)

  new_rows <- seq_len(max(0L, nrow(consents) - n_previous)) + n_previous
  n_assign <- min(length(new_rows), length(pool))
  ids <- pool[seq_len(n_assign)]
  rows <- new_rows[seq_len(n_assign)]
  uncovered <- setdiff(first, c(taken, ids))
  if (length(uncovered) > 0) {
    extra <- consents[rep(nrow(consents), length(uncovered)), , drop = FALSE]
    consents <- dplyr::bind_rows(consents, extra)
    rownames(consents) <- NULL
    ids <- c(ids, uncovered)
    rows <- c(rows, nrow(consents) - length(uncovered) + seq_along(uncovered))
  }

  for (k in seq_along(ids)) {
    i <- rows[[k]]
    consents$subjid[[i]] <- ids[[k]]
    hit <- match(consents$subjid[[i]], subj_id)
    avail <- as.integer(endDate - enrl_dt[[hit]]) + 1L
    id <- num_id(consents$subjid[[i]])
    id <- if (is.na(id)) i else id
    consents$cons_dt[[i]] <- enrl_dt[[hit]] + id %% min(60L, avail)
  }

  consents
}
