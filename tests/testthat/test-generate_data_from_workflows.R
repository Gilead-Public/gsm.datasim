# ── Tests for column_type_generator.R and generate_data_from_workflows.R ──────

# ── infer_column_type ─────────────────────────────────────────────────────────

test_that("infer_column_type uses explicit spec type when available (#106)", {
  expect_equal(infer_column_type("foo", list(type = "date")), "date")
  expect_equal(infer_column_type("foo", list(type = "numeric")), "numeric")
  expect_equal(infer_column_type("foo", list(type = "integer")), "integer")
  expect_equal(infer_column_type("foo", list(type = "logical")), "logical")
  expect_equal(infer_column_type("foo", list(type = "character")), "character")
  expect_equal(infer_column_type("foo", list(type = "timestamp")), "timestamp")
})

test_that("infer_column_type falls back to name patterns (#106)", {
  expect_equal(infer_column_type("enroll_dt"), "date")
  expect_equal(infer_column_type("start_date"), "date")
  expect_equal(infer_column_type("act_fpfv"), "date")
  expect_equal(infer_column_type("my_yn"), "yn")
  expect_equal(infer_column_type("active_flag"), "yn")
  expect_equal(infer_column_type("subject_count"), "integer")
  expect_equal(infer_column_type("num_visits"), "integer")
  expect_equal(infer_column_type("risk_score"), "numeric")
  expect_equal(infer_column_type("lab_val"), "numeric")
  expect_equal(infer_column_type("pct_change_pct"), "numeric")
  expect_equal(infer_column_type("is_enrolled"), "logical")
  expect_equal(infer_column_type("has_consent"), "logical")
})

test_that("infer_column_type defaults to character (#106)", {
  expect_equal(infer_column_type("sitename"), "character")
  expect_equal(infer_column_type("protocol"), "character")
  expect_equal(infer_column_type("unknown_column"), "character")
})

# ── generate_column_by_type ───────────────────────────────────────────────────

test_that("generate_column_by_type produces correct types and lengths (#106)", {
  set.seed(42)
  ctx <- list(
    data = list(),
    start_date = "2012-01-01",
    end_date = "2012-06-30"
  )

  dates <- generate_column_by_type("visit_dt", list(), 10, ctx)
  expect_length(dates, 10)
  expect_s3_class(dates, "Date")

  nums <- generate_column_by_type("lab_score", list(), 10, ctx)
  expect_length(nums, 10)
  expect_type(nums, "double")

  ints <- generate_column_by_type("visit_count", list(), 10, ctx)
  expect_length(ints, 10)
  expect_type(ints, "integer")

  yns <- generate_column_by_type("enrolled_yn", list(), 10, ctx)
  expect_length(yns, 10)
  expect_in(yns, c("Y", "N"))

  logicals <- generate_column_by_type("is_active", list(), 10, ctx)
  expect_length(logicals, 10)
  expect_type(logicals, "logical")

  chars <- generate_column_by_type("sitename", list(), 10, ctx)
  expect_length(chars, 10)
  expect_type(chars, "character")
})

test_that("generate_column_by_type respects explicit spec type over name pattern (#106)", {
  set.seed(42)
  ctx <- list(data = list(), start_date = "2012-01-01", end_date = "2012-12-31")

  # Column name suggests date (_dt), but spec says numeric
  result <- generate_column_by_type("value_dt", list(type = "numeric"), 10, ctx)
  expect_type(result, "double")
})

test_that("generate_column_by_type samples FK from parent domain (#106)", {
  set.seed(42)
  parent_subj <- data.frame(
    subjid = paste0("SUBJ-", 1:5),
    stringsAsFactors = FALSE
  )
  ctx <- list(
    data = list(Raw_SUBJ = parent_subj),
    start_date = "2012-01-01",
    end_date = "2012-12-31"
  )

  fk_vals <- generate_column_by_type("subjid", list(), 20, ctx)
  expect_length(fk_vals, 20)
  expect_in(fk_vals, parent_subj$subjid)
})

# ── generate_unknown_domain ───────────────────────────────────────────────────

test_that("generate_unknown_domain creates data.frame with correct shape (#106)", {
  set.seed(42)
  spec <- list(
    patient_id = list(type = "character"),
    visit_dt = list(type = "date"),
    lab_val = list(type = "numeric"),
    flag_yn = list(required = TRUE)
  )
  ctx <- list(data = list(), start_date = "2012-01-01", end_date = "2012-06-30")

  result <- generate_unknown_domain("Raw_CUSTOM", spec, 15, ctx)
  expect_s3_class(result, "data.frame")
  expect_equal(nrow(result), 15)
  expect_contains(
    names(result),
    c("patient_id", "visit_dt", "lab_val", "flag_yn")
  )
  expect_s3_class(result$visit_dt, "Date")
  expect_type(result$lab_val, "double")
  expect_in(result$flag_yn, c("Y", "N"))
})

test_that("generate_unknown_domain applies source_col renames (#106)", {
  set.seed(42)
  spec <- list(
    visit = list(required = TRUE, source_col = "foldername"),
    score = list(type = "numeric")
  )
  ctx <- list(data = list(), start_date = "2012-01-01", end_date = "2012-12-31")

  result <- generate_unknown_domain("Raw_TEST", spec, 5, ctx)
  expect_contains(names(result), "foldername")
  expect_disjoint(names(result), "visit")
})

test_that("generate_unknown_domain returns empty data.frame for n=0 (#106)", {
  spec <- list(col1 = list(type = "character"))
  result <- generate_unknown_domain("Raw_X", spec, 0, list())
  expect_s3_class(result, "data.frame")
  expect_equal(nrow(result), 0)
})

