#' Generate Raw ENROLL Data
#'
#' Generate Raw ENROLL based on `ENROLL.yaml` from `gsm.mapping`.
#'
#' @inheritParams Raw_STUDY
#' @returns a data.frame pertaining to the raw dataset plugged into `ENROLL.yaml`
#' @family internal
#' @keywords internal
#' @noRd
Raw_ENROLL <- function(data, previous_data, spec, startDate, ...) {
  inps <- list(...)

  curr_spec <- spec$Raw_ENROLL

  if ("Raw_ENROLL" %in% names(previous_data)) {
    dataset <- previous_data$Raw_ENROLL
    previous_row_num <- nrow(dataset)
  } else {
    dataset <- NULL
    previous_row_num <- 0
  }

  n <- inps$n_enroll - previous_row_num
  if (n == 0) {
    return(dataset)
  }

  if (
    all(
      c("invid", "country", "subjid", "subjectid", "enrollyn") %in%
        names(curr_spec)
    )
  ) {
    curr_spec$subject_to_enrollment <- list(required = TRUE)
    curr_spec$invid <- NULL
    curr_spec$country <- NULL
    curr_spec$subjid <- NULL
    curr_spec$subjectid <- NULL
    curr_spec$enrollyn <- NULL
  }

  args <- list(
    studyid = list(n, data$Raw_STUDY$protocol_number[[1]]),
    subject_to_enrollment = list(n, data, previous_data$Raw_ENROLL$subjid),
    default = list(n, startDate)
  )

  res <- add_new_var_data(dataset, curr_spec, args, spec$Raw_ENROLL, ...)

  apply_sfreas(res, spec$Raw_ENROLL)
}

subjectid <- function(n, ...) {
  # Function body for subjectid
  paste0("S", 1:n)
}

subject_to_enrollment <- function(n, data, previous_data, ...) {
  if (length(previous_data) != 0) {
    data_pool <- data$Raw_SUBJ[!(data$Raw_SUBJ$subjid %in% previous_data), ]
  } else {
    data_pool <- data$Raw_SUBJ
  }

  sample_subset <- sample(min(nrow(data_pool), n), n, replace = FALSE)
  res <- data_pool[
    sample_subset,
    c("subjid", "invid", "country", "enrollyn")
  ] %>%
    dplyr::mutate(subjectid = paste0("XX-", subjid))

  return(res)
}

# Provisional screen failure reasons for `sfreas`, matching raw+
# `gsm_crf_medidata_enroll.sfreas`, until the raw+ codelist is pulled (#215).
# raw+ leaves `sfreas` blank for I/E failures; their reason is in `Raw_IE`.
.sfreas_values <- c(
  "Withdrew consent",
  "Lost to follow-up",
  "Outside of visit window",
  "Adverse event",
  "Investigator's discretion",
  "Other"
)

#' Bucket a screen failure's reason from its subject ID
#'
#' Buckets the numeric part of `subjid` without RNG draws, so a subject keeps
#' its reason across snapshots. Of 40 buckets, 20 are I/E failures (`"I/E"`),
#' 5 withdrew consent, 3 each lost to follow-up, outside of visit window and
#' adverse event, 2 each investigator's discretion and other, and 2 are `NA`
#' (reason not recorded).
#'
#' @param subjid Subject IDs.
#' @returns A character vector of `"I/E"`, an `.sfreas_values` entry, or `NA`.
#' @keywords internal
#' @noRd
screen_failure_reason <- function(subjid) {
  id <- suppressWarnings(as.integer(gsub("\\D", "", subjid)))
  bucket <- (id %/% 7L) %% 40L
  c(
    rep("I/E", 20),
    rep("Withdrew consent", 5),
    rep("Lost to follow-up", 3),
    rep("Outside of visit window", 3),
    rep("Adverse event", 3),
    rep("Investigator's discretion", 2),
    rep("Other", 2),
    rep(NA_character_, 2)
  )[bucket + 1L]
}

