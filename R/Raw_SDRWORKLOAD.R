#' Generate Raw SDRWORKLOAD Data
#'
#' Simulates the Redshift SDR Workload product at site-summary grain, the input
#' to `SDRWORKLOAD.yaml` in `gsm.mapping`: each GISMO site's count of
#' participant visits pending source data review and whether an interim
#' monitoring visit (IMV) is planned within six weeks of `as_of_date`.
#'
#' The first eight covered sites (in `Raw_SITE` order) hold the SDR Workload
#' threshold boundaries, counts of 15, 16, 20 and 21 each with and without an
#' upcoming IMV, so every Red/Yellow/Green rule is reachable. Other counts are
#' right-skewed and drift between snapshots; the IMV flag is redrawn at each
#' snapshot. About 8% of sites (at least one when there are more sites than
#' boundary scenarios) have no row, to exercise the missing-coverage path, and
#' coverage carries over between snapshots.
#'
#' @param data Current snapshot data; uses `Raw_SITE`.
#' @param previous_data Previous snapshot data; uses `Raw_SITE` and
#'   `Raw_SDRWORKLOAD`.
#' @param as_of_date Snapshot date the workload and IMV window are evaluated on.
#' @param missing_rate Share of new sites without a product row.
#' @param imv_rate Share of sites with an IMV planned within six weeks.
#' @returns A data.frame with `study_id`, `site_id`, integer
#'   `pending_sdr_visit_count`, `upcoming_imv_flag` (`"Yes"`/`"No"`),
#'   `next_imv_start_date` (set only when the flag is `"Yes"`) and `as_of_date`.
#' @family internal
#' @keywords internal
#' @noRd
Raw_SDRWORKLOAD <- function(
  data,
  previous_data,
  as_of_date,
  missing_rate = 0.08,
  imv_rate = 0.3
) {
  # Restore the RNG so adding this domain leaves every other simulated domain unchanged.
  old_seed <- get0(".Random.seed", envir = globalenv(), inherits = FALSE)
  if (!is.null(old_seed)) {
    on.exit(assign(".Random.seed", old_seed, envir = globalenv()), add = TRUE)
  }

  as_of_date <- as.Date(as_of_date)
  site_df <- data$Raw_SITE[!duplicated(data$Raw_SITE$pi_number), , drop = FALSE]
  sites <- as.character(site_df$pi_number)
  studies <- as.character(site_df$protocol %||% site_df$studyid)
  prev_sites <- unique(as.character(previous_data$Raw_SITE$pi_number))
  prev <- previous_data$Raw_SDRWORKLOAD %||%
    data.frame(site_id = character(), pending_sdr_visit_count = integer())

  boundary <- data.frame(
    pending_sdr_visit_count = rep(c(15L, 16L, 20L, 21L), times = 2),
    upcoming_imv_flag = rep(c("No", "Yes"), each = 4),
    stringsAsFactors = FALSE
  )

  # Sites seen earlier keep their coverage; new sites are covered at random,
  # leaving at least one uncovered once the boundary scenarios are filled.
  new_sites <- setdiff(sites, prev_sites)
  new_covered <- stats::runif(length(new_sites)) >= missing_rate
  if (
    length(sites) > nrow(boundary) &&
      length(new_sites) > 0L &&
      all(sites %in% c(as.character(prev$site_id), new_sites[new_covered]))
  ) {
    new_covered[length(new_covered)] <- FALSE
  }
  covered <- sites[
    sites %in% c(as.character(prev$site_id), new_sites[new_covered])
  ]
  n <- length(covered)

  prev_count <- prev$pending_sdr_visit_count[match(covered, prev$site_id)]
  drift <- sample(-3:3, n, replace = TRUE)
  fresh <- as.integer(stats::rnbinom(n, size = 1.2, mu = 10))
  count <- ifelse(is.na(prev_count), fresh, pmax(0L, prev_count + drift))
  flag <- ifelse(stats::runif(n) < imv_rate, "Yes", "No")

  n_boundary <- min(n, nrow(boundary))
  idx <- seq_len(n_boundary)
  count[idx] <- boundary$pending_sdr_visit_count[idx]
  flag[idx] <- boundary$upcoming_imv_flag[idx]

  offset <- sample(0:41, n, replace = TRUE)
  next_imv <- as_of_date + offset
  next_imv[flag == "No"] <- NA

  data.frame(
    study_id = studies[match(covered, sites)],
    site_id = covered,
    pending_sdr_visit_count = as.integer(count),
    upcoming_imv_flag = flag,
    next_imv_start_date = next_imv,
    as_of_date = rep(as_of_date, n),
    stringsAsFactors = FALSE
  )
}