test_that("generate_unknown_domain uses FK from parent data (#106)", {
  set.seed(42)
  parent_subj <- data.frame(subjid = paste0("S", 1:3), stringsAsFactors = FALSE)
  spec <- list(
    subjid = list(required = TRUE),
    value = list(type = "numeric")
  )
  ctx <- list(
    data = list(Raw_SUBJ = parent_subj),
    start_date = "2012-01-01",
    end_date = "2012-12-31"
  )

  result <- generate_unknown_domain("Raw_CUSTOM", spec, 10, ctx)
  expect_in(result$subjid, parent_subj$subjid)
})

# ── generate_data_from_workflows ──────────────────────────────────────────────

test_that("generate_data_from_workflows rejects empty input (#106)", {
  expect_error(
    generate_data_from_workflows(list()),
    "non-empty named list"
  )
})

test_that("generate_data_from_workflows handles pure-unknown workflows (#106)", {
  set.seed(42)
  test_at_log_threshold()

  # Create a minimal fake workflow with unknown domains
  fake_workflows <- list(
    custom_wf = list(
      meta = list(Description = "test"),
      spec = list(
        Raw_CUSTOM1 = list(
          col_a = list(type = "character"),
          col_dt = list(type = "date"),
          col_num = list(type = "numeric")
        ),
        Raw_CUSTOM2 = list(
          id_col = list(type = "character"),
          val_col = list(type = "integer")
        )
      ),
      steps = list()
    )
  )

  result <- generate_data_from_workflows(
    lWorkflows = fake_workflows,
    n_participants = 20,
    n_sites = 5,
    study_id = "TEST-001"
  )

  expect_type(result, "list")
  # Should contain both custom domains (Raw_STUDY/Raw_SITE/Raw_SUBJ/Raw_ENROLL
  # are auto-added by prepare_combined_specs_for_generation if Raw_VISIT
  # is missing, but the custom domains should definitely be there)
  expect_contains(names(result), "Raw_CUSTOM1")
  expect_contains(names(result), "Raw_CUSTOM2")

  expect_s3_class(result$Raw_CUSTOM1, "data.frame")
  expect_equal(nrow(result$Raw_CUSTOM1), 20)
  expect_contains(names(result$Raw_CUSTOM1), c("col_a", "col_dt", "col_num"))

  expect_s3_class(result$Raw_CUSTOM2, "data.frame")
  expect_equal(nrow(result$Raw_CUSTOM2), 20)
})

test_that("generate_data_from_workflows respects domain_counts (#106)", {
  set.seed(42)
  test_at_log_threshold()

  fake_workflows <- list(
    wf1 = list(
      meta = list(),
      spec = list(
        Raw_MYDOM = list(
          x = list(type = "character"),
          y = list(type = "numeric")
        )
      ),
      steps = list()
    )
  )

  result <- generate_data_from_workflows(
    lWorkflows = fake_workflows,
    n_participants = 50,
    domain_counts = list(Raw_MYDOM = 25)
  )

  expect_equal(nrow(result$Raw_MYDOM), 25)
})

test_that("default death targets follow snapshot subject counts", {
  test_at_log_threshold()
  calls <- 0L
  local_mocked_bindings(
    count_gen = function(max_n, SnapshotCount) {
      if (max_n == 60) {
        calls <<- calls + 1L
        if (calls == 1L) c(10, 30, 60) else c(20, 40, 60)
      } else if (max_n == 30) {
        c(5, 15, 30)
      } else {
        c(2, 8, max_n)
      }
    },
    .generate_single_snapshot = function(domain_n, ...) domain_n
  )
  wf <- list(wf1 = list(
    meta = list(),
    spec = list(
      Raw_SUBJ = list(subjid = list(type = "character")),
      Raw_Death = list(subjid = list(type = "character"))
    ),
    steps = list()
  ))
  targets <- function(...) {
    calls <<- 0L
    generate_data_from_workflows(wf, n_participants = 60, snapshot_count = 3, ...)
  }
  counts <- function(x, domain) unname(vapply(x, function(s) s[[domain]], numeric(1)))

  full <- targets(death_rate = 1)
  expect_equal(counts(full, "Raw_SUBJ"), c(10, 30, 60))
  expect_equal(counts(full, "Raw_Death"), counts(full, "Raw_SUBJ"))

  partial <- targets(death_rate = 0.1, domain_counts = list(Raw_SUBJ = 30))
  expect_equal(counts(partial, "Raw_Death"), c(1, 2, 3))

  default <- targets()
  expect_equal(counts(default, "Raw_Death"), c(1, 1, 1))

  zero <- targets(death_rate = 0)
  expect_equal(counts(zero, "Raw_Death"), c(0, 0, 0))

  overridden <- targets(death_rate = 1, domain_counts = list(Raw_Death = 24))
  expect_equal(counts(overridden, "Raw_Death"), c(2, 8, 24))

  single <- generate_data_from_workflows(
    wf, n_participants = 60, death_rate = 0.1,
    domain_counts = list(Raw_SUBJ = 30)
  )
  expect_equal(single$Raw_Death, 3)
})

