#' Derive the AE / SAE Rate exposure denominators
#'
#' Impersonates the Stride derivation proposed in gsm.roadmap#481 so simulated
#' `Raw_SUBJ` carries the three denominators the AE and SAE Rate KRIs can
#' select. Runs after [apply_disposition_derivations()] on every snapshot and
#' draws no random numbers.
#'
#' Each denominator is (End - Start) + 1 days and never counts days after the
#' snapshot date. The Study Disposition Date is the snapshot date while
#' `drv_study_disposition` is `"Ongoing"`, otherwise the earliest of
#' `drv_last_contact_dt`, `drv_withdrawn_dt`, `drv_death_dt` and
#' `drv_ae_death_dt`.
#'
#' * `drv_time_on_study`: enrollment date to the Study Disposition Date.
#' * `drv_time_on_treatment`: first dose date to the treatment end. A subject
#'   who completed treatment (`drv_drg_completion` `"Y"`) ends at the IP end
#'   date plus the safety follow-up window; a subject still on treatment ends
#'   at the snapshot date. Withdrawal and death end at the Study Disposition
#'   Date, which caps every subject, so the window never runs past it.
#'   `NA` for subjects who never dosed (gsm.roadmap#481 AE-Q6).
#' * `drv_sae_exposure_period`: consent date to the Study Disposition Date.
#'
#' Simulation choices, pending gsm.roadmap#481 AE-Q1 / AE-Q5:
#' * The IP end date is `drv_treatment_discontinuation_dt` when present, else
#'   the first dose date plus 0-27 days (from `subjid`), capped at the snapshot.
#' * A dated discontinuation without completion also ends at that date plus
#'   the window.
#' * The simulator has no informed consent date, so consent is the enrollment
#'   date less 0-28 days (from `subjid`).
#' * Simulated sources can put an end date before the start date (for example
#'   a withdrawal dated at the snapshot start), so values are at least 1 day.
#'
#' @param df A `Raw_SUBJ` frame after [apply_disposition_derivations()].
#' @param endDate The snapshot date, acting as "today".
#' @param nSafetyWindowDays Safety follow-up window in days, added after the
#'   IP end date for Time on Treatment.
#' @returns `df` with `drv_time_on_study`, `drv_time_on_treatment` and
#'   `drv_sae_exposure_period` (integer days). Non-enrolled subjects get `NA`.
#' @keywords internal
#' @noRd
apply_ae_denominator_derivations <- function(
  df,
  endDate,
  nSafetyWindowDays = 30L
) {
  if (is.null(df) || nrow(df) == 0 || !all(c("subjid", "enrollyn") %in% names(df))) {
    return(df)
  }
  stopifnot(
    length(endDate) == 1L,
    !is.na(as.Date(endDate)),
    length(nSafetyWindowDays) == 1L,
    !is.na(nSafetyWindowDays),
    nSafetyWindowDays >= 0
  )
  endDate <- as.Date(endDate)
  nSafetyWindowDays <- as.integer(nSafetyWindowDays)
  n <- nrow(df)

  dates <- function(column) {
    if (column %in% names(df)) as.Date(df[[column]]) else rep(as.Date(NA), n)
  }
  days <- function(start, end) {
    out <- pmax(as.integer(end - start) + 1L, 1L)
    out[is.na(start)] <- NA_integer_
    out
  }

  enrolled <- df$enrollyn %in% "Y"
  # The drv_ dates are only filled once apply_ipns_derivations() has run.
  enroll_dt <- dplyr::coalesce(dates("drv_enrollment_dt"), dates("enrolldt"))
  first_dose <- dplyr::coalesce(dates("drv_ip_first_dose_dt"), dates("firstdosedate"))
  enroll_dt[!enrolled] <- NA
  first_dose[!enrolled] <- NA

  digits <- gsub("\\D", "", as.character(df$subjid))
  k <- suppressWarnings(as.integer(substring(digits, pmax(nchar(digits) - 5L, 1L))))
  k[is.na(k)] <- 0L

  disposition <- if ("drv_study_disposition" %in% names(df)) {
    as.character(df$drv_study_disposition)
  } else {
    rep(NA_character_, n)
  }
  disposition_dt <- pmin(
    dates("drv_last_contact_dt"),
    dates("drv_withdrawn_dt"),
    dates("drv_death_dt"),
    dates("drv_ae_death_dt"),
    na.rm = TRUE
  )
  study_end <- dplyr::if_else(
    disposition %in% "Ongoing" | is.na(disposition_dt),
    endDate,
    pmin(disposition_dt, endDate)
  )

  completion <- if ("drv_drg_completion" %in% names(df)) {
    as.character(df$drv_drg_completion)
  } else {
    rep(NA_character_, n)
  }
  discontinued_dt <- dates("drv_treatment_discontinuation_dt")
  ip_end <- dplyr::coalesce(discontinued_dt, pmin(first_dose + k %% 28L, endDate))
  treatment_end <- dplyr::if_else(
    completion %in% "Y" | !is.na(discontinued_dt),
    ip_end + nSafetyWindowDays,
    endDate
  )
  treatment_end <- dplyr::if_else(
    disposition %in% c("Withdrawal by Participant", "Death"),
    study_end,
    pmin(treatment_end, study_end, endDate)
  )

  df$drv_time_on_study <- days(enroll_dt, study_end)
  df$drv_time_on_treatment <- days(first_dose, treatment_end)
  df$drv_sae_exposure_period <- days(enroll_dt - k %% 29L, study_end)
  df
}

#' Placeholder generators for the AE / SAE denominator columns
#'
#' Named after the spec columns so `add_new_var_data()` skips the
#' RNG-consuming type fallback; [apply_ae_denominator_derivations()] fills in
#' the values.
#'
#' @param n Number of rows.
#' @param ... Ignored.
#' @returns An integer vector of `n` `NA`s.
#' @keywords internal
#' @noRd
drv_time_on_study <- function(n, ...) rep(NA_integer_, n)
drv_time_on_treatment <- function(n, ...) rep(NA_integer_, n)
drv_sae_exposure_period <- function(n, ...) rep(NA_integer_, n)
