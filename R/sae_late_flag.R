#' Simulate the SAE late flag on Raw_AE
#'
#' Impersonates the STRIDE derivation in the SAE Timeliness data specification
#' (Gilead-BioStats/gsm.roadmap#451) so simulated `Raw_AE` carries
#' `drv_sae_late_flag`: `"Y"` when an SAE's EDC entry date (`mincreated_dts`)
#' is more than one day after its awareness date, otherwise `"N"`. Non-serious
#' AEs get `NA`. The simulator has no awareness date (`SAESTDAT`), so the AE
#' start date stands in for it, and an SAE without one gets `NA`.
#'
#' Each site's SAEs, in AE start date order, follow a pattern keyed on the last
#' digit of `invid`, so the SAE Timeliness KRI sees every status:
#' * 0-5, on time: never late (Green).
#' * 6-7, recovering: only the first SAE is late, so the site is Yellow until
#'   two on-time SAEs follow it, then Green again.
#' * 8-9, repeat: two of every three SAEs are late (late, late, on time), so
#'   the site is Yellow until its third late SAE, then Red.
#'
#' SAEs of participants missing from `Raw_SUBJ` are on time. Each SAE's
#' `mincreated_dts` becomes its start date plus 0-1 days when on time and 2-5
#' days when late, capped at the snapshot date; a late SAE that can't be
#' entered late by then is on time instead. Runs after
#' [apply_fatal_ae_scenarios()] on every snapshot and draws no random numbers.
#' Previously assigned flags and entry dates are retained across snapshots.
#'
#' @param Raw_AE A `Raw_AE` frame with `subjid`, `aeser` and `aest_dt`.
#' @param Raw_SUBJ A `Raw_SUBJ` frame with `subjid` and `invid`, or `NULL`.
#' @param endDate The snapshot date. No SAE is entered after it.
#' @returns `Raw_AE` with `drv_sae_late_flag` (character) and, when present,
#'   `mincreated_dts` updated for SAEs.
#' @keywords internal
#' @noRd
apply_sae_late_flags <- function(Raw_AE, Raw_SUBJ, endDate) {
  if (is.null(Raw_AE)) {
    return(Raw_AE)
  }
  n <- nrow(Raw_AE)
  flag <- rep(NA_character_, n)
  if (n == 0 || !all(c("subjid", "aeser", "aest_dt") %in% names(Raw_AE))) {
    Raw_AE$drv_sae_late_flag <- flag
    return(Raw_AE)
  }
  endDate <- as.Date(endDate)
  stopifnot(length(endDate) == 1L, !is.na(endDate))

  existing_flag <- if ("drv_sae_late_flag" %in% names(Raw_AE)) {
    as.character(Raw_AE$drv_sae_late_flag)
  } else {
    rep(NA_character_, n)
  }
  start <- as.Date(Raw_AE$aest_dt)
  subjid <- as.character(Raw_AE$subjid)
  sae <- which(Raw_AE$aeser %in% "Y" & !is.na(start))

  invid <- if (
    is.data.frame(Raw_SUBJ) && all(c("subjid", "invid") %in% names(Raw_SUBJ))
  ) {
    as.character(Raw_SUBJ$invid)[match(subjid, as.character(Raw_SUBJ$subjid))]
  } else {
    rep(NA_character_, n)
  }
  site_digit <- suppressWarnings(
    as.integer(substring(gsub("\\D", "", invid), nchar(gsub("\\D", "", invid))))
  )
  pattern <- dplyr::case_when(
    site_digit %in% 6:7 ~ "recovering",
    site_digit %in% 8:9 ~ "repeat",
    .default = "on_time"
  )

  site <- dplyr::coalesce(invid, "")[sae]
  # SAEs tied on site, date and participant are ordered by their own event
  # fields rather than their row, so row order can't swap their flags. The
  # entry-date fields this function rewrites are left out.
  tie_cols <- setdiff(
    union(c("aeen_dt", "mdrpt_nsv", "mdrsoc_nsv"), sort(names(Raw_AE))),
    c("subjid", "aest_dt", "mincreated_dts", "drv_sae_late_flag")
  )
  tie_cols <- tie_cols[tie_cols %in% names(Raw_AE)]
  ties <- lapply(tie_cols, function(col) as.character(Raw_AE[[col]])[sae])
  ord <- do.call(
    order,
    c(list(site, start[sae], subjid[sae]), ties, list(sae, method = "radix"))
  )
  sae <- sae[ord]
  site <- site[ord]
  position <- as.integer(stats::ave(seq_along(sae), site, FUN = seq_along))
  is_new <- is.na(existing_flag[sae])

  late <- dplyr::case_when(
    pattern[sae] == "recovering" ~ position == 1L,
    pattern[sae] == "repeat" ~ position %% 3L != 0L,
    .default = FALSE
  )
  late <- late & start[sae] + 2L <= endDate

  digits <- gsub("\\D", "", subjid[sae])
  key <- suppressWarnings(
    as.integer(substring(digits, pmax(nchar(digits) - 5L, 1L)))
  )
  key <- dplyr::coalesce(key, 0L) + as.integer(start[sae]) %% 97L + position
  lag <- ifelse(late, 2L + key %% 4L, key %% 2L)
  entry <- pmin(start[sae] + lag, endDate)

  flag[sae] <- existing_flag[sae]
  flag[sae[is_new]] <- ifelse(late[is_new], "Y", "N")
  Raw_AE$drv_sae_late_flag <- flag

  if ("mincreated_dts" %in% names(Raw_AE)) {
    Raw_AE$mincreated_dts <- set_entry_dates(
      Raw_AE$mincreated_dts,
      sae[is_new],
      entry[is_new]
    )
  }
  Raw_AE
}

# Writes `dates` into an entry-date column at `rows`, keeping its class.
set_entry_dates <- function(x, rows, dates) {
  if (inherits(x, "POSIXt")) {
    x <- as.POSIXct(x)
    tz <- attr(x, "tzone")
    x[rows] <- as.POSIXct(format(dates), tz = if (is.null(tz)) "" else tz[[1]])
  } else if (inherits(x, "Date")) {
    x[rows] <- dates
  } else {
    x[rows] <- format(dates)
  }
  x
}

#' Placeholder generator for the SAE late flag
#'
#' Named after the spec column so `add_new_var_data()` skips the RNG-consuming
#' type fallback once gsm.mapping declares it; [apply_sae_late_flags()] fills
#' in the values.
#'
#' @param n Number of rows.
#' @param ... Ignored.
#' @returns A character vector of `n` `NA`s.
#' @keywords internal
#' @noRd
drv_sae_late_flag <- function(n, ...) rep(NA_character_, n)