test_that("a full death rate can be generated across snapshots", {
  test_at_log_threshold()
  skip_if_not_installed("gsm.mapping")
  workflows <- workr::MakeWorkflowList(
    strPath = "workflow/1_mappings",
    strNames = c("STUDY", "SITE", "SUBJ", "Death"),
    strPackage = "gsm.mapping"
  )
  set.seed(42)
  snapshots <- generate_data_from_workflows(
    workflows,
    n_participants = 60,
    n_sites = 6,
    snapshot_count = 3,
    death_rate = 1,
    desired_domains = c("Raw_STUDY", "Raw_SITE", "Raw_SUBJ", "Raw_Death")
  )
  for (snapshot in snapshots) {
    expect_equal(nrow(snapshot$Raw_Death), nrow(snapshot$Raw_SUBJ))
    expect_setequal(snapshot$Raw_Death$subjid, snapshot$Raw_SUBJ$subjid)
    expect_false(anyDuplicated(snapshot$Raw_Death$subjid) > 0L)
  }
})

test_that("workflow snapshots reconcile IE failures and premature death fields", {
  test_at_log_threshold()
  domains <- list(
    Raw_SUBJ = data.frame(
      subjid = c("S0007", "S0008"), enrollyn = c("N", "Y"),
      enrolldt = as.Date(c(NA, "2025-01-01"))
    ),
    Raw_ENROLL = data.frame(subjid = "S0007", enrollyn = "N"),
    Raw_IE = data.frame(subjid = character(), ietestcd = character(), ieorres = character()),
    Raw_Death = data.frame(subjid = "S0008", death_dt = as.Date("2025-01-15"))
  )
  local_mocked_bindings(
    .registry_prerequisites_met = function(...) TRUE,
    generate_domain_from_registry = function(data_type, ...) domains[[data_type]]
  )
  result <- .generate_single_snapshot(
    combined_specs = lapply(domains, function(x) list()),
    domain_n = lapply(domains, nrow),
    registry = list(),
    start_date = as.Date("2025-01-01"),
    end_date = as.Date("2025-01-31"),
    snapshot_idx = 1L,
    snapshot_count = 1L,
    snapshot_width = "months",
    study_id = "TEST",
    previous_data = list()
  )
  expect_true("S0007" %in% result$Raw_IE$subjid)
  # Death timing re-dates S0008's death 9 days after enrollment.
  expect_equal(result$Raw_SUBJ$drv_days_lapsed_enrl_death[2], 9L)
  expect_equal(result$Raw_SUBJ$drv_premature_death_status[2], "Premature Death (1-30 days)")
})

test_that("workflow snapshots time deaths from enrollment unless overridden", {
  test_at_log_threshold()
  domains <- list(
    Raw_SUBJ = data.frame(
      subjid = c("S0001", "S0002"), enrollyn = c("Y", "Y"),
      enrolldt = as.Date(c("2025-01-20", "2025-01-01"))
    ),
    Raw_Death = data.frame(
      subjid = c("S0001", "S0002"),
      death_dt = as.Date(c("2025-01-05", "2025-01-10"))
    )
  )
  local_mocked_bindings(
    .registry_prerequisites_met = function(...) TRUE,
    generate_domain_from_registry = function(data_type, ...) domains[[data_type]]
  )
  run <- function(previous_data = list(), column_overrides = NULL) {
    .generate_single_snapshot(
      combined_specs = lapply(domains, function(x) list()),
      domain_n = lapply(domains, nrow),
      registry = list(),
      start_date = as.Date("2025-01-01"),
      end_date = as.Date("2025-03-31"),
      snapshot_idx = 1L,
      snapshot_count = 1L,
      snapshot_width = "months",
      study_id = "TEST",
      previous_data = previous_data,
      column_overrides = column_overrides
    )
  }

  # The independently drawn S0001 death precedes enrollment until re-timed.
  result <- run()
  lapsed <- result$Raw_SUBJ$drv_days_lapsed_enrl_death
  expect_true(all(lapsed >= 1L))
  expect_false(anyNA(result$Raw_SUBJ$drv_premature_death_status))

  # Rows carried over from an earlier snapshot keep their dates.
  kept <- run(previous_data = list(Raw_Death = domains$Raw_Death))
  expect_equal(kept$Raw_Death, domains$Raw_Death)

  # An explicit death date override is not re-timed.
  overridden <- run(column_overrides = list(Raw_Death = list(death_dt = as.Date("2025-01-05"))))
  expect_equal(overridden$Raw_Death$death_dt, rep(as.Date("2025-01-05"), 2))
})

test_that("generate_data_from_workflows respects desired_domains filter (#106)", {
  set.seed(42)
  test_at_log_threshold()

  fake_workflows <- list(
    wf1 = list(
      meta = list(),
      spec = list(
        Raw_A = list(x = list(type = "character")),
        Raw_B = list(y = list(type = "numeric"))
      ),
      steps = list()
    )
  )

  result <- generate_data_from_workflows(
    lWorkflows = fake_workflows,
    n_participants = 10,
    desired_domains = c("Raw_A")
  )

  expect_contains(names(result), "Raw_A")
  # Raw_B should NOT be generated since we filtered
  expect_disjoint(names(result), "Raw_B")
})

# ── .resolve_domain_counts ────────────────────────────────────────────────────

test_that(".resolve_domain_counts uses heuristics for known domains (#106)", {
  counts <- .resolve_domain_counts(
    domain_names = c("Raw_STUDY", "Raw_SITE", "Raw_SUBJ", "Raw_AE"),
    n_participants = 100,
    n_sites = 10
  )

  expect_equal(counts$Raw_STUDY, 1L)
  expect_equal(counts$Raw_SITE, 10L)
  expect_equal(counts$Raw_SUBJ, 100L)
  expect_equal(counts$Raw_AE, 300L)
})

test_that(".resolve_domain_counts uses participant count for unknown domains (#106)", {
  counts <- .resolve_domain_counts(
    domain_names = c("Raw_UNKNOWN"),
    n_participants = 42,
    n_sites = 5
  )

  expect_equal(counts$Raw_UNKNOWN, 42L)
})