#' Derive the screen failure reason
#'
#' Sets `sfreas` on screen failures (`enrollyn == "N"`) from
#' [screen_failure_reason()] and leaves it `NA` for everyone else. As in raw+,
#' I/E failures keep a blank `sfreas`; [apply_ie_screen_failures()] gives them
#' a violated criterion in `Raw_IE`.
#'
#' @param df A `Raw_ENROLL` frame, or `NULL`.
#' @param spec The `Raw_ENROLL` spec, used to find renamed `enrollyn` and
#'   `sfreas` columns.
#' @returns `df` with `sfreas`, or `df` unchanged when it has no `enrollyn`.
#' @keywords internal
#' @noRd
apply_sfreas <- function(df, spec = NULL) {
  enrollyn_col <- spec$enrollyn$source_col
  if (is.null(enrollyn_col)) {
    enrollyn_col <- "enrollyn"
  }
  sfreas_col <- spec$sfreas$source_col
  if (is.null(sfreas_col)) {
    sfreas_col <- spec$sf_reason$source_col
  }
  if (is.null(sfreas_col)) {
    sfreas_col <- "sfreas"
  }
  if (is.null(df) || !all(c("subjid", enrollyn_col) %in% names(df))) {
    return(df)
  }

  reason <- screen_failure_reason(df$subjid)
  reason[reason %in% "I/E"] <- NA_character_

  df[[sfreas_col]] <- dplyr::if_else(
    df[[enrollyn_col]] %in% "N",
    reason,
    NA_character_
  )
  df
}

#' Give I/E screen failures a violated criterion in `Raw_IE`
#'
#' raw+ leaves `sfreas` blank when a participant fails screening on I/E
#' criteria, so the reason has to come from `Raw_IE`. For each screen failure
#' that [screen_failure_reason()] buckets as `"I/E"` and that has no violated
#' criterion yet, this appends one row: a failed inclusion criterion
#' (`ieorres = "No"`) for even subject numbers and a met exclusion criterion
#' (`ieorres = "Yes"`) for odd ones. No RNG draws are made.
#'
#' @param ie A `Raw_IE` frame with `subjid`, `ietestcd` and `ieorres`, or
#'   `NULL`.
#' @param enroll The snapshot's `Raw_ENROLL` with `subjid` and `enrollyn`.
#' @returns `ie` with appended rows, or unchanged when either frame lacks the
#'   needed columns.
#' @keywords internal
#' @noRd
apply_ie_screen_failures <- function(ie, enroll) {
  if (
    is.null(ie) || is.null(enroll) ||
      !all(c("subjid", "ietestcd", "ieorres") %in% names(ie)) ||
      !all(c("subjid", "enrollyn") %in% names(enroll))
  ) {
    return(ie)
  }

  violated <- ie$subjid[
    (grepl("inc", ie$ietestcd, ignore.case = TRUE) & ie$ieorres %in% "No") |
      (grepl("exc", ie$ietestcd, ignore.case = TRUE) & ie$ieorres %in% "Yes")
  ]
  sf <- enroll[enroll$enrollyn %in% "N", , drop = FALSE]
  ids <- unique(as.character(sf$subjid[screen_failure_reason(sf$subjid) %in% "I/E"]))
  ids <- setdiff(ids, violated)
  if (length(ids) == 0) {
    return(ie)
  }

  num <- suppressWarnings(as.integer(gsub("\\D", "", ids)))
  num[is.na(num)] <- 0L
  inclusion <- num %% 2L == 0L
  k <- num %% 10L + 1L
  studyid <- if ("studyid" %in% names(sf)) sf$studyid[match(ids, sf$subjid)] else NA_character_
  new_rows <- data.frame(
    studyid = studyid,
    subjid = ids,
    tiver = "A1",
    ietestcd = ifelse(inclusion, paste0("incl", k), paste0("excl", k)),
    ietest = ifelse(inclusion, paste("Inclusion", k), paste("Exclusion", k)),
    ieorres = ifelse(inclusion, "No", "Yes"),
    iecat = ifelse(inclusion, "Inclusion", "Exclusion")
  )
  new_rows <- new_rows[intersect(names(new_rows), names(ie))]
  out <- dplyr::bind_rows(ie, new_rows)
  rownames(out) <- NULL
  out
}

#' Placeholder generators for the screen failure reason
#'
#' Named after the possible spec columns so `add_new_var_data()` skips the
#' RNG-consuming type fallback; `apply_sfreas()` fills in the values.
#'
#' @param n Number of rows.
#' @param ... Ignored.
#' @returns `n` `NA_character_` values.
#' @keywords internal
#' @noRd
sfreas <- function(n, ...) rep(NA_character_, n)
sf_reason <- function(n, ...) rep(NA_character_, n)
