sdr_snapshot <- function(sites, study = "S") {
  list(Raw_SITE = data.frame(
    protocol = study,
    pi_number = sites,
    stringsAsFactors = FALSE
  ))
}

sdr_boundary_grid <- function() {
  expand.grid(
    pending_sdr_visit_count = c(15L, 16L, 20L, 21L),
    upcoming_imv_flag = c("No", "Yes"),
    stringsAsFactors = FALSE
  )
}

has_all_boundaries <- function(df) {
  got <- paste(df$pending_sdr_visit_count, df$upcoming_imv_flag)
  grid <- sdr_boundary_grid()
  all(paste(grid$pending_sdr_visit_count, grid$upcoming_imv_flag) %in% got)
}

test_that("Raw_SDRWORKLOAD has one typed row per covered Raw_SITE site (#229)", {
  set.seed(1)
  sites <- sprintf("0X%03d", 1:60)
  as_of <- as.Date("2025-03-01")
  res <- Raw_SDRWORKLOAD(sdr_snapshot(sites), list(), as_of_date = as_of)

  expect_named(res, c(
    "study_id", "site_id", "pending_sdr_visit_count", "upcoming_imv_flag",
    "next_imv_start_date", "as_of_date"
  ))
  expect_equal(anyDuplicated(res$site_id), 0)
  expect_true(all(res$site_id %in% sites))
  expect_true(all(res$study_id == "S"))
  expect_type(res$pending_sdr_visit_count, "integer")
  expect_true(all(res$pending_sdr_visit_count >= 0L))
  expect_true(all(res$upcoming_imv_flag %in% c("Yes", "No")))
  expect_s3_class(res$next_imv_start_date, "Date")
  expect_equal(unique(res$as_of_date), as_of)
})

test_that("Raw_SDRWORKLOAD sets next_imv_start_date only for an upcoming IMV, within six weeks (#229)", {
  set.seed(2)
  as_of <- as.Date("2025-03-01")
  res <- Raw_SDRWORKLOAD(sdr_snapshot(sprintf("0X%03d", 1:60)), list(), as_of_date = as_of)
  y <- res$upcoming_imv_flag == "Yes"

  expect_true(any(y))
  expect_true(all(is.na(res$next_imv_start_date[!y])))
  expect_false(anyNA(res$next_imv_start_date[y]))
  expect_true(all(res$next_imv_start_date[y] >= as_of))
  expect_true(all(res$next_imv_start_date[y] < as_of + 42))
})

test_that("Raw_SDRWORKLOAD covers every threshold boundary with and without an IMV (#229)", {
  set.seed(3)
  res <- Raw_SDRWORKLOAD(
    sdr_snapshot(sprintf("0X%03d", 1:20)),
    list(),
    as_of_date = as.Date("2025-03-01")
  )
  expect_true(has_all_boundaries(res))
  # Counts beyond the boundary grid are right-skewed, not all at the boundaries.
  expect_gt(length(unique(res$pending_sdr_visit_count)), 4)
})

test_that("Raw_SDRWORKLOAD leaves at least one site without a row (#229)", {
  for (seed in 1:20) {
    set.seed(seed)
    sites <- sprintf("0X%03d", 1:12)
    res <- Raw_SDRWORKLOAD(sdr_snapshot(sites), list(), as_of_date = as.Date("2025-03-01"))
    expect_true(any(!sites %in% res$site_id), info = paste("seed", seed))
  }
})

test_that("Raw_SDRWORKLOAD carries coverage forward and refreshes the as-of date (#229)", {
  set.seed(4)
  first_sites <- sprintf("0X%03d", 1:40)
  first <- sdr_snapshot(first_sites)
  first$Raw_SDRWORKLOAD <- Raw_SDRWORKLOAD(first, list(), as_of_date = as.Date("2025-02-01"))
  second <- sdr_snapshot(sprintf("0X%03d", 1:50))
  res <- Raw_SDRWORKLOAD(second, first, as_of_date = as.Date("2025-03-01"))

  uncovered <- setdiff(first_sites, first$Raw_SDRWORKLOAD$site_id)
  expect_true(all(first$Raw_SDRWORKLOAD$site_id %in% res$site_id))
  expect_false(any(uncovered %in% res$site_id))
  expect_equal(unique(res$as_of_date), as.Date("2025-03-01"))
  expect_true(has_all_boundaries(res))
})