test_that(".resolve_domain_counts respects user overrides (#106)", {
  counts <- .resolve_domain_counts(
    domain_names = c("Raw_AE", "Raw_SUBJ"),
    n_participants = 100,
    n_sites = 10,
    user_counts = list(Raw_AE = 999)
  )

  expect_equal(counts$Raw_AE, 999L)
  expect_equal(counts$Raw_SUBJ, 100L) # Not overridden
})

# ── Longitudinal / multi-snapshot ─────────────────────────────────────────────

test_that("generate_data_from_workflows produces multiple snapshots (#106)", {
  set.seed(42)
  test_at_log_threshold()

  fake_workflows <- list(
    wf1 = list(
      meta = list(),
      spec = list(
        Raw_CUSTOM = list(
          col_id = list(type = "character"),
          col_dt = list(type = "date"),
          col_val = list(type = "numeric")
        )
      ),
      steps = list()
    )
  )

  result <- generate_data_from_workflows(
    lWorkflows = fake_workflows,
    n_participants = 30,
    snapshot_count = 3,
    snapshot_width = "months"
  )

  # Should return a named list of 3 snapshots

  expect_type(result, "list")
  expect_length(result, 3)

  # Each snapshot should be a named list containing domain data.frames
  for (snap in result) {
    expect_contains(names(snap), "Raw_CUSTOM")
    expect_s3_class(snap$Raw_CUSTOM, "data.frame")
  }

  # Row counts should be cumulative and non-decreasing
  row_counts <- vapply(result, function(s) nrow(s$Raw_CUSTOM), integer(1))
  expect_true(all(diff(row_counts) >= 0))

  # Last snapshot should have the full target count
  expect_equal(unname(row_counts[3]), 30L)
})

test_that("longitudinal snapshots have cumulative rows for unknown domains (#106)", {
  set.seed(123)
  test_at_log_threshold()

  fake_workflows <- list(
    wf1 = list(
      meta = list(),
      spec = list(
        Raw_EVENTS = list(
          event_id = list(type = "character"),
          event_dt = list(type = "date")
        )
      ),
      steps = list()
    )
  )

  result <- generate_data_from_workflows(
    lWorkflows = fake_workflows,
    n_participants = 20,
    snapshot_count = 4,
    snapshot_width = "months"
  )

  # Verify cumulative pattern: each snapshot should contain all prior rows
  for (i in seq_along(result)[-1]) {
    prev_n <- nrow(result[[i - 1]]$Raw_EVENTS)
    curr_n <- nrow(result[[i]]$Raw_EVENTS)
    expect_gte(curr_n, prev_n)
  }
})

test_that("snapshot names are end-date strings (#106)", {
  set.seed(42)
  test_at_log_threshold()

  fake_workflows <- list(
    wf1 = list(
      meta = list(),
      spec = list(
        Raw_X = list(a = list(type = "character"))
      ),
      steps = list()
    )
  )

  result <- generate_data_from_workflows(
    lWorkflows = fake_workflows,
    n_participants = 10,
    start_date = "2012-01-01",
    snapshot_count = 3,
    snapshot_width = "months"
  )

  snap_names <- names(result)
  expect_length(snap_names, 3)
  # Names should be valid date strings
  parsed <- as.Date(snap_names)
  expect_false(any(is.na(parsed)))
  # Should be 28 days after each snapshot start
  expect_true(all(diff(parsed) > 0))
})

test_that("single snapshot returns flat list (backward compatible) (#106)", {
  set.seed(42)
  test_at_log_threshold()

  fake_workflows <- list(
    wf1 = list(
      meta = list(),
      spec = list(
        Raw_FLAT = list(x = list(type = "character"))
      ),
      steps = list()
    )
  )

  result <- generate_data_from_workflows(
    lWorkflows = fake_workflows,
    n_participants = 10,
    snapshot_count = 1
  )

  # Single snapshot returns a flat named list of data.frames, not nested
  expect_contains(names(result), "Raw_FLAT")
  expect_s3_class(result$Raw_FLAT, "data.frame")
})

# ── generate_unknown_domain with previous_data ─────────────────────────────

test_that("generate_unknown_domain uses cumulative delta with previous_data (#106)", {
  set.seed(42)
  spec <- list(
    col_a = list(type = "character"),
    col_b = list(type = "numeric")
  )
  ctx <- list(data = list(), start_date = "2012-01-01", end_date = "2012-06-30")

  # Generate initial 5 rows
  initial <- generate_unknown_domain("Raw_T", spec, 5, ctx)
  expect_equal(nrow(initial), 5)

  # Generate cumulative up to 8 rows with previous_data
  cumulative <- generate_unknown_domain(
    "Raw_T",
    spec,
    8,
    ctx,
    previous_data = initial
  )
  expect_equal(nrow(cumulative), 8)

  # First 5 rows should be identical to initial
  expect_equal(cumulative[1:5, ], initial)
})

test_that("generate_unknown_domain returns previous_data when delta <= 0 (#106)", {
  set.seed(42)
  spec <- list(col_a = list(type = "character"))
  ctx <- list(data = list(), start_date = "2012-01-01", end_date = "2012-12-31")

  initial <- generate_unknown_domain("Raw_T", spec, 10, ctx)

  # Target is smaller than existing data — should return existing as-is
  result <- generate_unknown_domain(
    "Raw_T",
    spec,
    5,
    ctx,
    previous_data = initial
  )
  expect_equal(nrow(result), 10)
  expect_equal(result, initial)
})

# ── .apply_column_overrides ───────────────────────────────────────────────────

