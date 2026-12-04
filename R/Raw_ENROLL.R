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
.sfreas_values <- c(
  "Inclusion/Exclusion criteria not met",
  "Withdrew consent",
  "Lost to follow-up",
  "Other"
)

#' Derive the screen failure reason
#'
#' Sets `sfreas` on screen failures (`enrollyn == "N"`) and leaves it `NA` for
#' everyone else. The reason is bucketed from the numeric part of `subjid`
#' without RNG draws, so a subject keeps its reason across snapshots. Of 20
#' buckets, 10 go to I/E criteria not met, 4 to withdrew consent, 3 to other,
#' 2 to lost to follow-up, and 1 stays `NA` so consumers see unrecorded
#' reasons.
#'
#' @param df A `Raw_ENROLL` frame, or `NULL`.
#' @param spec The `Raw_ENROLL` spec, used to find a renamed `enrollyn`.
#' @returns `df` with `sfreas`, or `df` unchanged when it has no `enrollyn`.
#' @keywords internal
#' @noRd
apply_sfreas <- function(df, spec = NULL) {
  enrollyn_col <- spec$enrollyn$source_col
  if (is.null(enrollyn_col)) {
    enrollyn_col <- "enrollyn"
  }
  if (is.null(df) || !all(c("subjid", enrollyn_col) %in% names(df))) {
    return(df)
  }

  id <- suppressWarnings(as.integer(gsub("\\D", "", df$subjid)))
  bucket <- (id %/% 7L) %% 20L
  reason <- c(
    rep(.sfreas_values[[1]], 10),
    rep(.sfreas_values[[2]], 4),
    rep(.sfreas_values[[4]], 3),
    rep(.sfreas_values[[3]], 2),
    NA_character_
  )[bucket + 1L]

  sfreas_col <- spec$sfreas$source_col
  if (is.null(sfreas_col)) {
    sfreas_col <- "sfreas"
  }
  df[[sfreas_col]] <- dplyr::if_else(df[[enrollyn_col]] %in% "N", reason, NA_character_)
  df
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