test_that("Raw_SDRWORKLOAD leaves the caller's RNG state unchanged (#229)", {
  set.seed(5)
  before <- .Random.seed
  Raw_SDRWORKLOAD(sdr_snapshot(sprintf("0X%03d", 1:10)), list(), as_of_date = as.Date("2025-03-01"))
  expect_identical(.Random.seed, before)
})

test_that("the registry and bundle config include Raw_SDRWORKLOAD (#229)", {
  expect_contains(names(get_domain_registry()), "Raw_SDRWORKLOAD")
  expect_contains(read_testdata_config()$domains, "SDRWORKLOAD")
})

test_that("Raw_SDRWORKLOAD registry generation needs Raw_SITE but not Raw_SUBJ (#229)", {
  expect_true(.registry_prerequisites_met("Raw_SDRWORKLOAD", "Raw_SITE"))
  expect_false(.registry_prerequisites_met("Raw_SDRWORKLOAD", character(0)))
})

test_that("a site-only request generates Raw_SDRWORKLOAD from the registry (#229)", {
  set.seed(6)
  test_at_log_threshold()
  site_spec <- make_site_spec()
  site_spec$Raw_SITE$invid$source_col <- "pi_number"
  site_spec$Raw_SITE$studyid$source_col <- "protocol"
  workflows <- list(
    sdr = list(
      meta = list(),
      spec = c(
        make_study_spec(),
        site_spec,
        list(Raw_SDRWORKLOAD = list(
          study_id = list(required = TRUE, type = "character"),
          site_id = list(required = TRUE, type = "character"),
          pending_sdr_visit_count = list(required = TRUE, type = "integer"),
          upcoming_imv_flag = list(required = TRUE, type = "character"),
          next_imv_start_date = list(required = TRUE, type = "Date"),
          as_of_date = list(required = TRUE, type = "Date")
        ))
      ),
      steps = list()
    )
  )

  res <- generate_data_from_workflows(
    lWorkflows = workflows,
    n_participants = 20,
    n_sites = 50,
    end_date = "2025-03-01",
    desired_domains = c("Raw_STUDY", "Raw_SITE", "Raw_SDRWORKLOAD")
  )

  expect_false("Raw_SUBJ" %in% names(res))
  expect_gt(nrow(res$Raw_SDRWORKLOAD), 0)
  expect_type(res$Raw_SDRWORKLOAD$pending_sdr_visit_count, "integer")
  # The generic fallback would invent site IDs unrelated to Raw_SITE.
  expect_true(all(res$Raw_SDRWORKLOAD$site_id %in% res$Raw_SITE$pi_number))
  expect_equal(unique(res$Raw_SDRWORKLOAD$as_of_date), as.Date("2025-03-01"))
})

test_that("simulated Raw_SDRWORKLOAD maps onto Raw_SITE with some sites uncovered (#229)", {
  testthat::skip_if_not_installed("gsm.mapping")
  testthat::skip_if(
    !nzchar(system.file("workflow", "1_mappings", "SDRWORKLOAD.yaml", package = "gsm.mapping")),
    "installed gsm.mapping has no SDRWORKLOAD mapping"
  )
  test_at_log_threshold()
  set.seed(1235)
  study <- create_longitudinal_study(
    study_id = "SDR-TEST",
    participants = 80,
    sites = 60,
    snapshots = 2,
    interval = "1 month",
    domains = c("SITE", "SUBJ", "SDRWORKLOAD"),
    run_analytics = FALSE,
    run_reporting = FALSE
  )
  snap <- study$raw_data[[length(study$raw_data)]]
  wf <- workr::MakeWorkflowList(
    strNames = "SDRWORKLOAD",
    strPath = "workflow/1_mappings",
    strPackage = "gsm.mapping"
  )
  lData <- gsm.mapping::Ingest(snap, gsm.mapping::CombineSpecs(wf))
  mapped <- workr::RunWorkflows(wf, lData)$Mapped_SDRWORKLOAD

  expect_true(all(snap$Raw_SDRWORKLOAD$site_id %in% snap$Raw_SITE$pi_number))
  expect_true(any(!snap$Raw_SITE$pi_number %in% snap$Raw_SDRWORKLOAD$site_id))
  expect_true(has_all_boundaries(snap$Raw_SDRWORKLOAD))
  expect_equal(nrow(mapped), length(unique(snap$Raw_SITE$pi_number)))
  expect_true(anyNA(mapped$pending_sdr_visit_count))
})