test_that(".apply_column_overrides returns df unchanged when overrides is NULL (#106)", {
  df <- data.frame(a = 1:5, b = letters[1:5], stringsAsFactors = FALSE)
  result <- .apply_column_overrides(df, "Raw_X", NULL)
  expect_equal(result, df)
})

test_that(".apply_column_overrides returns df unchanged when domain not in overrides (#106)", {
  df <- data.frame(a = 1:5, stringsAsFactors = FALSE)
  overrides <- list(Raw_OTHER = list(a = function(n) rep(99L, n)))
  result <- .apply_column_overrides(df, "Raw_X", overrides)
  expect_equal(result, df)
})

test_that(".apply_column_overrides adds new column via function(n) (#106)", {
  df <- data.frame(a = 1:10, stringsAsFactors = FALSE)
  overrides <- list(Raw_X = list(score = function(n) rep(7.5, n)))
  result <- .apply_column_overrides(df, "Raw_X", overrides)
  expect_contains(names(result), "score")
  expect_equal(result$score, rep(7.5, 10))
})

test_that(".apply_column_overrides replaces existing column via function(n) (#106)", {
  df <- data.frame(val = 1:5, stringsAsFactors = FALSE)
  overrides <- list(Raw_X = list(val = function(n) rep(0L, n)))
  result <- .apply_column_overrides(df, "Raw_X", overrides)
  expect_equal(result$val, rep(0L, 5))
})

test_that(".apply_column_overrides passes df to function(n, df) (#106)", {
  df <- data.frame(base_val = c(1, 2, 3, 4, 5), stringsAsFactors = FALSE)
  overrides <- list(Raw_X = list(double_val = function(n, df) df$base_val * 2))
  result <- .apply_column_overrides(df, "Raw_X", overrides)
  expect_contains(names(result), "double_val")
  expect_equal(result$double_val, c(2, 4, 6, 8, 10))
})

test_that(".apply_column_overrides samples vector with replacement (#106)", {
  set.seed(42)
  df <- data.frame(x = 1:20, stringsAsFactors = FALSE)
  overrides <- list(Raw_X = list(unit = c("mg/dL", "mmol/L")))
  result <- .apply_column_overrides(df, "Raw_X", overrides)
  expect_equal(nrow(result), 20)
  expect_in(result$unit, c("mg/dL", "mmol/L"))
})

test_that(".apply_column_overrides broadcasts scalar to all rows (#106)", {
  df <- data.frame(x = 1:8, stringsAsFactors = FALSE)
  overrides <- list(Raw_X = list(category = "CHEMISTRY"))
  result <- .apply_column_overrides(df, "Raw_X", overrides)
  expect_equal(result$category, rep("CHEMISTRY", 8))
})

test_that(".apply_column_overrides handles multiple columns in one call (#106)", {
  df <- data.frame(a = 1:5, stringsAsFactors = FALSE)
  overrides <- list(
    Raw_X = list(
      col1 = function(n) rep("A", n),
      col2 = function(n) seq_len(n),
      col3 = "fixed"
    )
  )
  result <- .apply_column_overrides(df, "Raw_X", overrides)
  expect_contains(names(result), c("col1", "col2", "col3"))
  expect_equal(result$col1, rep("A", 5))
  expect_equal(result$col2, 1:5)
  expect_equal(result$col3, rep("fixed", 5))
})

# ── column_overrides integration via generate_data_from_workflows ─────────────
# make_override_workflows() lives in helper-study-fixtures.R.

test_that("column_overrides function(n) adds new column to generated domain (#106)", {
  set.seed(42)
  test_at_log_threshold()
  result <- generate_data_from_workflows(
    lWorkflows = make_override_workflows(),
    n_participants = 20,
    column_overrides = list(
      Raw_CUSTOM = list(score_val = function(n) round(runif(n, 0, 10), 1))
    )
  )
  expect_contains(names(result$Raw_CUSTOM), "score_val")
  expect_equal(nrow(result$Raw_CUSTOM), 20)
  expect_true(all(
    result$Raw_CUSTOM$score_val >= 0 & result$Raw_CUSTOM$score_val <= 10
  ))
})

test_that("column_overrides function(n, df) can derive from existing columns (#106)", {
  set.seed(42)
  test_at_log_threshold()
  result <- generate_data_from_workflows(
    lWorkflows = make_override_workflows(),
    n_participants = 15,
    column_overrides = list(
      Raw_CUSTOM = list(
        double_val = function(n, df) df$base_val * 2
      )
    )
  )
  expect_contains(names(result$Raw_CUSTOM), "double_val")
  expect_equal(result$Raw_CUSTOM$double_val, result$Raw_CUSTOM$base_val * 2)
})

test_that("column_overrides vector is sampled into generated domain (#106)", {
  set.seed(42)
  test_at_log_threshold()
  result <- generate_data_from_workflows(
    lWorkflows = make_override_workflows(),
    n_participants = 30,
    column_overrides = list(
      Raw_CUSTOM = list(unit = c("mg/dL", "mmol/L", "g/L"))
    )
  )
  expect_contains(names(result$Raw_CUSTOM), "unit")
  expect_in(result$Raw_CUSTOM$unit, c("mg/dL", "mmol/L", "g/L"))
})

test_that("column_overrides scalar is broadcast to all rows (#106)", {
  set.seed(42)
  test_at_log_threshold()
  result <- generate_data_from_workflows(
    lWorkflows = make_override_workflows(),
    n_participants = 10,
    column_overrides = list(
      Raw_CUSTOM = list(category = "FIXED")
    )
  )
  expect_contains(names(result$Raw_CUSTOM), "category")
  expect_true(all(result$Raw_CUSTOM$category == "FIXED"))
})

test_that("column_overrides replaces an existing column (#106)", {
  set.seed(42)
  test_at_log_threshold()
  result <- generate_data_from_workflows(
    lWorkflows = make_override_workflows(),
    n_participants = 10,
    column_overrides = list(
      Raw_CUSTOM = list(label = function(n) rep("OVERRIDE", n))
    )
  )
  expect_true(all(result$Raw_CUSTOM$label == "OVERRIDE"))
})

test_that("column_overrides applies to multiple domains independently (#106)", {
  set.seed(42)
  test_at_log_threshold()
  wf <- list(
    wf1 = list(
      meta = list(),
      spec = list(
        Raw_A = list(x = list(type = "numeric")),
        Raw_B = list(y = list(type = "character"))
      ),
      steps = list()
    )
  )
  result <- generate_data_from_workflows(
    lWorkflows = wf,
    n_participants = 10,
    column_overrides = list(
      Raw_A = list(tag = "domain_a"),
      Raw_B = list(tag = "domain_b")
    )
  )
  expect_equal(unique(result$Raw_A$tag), "domain_a")
  expect_equal(unique(result$Raw_B$tag), "domain_b")
})

test_that("column_overrides NULL leaves output unchanged (backward compat) (#106)", {
  set.seed(42)
  test_at_log_threshold()
  result_no_override <- generate_data_from_workflows(
    lWorkflows = make_override_workflows(),
    n_participants = 10
  )
  set.seed(42)
  result_null_override <- generate_data_from_workflows(
    lWorkflows = make_override_workflows(),
    n_participants = 10,
    column_overrides = NULL
  )
  expect_equal(result_no_override, result_null_override)
})

test_that("a domain matching the registry's expected spec is generated via the registry tier", {
  set.seed(9137)
  test_at_log_threshold()

  fake_workflows <- list(
    wf1 = list(
      meta = list(),
      spec = list(
        Raw_STUDY = list(
          studyid = list(required = TRUE, type = "character"),
          protocol_number = list(required = TRUE, type = "character"),
          nickname = list(required = TRUE, type = "character"),
          protocol_title = list(required = TRUE, type = "character"),
          phase = list(required = TRUE, type = "character"),
          num_plan_site = list(required = TRUE, type = "integer"),
          num_plan_subj = list(required = TRUE, type = "integer"),
          act_fpfv = list(required = TRUE, type = "Date"),
          est_fpfv = list(required = TRUE, type = "Date"),
          est_lpfv = list(required = TRUE, type = "Date"),
          est_lplv = list(required = TRUE, type = "Date"),
          db_lock_dt = list(required = TRUE, type = "Date")
        ),
        Raw_SITE = list(
          studyid = list(required = TRUE, type = "character"),
          invid = list(required = TRUE, type = "character"),
          Country = list(required = TRUE, type = "character"),
          State = list(required = TRUE, type = "character"),
          City = list(required = TRUE, type = "character"),
          site_status = list(required = TRUE, type = "character"),
          InvestigatorFirstName = list(required = TRUE, type = "character"),
          InvestigatorLastName = list(required = TRUE, type = "character")
        )
      ),
      steps = list()
    )
  )

  result <- generate_data_from_workflows(
    lWorkflows = fake_workflows,
    n_participants = 20,
    n_sites = 5
  )

  expect_s3_class(result$Raw_SITE, "data.frame")
  expect_equal(nrow(result$Raw_SITE), 5)
  expect_contains(
    names(result$Raw_SITE),
    c("invid", "Country", "State", "City", "site_status")
  )
})

test_that("column_overrides are applied on every snapshot in multi-snapshot mode (#106)", {
  set.seed(42)
  test_at_log_threshold()
  result <- generate_data_from_workflows(
    lWorkflows = make_override_workflows(),
    n_participants = 20,
    snapshot_count = 3,
    snapshot_width = "months",
    column_overrides = list(
      Raw_CUSTOM = list(flag = "HOT")
    )
  )
  for (snap in result) {
    expect_contains(names(snap$Raw_CUSTOM), "flag")
    expect_true(all(snap$Raw_CUSTOM$flag == "HOT"))
  }
})

# ── add_new_var_data unknown-column fallback (utils.R) ────────────────────────

test_that("add_new_var_data falls back to type-based generation for unknown column (#106)", {
  # score_val has no named generator function; the tryCatch in add_new_var_data
  # should fill it via generate_column_by_type rather than throwing.
  n <- 10L
  vars <- list(score_val = list(type = "numeric"))
  args <- list(default = list(n))
  orig_spec <- list(score_val = list(type = "numeric"))

  result <- add_new_var_data(NULL, vars, args, orig_spec)
  expect_s3_class(result, "data.frame")
  expect_equal(nrow(result), n)
  expect_contains(names(result), "score_val")
  expect_type(result$score_val, "double")
})

test_that("add_new_var_data still throws for non-missing-function errors (#106)", {
  n <- 5L
  # Use a known function that will error for a different reason (wrong arg type)
  vars <- list(studyid = list())
  args <- list(default = list("not_a_number"))
  orig_spec <- list(studyid = list())

  # Should propagate the error (not silently swallow it)
  expect_error(add_new_var_data(NULL, vars, args, orig_spec))
})

test_that("unknown spec column in workflow does not drop to type-based fallback tier (#106)", {
  # A workflow spec with a column (mystery_score) that has no generator should
  test_at_log_threshold()
  # still produce a structurally correct domain via the registry/legacy tier,
  # not degrade to the full type-based fallback for the whole domain.
  set.seed(42)
  wf <- list(
    wf1 = list(
      meta = list(),
      spec = list(
        Raw_CUSTOM = list(
          id_col = list(type = "character"),
          mystery_score = list(type = "numeric") # no mystery_score() function exists
        )
      ),
      steps = list()
    )
  )
  result <- generate_data_from_workflows(
    lWorkflows = wf,
    n_participants = 15
  )
  expect_contains(names(result$Raw_CUSTOM), "mystery_score")
  expect_type(result$Raw_CUSTOM$mystery_score, "double")
  expect_equal(nrow(result$Raw_CUSTOM), 15)
})

# ── Spec preparation and generation-tier branches ─────────────────────────────

test_that("prepare_combined_specs_for_generation keeps core order under desired_specs (#noissue)", {
  specs <- list(
    Raw_VS = list(subjid = list(required = TRUE)),
    Raw_SUBJ = list(subjid = list(required = TRUE)),
    Raw_SITE = list(invid = list(required = TRUE)),
    Raw_VISIT = list(subjid = list(required = TRUE))
  )

  prepared <- prepare_combined_specs_for_generation(
    specs,
    desired_specs = c("Raw_VS", "Raw_VISIT", "Raw_SITE", "Raw_SUBJ")
  )

  expect_named(prepared, c("Raw_SITE", "Raw_SUBJ", "Raw_VISIT", "Raw_VS"))
})

test_that("generate_data_from_workflows warns when no domains remain (#106)", {
  test_at_log_threshold()

  wf <- list(
    wf1 = list(
      meta = list(),
      spec = list(Mapped_SUBJ = list(subjid = list(type = "character"))),
      steps = list()
    )
  )

  expect_warning(
    result <- generate_data_from_workflows(wf, desired_domains = character(0)),
    "No Raw_[*] domains found"
  )
  expect_equal(result, list())
})

test_that("a workflow-supplied Raw_VISIT spec is restored and generated via the registry", {
  set.seed(42)
  test_at_log_threshold()

  wf <- list(
    wf1 = list(
      meta = list(),
      spec = list(
        Raw_SUBJ = list(
          studyid = list(type = "character"),
          subjid = list(type = "character"),
          subject_nsv = list(type = "character"),
          invid = list(type = "character"),
          country = list(type = "character"),
          enrollyn = list(type = "character"),
          enrolldt = list(type = "Date"),
          timeonstudy = list(type = "numeric"),
          firstparticipantdate = list(type = "Date"),
          firstdosedate = list(type = "Date"),
          timeontreatment = list(type = "numeric")
        ),
        Raw_VISIT = list(
          subjid = list(type = "character"),
          foldername = list(type = "character"),
          instancename = list(type = "character"),
          visit_dt = list(type = "Date")
        )
      ),
      steps = list()
    )
  )

  result <- generate_data_from_workflows(wf, n_participants = 6, n_sites = 2)

  expect_contains(
    names(result$Raw_VISIT),
    c("subjid", "foldername", "instancename", "visit_dt")
  )
  expect_gte(nrow(result$Raw_VISIT), 6)
})

# Raw_STUDY resolves to a single row, so its per-snapshot count vector takes the
# rep(max_n, snapshot_count) branch rather than count_gen(); its generator also
# succeeds as a legacy Raw_*() function across both snapshots.
test_that("single-row domains repeat their count across snapshots via the legacy tier", {
  set.seed(42)
  test_at_log_threshold()

  wf <- list(
    wf1 = list(
      meta = list(),
      spec = list(
        Raw_STUDY = list(
          nickname = list(type = "character"),
          protocol_title = list(type = "character")
        )
      ),
      steps = list()
    )
  )

  snapshots <- generate_data_from_workflows(
    wf,
    n_participants = 4,
    n_sites = 2,
    snapshot_count = 2
  )

  expect_length(snapshots, 2)
  expect_equal(nrow(snapshots[[1]]$Raw_STUDY), 1)
  # Legacy Raw_STUDY appends one row per snapshot from previous_data.
  expect_equal(nrow(snapshots[[2]]$Raw_STUDY), 2)
  expect_named(
    snapshots[[1]]$Raw_STUDY,
    c("nickname", "protocol_title"),
    ignore.order = TRUE
  )
})

test_that("generate_data_from_workflows threads risk_profile to Raw_VS (#143)", {
  test_at_log_threshold()
  # This path previously assembled `registry_context` without
  # `risk_profile`, so `Raw_VS` silently fell back to the built-in profile
  # and the argument had no effect here.
  skip_if_not_installed("gsm.mapping")
  set.seed(6125)

  vs_workflows <- list(
    vs = list(
      spec = list(
        # `Raw_VS` carries no `invid`; site targeting reads it from `Raw_SUBJ`
        # and the roster from `Raw_SITE`, so the upstream domains must be in
        # the spec for there to be sites to target at all.
        Raw_STUDY = list(
          studyid = list(type = "character"),
          protocol_number = list(type = "character")
        ),
        Raw_SITE = list(
          studyid = list(type = "character"),
          invid = list(type = "character"),
          pi_number = list(type = "character"),
          Country = list(type = "character"),
          State = list(type = "character"),
          City = list(type = "character"),
          country = list(type = "character")
        ),
        Raw_SUBJ = list(
          studyid = list(type = "character"),
          subjid = list(type = "character"),
          subject_nsv = list(type = "character"),
          invid = list(type = "character"),
          country = list(type = "character"),
          enrollyn = list(type = "character"),
          enrolldt = list(type = "Date"),
          timeonstudy = list(type = "numeric"),
          firstparticipantdate = list(type = "Date"),
          firstdosedate = list(type = "Date"),
          timeontreatment = list(type = "numeric")
        ),
        Raw_VISIT = list(
          subjid = list(type = "character"),
          instancename = list(type = "character"),
          foldername = list(type = "character"),
          visit_dt = list(type = "Date")
        ),
        Raw_VS = make_vs_full_spec()
      ),
      steps = list()
    )
  )

  # Every site red, so the profile's effect is unambiguous: if it reached
  # `Raw_VS`, no site sits near the normal-band floor.
  result <- generate_data_from_workflows(
    lWorkflows = vs_workflows,
    n_participants = 20,
    n_sites = 5,
    study_id = "TEST-VS",
    # `Raw_VISIT` counts subjects (drawn without replacement), so this must not
    # exceed `n_participants`; visits per subject come from the schedule.
    domain_counts = list(Raw_VISIT = 20),
    risk_profile = list(
      dPctRed = 1,
      dPctAmber = 0,
      dRateNormal = 0.05,
      dRateAmber = 0.25,
      dRateRed = 0.45
    )
  )

  vs_sited <- attach_vs_site(as.data.frame(result$Raw_VS), result)
  rates <- site_repeat_rate(vs_sited, strValueCol = "weight")
  rates <- rates[!is.na(rates$rate), ]

  # Guard against a false pass: the tier-2/3 fallbacks generate `Raw_VS`
  # without ever consulting the profile, and they do so silently.
  expect_equal(nrow(rates), 5)
  expect_true(all(rates$rate >= 0.30))
})

test_that("a failing registered Raw_VS raises instead of falling back (#143)", {
  test_at_log_threshold()
  skip_if_not_installed("gsm.mapping")
  set.seed(4817)

  chr <- function(...) {
    stats::setNames(rep(list(list(type = "character")), length(c(...))), c(...))
  }
  dt <- function(...) {
    stats::setNames(rep(list(list(type = "Date")), length(c(...))), c(...))
  }

  vs_workflows <- list(
    vs = list(
      spec = list(
        Raw_STUDY = chr("studyid", "protocol_number"),
        Raw_SITE = chr(
          "studyid",
          "invid",
          "pi_number",
          "Country",
          "State",
          "City",
          "country"
        ),
        Raw_SUBJ = c(
          chr(
            "studyid",
            "subjid",
            "subject_nsv",
            "invid",
            "country",
            "enrollyn"
          ),
          dt("enrolldt", "firstparticipantdate", "firstdosedate"),
          list(
            timeonstudy = list(type = "numeric"),
            timeontreatment = list(type = "numeric")
          )
        ),
        Raw_VISIT = c(
          chr("subjid", "instancename", "foldername"),
          dt("visit_dt")
        ),
        Raw_VS = make_vs_full_spec()
      ),
      steps = list()
    )
  )

  # Simulates e.g. an unmatched visit being rejected during scheduling. The
  # registry generator for a registered domain must surface this, not let a
  # generic Raw_VS (without scheduled dates or targeted rates) stand in for it.
  testthat::local_mocked_bindings(
    assign_schedule_dates = function(...) stop("unmatched visit")
  )

  expect_error(
    generate_data_from_workflows(
      lWorkflows = vs_workflows,
      n_participants = 20,
      n_sites = 5,
      study_id = "TEST-VS",
      domain_counts = list(Raw_VISIT = 20)
    ),
    "unmatched visit"
  )
})

test_that("an invalid risk_profile is rejected identically on every route (#143)", {
  test_at_log_threshold()
  # The rules live in `.resolve_risk_profile()`, which every route passes
  # through, so a profile must be accepted or rejected the same way whether it
  # arrives via a study config or via this entry point. Previously only the
  # config path validated: here the registry error was swallowed by the
  # `tryCatch()` in `.generate_single_snapshot()`, which treats any failure as
  # "no registry entry" and quietly fell back to generic generation, handing
  # back Raw_VS data that ignored the requested profile.
  vs_workflows <- list(
    vs = list(spec = list(Raw_VS = make_vs_test_spec()), steps = list())
  )

  invalid <- list(
    impossible_pcts = list(dPctRed = 0.9, dPctAmber = 0.9),
    misspelled_field = list(dPctRed = 0.1, dPctRedd = 0.2),
    bad_window = list(nWindowLength = 1),
    unknown_vital = list(vVitals = "glucose")
  )

  for (profile in invalid) {
    config_msg <- tryCatch(
      {
        validate_study_config(
          create_study_config("VS-PARITY", risk_profile = profile)
        )
        NA_character_
      },
      error = conditionMessage
    )

    workflow_msg <- tryCatch(
      {
        generate_data_from_workflows(
          lWorkflows = vs_workflows,
          n_participants = 12,
          n_sites = 3,
          risk_profile = profile
        )
        NA_character_
      },
      error = conditionMessage
    )

    # Both routes must reject, and say the same thing when they do.
    expect_false(is.na(config_msg))
    expect_identical(workflow_msg, config_msg)
  }

  # A valid profile still generates rather than being over-eagerly rejected.
  expect_no_error(
    generate_data_from_workflows(
      lWorkflows = vs_workflows,
      n_participants = 12,
      n_sites = 3,
      risk_profile = list(dPctRed = 0.2, dPctAmber = 0.3)
    )
  )
})

test_that("Raw_VS registry generation requires a usable Raw_STUDY (#143)", {
  upstream <- c("Raw_SITE", "Raw_SUBJ", "Raw_VISIT")
  expect_false(.registry_prerequisites_met("Raw_VS", upstream))
  expect_true(.registry_prerequisites_met("Raw_VS", c("Raw_STUDY", upstream)))
})
