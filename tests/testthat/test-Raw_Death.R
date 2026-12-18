test_that("death_dt generates dates within the 28-day window from start (#120)", {
  set.seed(101)
  start <- as.Date("2020-06-15")

  d <- death_dt(50, start)

  expect_s3_class(d, "Date")
  expect_length(d, 50)
  expect_true(all(d >= start & d <= start + 27))
})

test_that("deathcls samples only the expected death classifications (#120)", {
  set.seed(101)

  x <- deathcls(1000)

  expect_type(x, "character")
  expect_length(x, 1000)
  expect_setequal(unique(x), death_classes)
  expect_named(which.max(table(x)), "Progressive Disease")
})

test_that("deathcls handles edge-case sizes (#120)", {
  expect_length(deathcls(0), 0)

  single <- deathcls(1)
  expect_length(single, 1)
  expect_in(single, death_classes)
})

test_that("Raw_Death generates a complete dataset from scratch (#120)", {
  set.seed(42)
  spec <- make_death_test_spec()
  data <- make_death_test_data()
  start_date <- as.Date("2012-01-01")

  res <- Raw_Death(
    data,
    previous_data = list(),
    spec = spec,
    startDate = start_date,
    n = 5
  )

  expect_s3_class(res, "data.frame")
  expect_equal(nrow(res), 5)
  expect_named(res, c("subjid", "studyid", "death_dt", "deathcls"))
  expect_in(res$subjid, data$Raw_SUBJ$subjid)
  expect_equal(anyDuplicated(res$subjid), 0)
  expect_true(all(res$studyid == "PROT-001"))
  expect_s3_class(res$death_dt, "Date")
  expect_true(all(res$death_dt >= start_date & res$death_dt <= start_date + 27))
  expect_type(res$deathcls, "character")
  expect_in(res$deathcls, death_classes)
})

test_that("Raw_Death appends only the delta rows to previous data (#120)", {
  set.seed(42)
  spec <- make_death_test_spec()
  data <- make_death_test_data()
  start_date <- as.Date("2012-01-01")

  first <- Raw_Death(
    data,
    previous_data = list(),
    spec = spec,
    startDate = start_date,
    n = 3
  )
  second <- Raw_Death(
    data,
    previous_data = list(Raw_Death = first),
    spec = spec,
    startDate = start_date,
    n = 7
  )

  expect_equal(nrow(second), 7)
  expect_equal(second[seq_len(3), ], first)
  expect_in(second$deathcls, death_classes)
})

test_that("Raw_Death returns previous data unchanged when target count is met (#120)", {
  set.seed(42)
  spec <- make_death_test_spec()
  data <- make_death_test_data()
  start_date <- as.Date("2012-01-01")

  first <- Raw_Death(
    data,
    previous_data = list(),
    spec = spec,
    startDate = start_date,
    n = 4
  )
  again <- Raw_Death(
    data,
    previous_data = list(Raw_Death = first),
    spec = spec,
    startDate = start_date,
    n = 4
  )

  expect_identical(again, first)
})

test_that("Raw_Death renames columns per source_col in the spec (#120)", {
  set.seed(42)
  spec <- make_death_test_spec()
  spec$Raw_Death$deathcls$source_col <- "DEATHCLS"
  data <- make_death_test_data()

  res <- Raw_Death(
    data,
    previous_data = list(),
    spec = spec,
    startDate = as.Date("2012-01-01"),
    n = 5
  )

  expect_contains(names(res), "DEATHCLS")
  expect_disjoint(names(res), "deathcls")
  expect_in(res$DEATHCLS, death_classes)
})

test_that("domain registry exposes Raw_Death with expected schema and count function (#120)", {
  registry <- get_domain_registry()

  expect_contains(names(registry), "Raw_Death")

  entry <- registry$Raw_Death
  expect_equal(
    sort(names(entry)),
    sort(c("dataset", "required_inputs", "count_fn", "generate_fn"))
  )
  expect_equal(entry$dataset, "Raw_Death")
  expect_true(is.function(entry$count_fn))
  expect_true(is.function(entry$generate_fn))

  counts <- list(subject_count = c(85, 170, 200))
  expect_equal(entry$count_fn(counts, 1), 1)
  expect_equal(entry$count_fn(counts, 2), 2)
  expect_equal(entry$count_fn(counts, 3), 3)
})

test_that("Raw_Death registry adapter generates and increments data (#120)", {
  set.seed(42)
  context <- list(
    data = make_death_test_data(),
    previous_data = list(),
    combined_specs = make_death_test_spec(),
    n = 5,
    start_date = as.Date("2012-01-01")
  )

  df <- generate_domain_from_registry("Raw_Death", context)

  expect_s3_class(df, "data.frame")
  expect_equal(nrow(df), 5)
  expect_named(df, c("subjid", "studyid", "death_dt", "deathcls"))
  expect_in(df$deathcls, death_classes)

  context$previous_data <- list(Raw_Death = df)
  context$n <- 8
  df2 <- generate_domain_from_registry("Raw_Death", context)

  expect_equal(nrow(df2), 8)
  expect_equal(df2[seq_len(5), ], df)

  context$previous_data <- list(Raw_Death = df2)
  df3 <- generate_domain_from_registry("Raw_Death", context)

  expect_equal(df3, df2)
})

make_death_timing_data <- function() {
  end <- as.Date("2012-04-28")
  subj <- data.frame(
    subjid = sprintf("S%04d", 1:12),
    enrollyn = c(rep("Y", 11), "N"),
    drv_enrollment_dt = c(
      end - c(80, 70, 60, 50, 40, 35), # enrolled long enough for 31-90 days
      end - c(20, 10, 5, 2, 0), # recent enrollments
      as.Date(NA)
    )
  )
  death <- data.frame(
    studyid = "AA",
    subjid = c("S0007", "S0008", "S0009", "S0010", "S0011", "S0012"),
    death_dt = as.Date("2012-04-01"),
    deathcls = "Adverse Event"
  )
  list(subj = subj, death = death, end = end)
}

death_days <- function(death, subj) {
  enrl <- subj$drv_enrollment_dt[match(death$subjid, subj$subjid)]
  as.integer(death$death_dt - enrl) + 1L
}

test_that("completion deaths use available death slots without increasing the target", {
  d <- make_death_timing_data()
  studcomp <- data.frame(
    subjid = c("S0001", "S0002", "S0003", "S0004", "S0005", "S0006", "S0007"),
    compyn = "N",
    compreas = "Death"
  )
  reconciled <- .reconcile_death_records(d$death, studcomp, d$subj, n_previous = 1L)
  expect_equal(nrow(reconciled$death), nrow(d$death))
  expect_identical(reconciled$death[1, ], d$death[1, ])
  required <- reconciled$studcomp$subjid[reconciled$studcomp$compreas == "Death"]
  expect_true(all(required %in% reconciled$death$subjid))
  expect_equal(sum(reconciled$studcomp$compreas == "Physician Decision"), 1L)

  timed <- apply_death_timing(
    reconciled$death, d$subj, d$end, n_previous = 1L,
    studcomp = reconciled$studcomp
  )
  expect_equal(nrow(timed), nrow(d$death))
  expect_true(all(required %in% timed$subjid))
  expect_false(anyDuplicated(timed$subjid) > 0L)
})

test_that("apply_death_timing dates new deaths 1-30 days after enrollment and moves every third into 31-90 days (#617)", {
  d <- make_death_timing_data()

  res <- apply_death_timing(d$death, d$subj, endDate = d$end)

  expect_equal(nrow(res), nrow(d$death))
  expect_false(anyDuplicated(res$subjid) > 0)
  days <- death_days(res, d$subj)
  enrolled <- res$subjid %in% d$subj$subjid[d$subj$enrollyn == "Y"]

  third <- seq_len(nrow(res)) %% 3L == 0L
  expect_true(all(days[third] >= 31L & days[third] <= 90L))
  # Reassigned rows take subjects enrolled long enough, not the drawn ones.
  expect_disjoint(res$subjid[third], d$death$subjid)
  other <- !third & enrolled
  expect_true(all(days[other] >= 1L & days[other] <= 30L))
  expect_true(all(res$death_dt[enrolled] <= d$end))
  # Deaths of non-enrolled subjects keep the generated date.
  expect_equal(res$death_dt[!enrolled & !third], d$death$death_dt[!enrolled & !third])
  expect_equal(res$deathcls, d$death$deathcls)
})

test_that("apply_death_timing leaves earlier snapshot rows unchanged (#617)", {
  d <- make_death_timing_data()

  res <- apply_death_timing(d$death, d$subj, endDate = d$end, n_previous = 3)

  expect_identical(res[1:3, ], d$death[1:3, ])
  days <- death_days(res, d$subj)
  expect_true(days[[6]] >= 31L && days[[6]] <= 90L)
  expect_true(all(days[4:5] >= 1L & days[4:5] <= 30L))
})

test_that("apply_death_timing keeps the drawn subject when nobody has been enrolled 31 days (#617)", {
  d <- make_death_timing_data()
  subj <- d$subj
  subj$drv_enrollment_dt[1:6] <- d$end - 5

  res <- apply_death_timing(d$death, subj, endDate = d$end)

  expect_equal(res$subjid, d$death$subjid)
  days <- death_days(res, subj)
  enrolled <- !is.na(days)
  expect_true(all(days[enrolled] >= 1L & days[enrolled] <= 30L))
})

test_that("apply_death_timing adds a death for each STUDCOMP Death reason without one (#617)", {
  d <- make_death_timing_data()
  studcomp <- data.frame(
    subjid = c("S0003", "S0004", "S0007", "S0012"),
    compyn = "N",
    compreas = c("Death", "Lost to Follow-Up", "Death", "Death")
  )

  res <- apply_death_timing(d$death, d$subj, endDate = d$end, studcomp = studcomp)
  plain <- apply_death_timing(d$death, d$subj, endDate = d$end)

  # S0007 already has a death and S0012 is not enrolled, so only S0003 is added.
  expect_equal(res[seq_len(nrow(plain)), ], plain)
  expect_equal(nrow(res), nrow(plain) + 1L)
  added <- res[nrow(res), ]
  expect_equal(added$subjid, "S0003")
  expect_equal(added[, c("studyid", "deathcls")], plain[nrow(plain), c("studyid", "deathcls")], ignore_attr = TRUE)
  days <- death_days(added, d$subj)
  expect_true(days >= 1L && days <= 30L)

  # Carried-over rows stay put, and re-running adds nothing.
  again <- apply_death_timing(res, d$subj, endDate = d$end, n_previous = nrow(res), studcomp = studcomp)
  expect_identical(again, res)
  # Appends even when the snapshot added no new death rows.
  kept <- apply_death_timing(d$death, d$subj, endDate = d$end, n_previous = nrow(d$death), studcomp = studcomp)
  expect_identical(kept[seq_len(nrow(d$death)), ], d$death)
  expect_equal(kept$subjid[nrow(kept)], "S0003")
})

test_that("apply_death_timing draws no random numbers and is idempotent (#617)", {
  d <- make_death_timing_data()

  set.seed(1)
  before <- .Random.seed
  res <- apply_death_timing(d$death, d$subj, endDate = d$end)
  expect_identical(.Random.seed, before)
  expect_identical(
    apply_death_timing(res, d$subj, endDate = d$end, n_previous = nrow(res)),
    res
  )
})

test_that("apply_death_timing passes through frames it cannot align (#617)", {
  d <- make_death_timing_data()
  renamed <- dplyr::rename(d$death, DEATH_DT = death_dt)

  expect_null(apply_death_timing(NULL, d$subj, endDate = d$end))
  expect_identical(apply_death_timing(renamed, d$subj, endDate = d$end), renamed)
  expect_identical(apply_death_timing(d$death, NULL, endDate = d$end), d$death)
})

test_that("a simulated study with deaths covers both premature death windows (#617)", {
  test_at_log_threshold()
  skip_if_not_installed("gsm.mapping")
  set.seed(1235)
  snapshots <- suppressWarnings(generate_rawdata_for_single_study(
    SnapshotCount = 3,
    SnapshotWidth = "months",
    ParticipantCount = 1000,
    SiteCount = 150,
    StudyID = "AA-AA-000-0000",
    workflow_path = "workflow/1_mappings",
    mappings = c("SUBJ", "ENROLL", "STUDCOMP", "SITE", "STUDY", "Death"),
    package = "gsm.mapping",
    desired_specs = NULL
  ))

  final <- snapshots[[length(snapshots)]]
  subj <- final$Raw_SUBJ
  expect_contains(
    subj$drv_premature_death_status,
    c("Premature Death (1-30 days)", "Premature Death (31-90 days)")
  )
  enrl <- subj$drv_enrollment_dt[match(final$Raw_Death$subjid, subj$subjid)]
  expect_true(all(final$Raw_Death$death_dt[!is.na(enrl)] >= enrl[!is.na(enrl)]))
})

test_that(".death_count keeps the 1/85 default and scales with death_rate (#617)", {
  n <- c(1, 84, 85, 86, 170, 1000, 8500)
  expect_equal(.death_count(n), ceiling(n / 85))
  expect_equal(.death_count(n, NULL), ceiling(n / 85))
  expect_equal(.death_count(c(50, 1000), 0.1), c(5, 100))
  expect_equal(.death_count(100, 0), 0)
})

test_that("death_rate sets the number of deaths in the config and legacy paths (#617)", {
  test_at_log_threshold()
  skip_if_not_installed("gsm.mapping")
  mappings <- c("SUBJ", "ENROLL", "STUDY", "SITE", "Death")

  set.seed(1234)
  default <- suppressWarnings(generate_study_snapshots(
    "TEST", 60, 6, 2, "1 month", mappings
  ))
  set.seed(1234)
  raised <- suppressWarnings(generate_study_snapshots(
    "TEST", 60, 6, 2, "1 month", mappings,
    death_rate = 0.1
  ))
  expect_equal(nrow(default[[2]]$Raw_Death), ceiling(60 / 85))
  expect_equal(nrow(raised[[2]]$Raw_Death), 6)
  # Domains generated before Raw_Death are unaffected.
  expect_identical(raised[[1]]$Raw_SUBJ$subjid, default[[1]]$Raw_SUBJ$subjid)

  set.seed(1234)
  legacy <- suppressWarnings(generate_rawdata_for_single_study(
    SnapshotCount = 2,
    SnapshotWidth = "months",
    ParticipantCount = 60,
    SiteCount = 6,
    StudyID = "TEST",
    workflow_path = "workflow/1_mappings",
    mappings = mappings,
    package = "gsm.mapping",
    death_rate = 0.1
  ))
  expect_equal(nrow(legacy[[2]]$Raw_Death), 6)
})

test_that("death_rate = 0 leaves no unbacked Death completion reasons (#617)", {
  test_at_log_threshold()
  skip_if_not_installed("gsm.mapping")
  mappings <- c("SUBJ", "ENROLL", "STUDY", "SITE", "STUDCOMP", "Death")

  set.seed(1234)
  snapshots <- suppressWarnings(generate_study_snapshots(
    "TEST", 300, 6, 2, "1 month", mappings,
    death_rate = 0
  ))
  for (snapshot in snapshots) {
    expect_equal(NROW(snapshot$Raw_Death), 0)
    expect_false(any(snapshot$Raw_STUDCOMP$compreas %in% "Death"))
  }
  set.seed(1234)
  legacy <- suppressWarnings(generate_rawdata_for_single_study(
    SnapshotCount = 2,
    SnapshotWidth = "months",
    ParticipantCount = 300,
    SiteCount = 6,
    StudyID = "TEST",
    workflow_path = "workflow/1_mappings",
    mappings = mappings,
    package = "gsm.mapping",
    death_rate = 0
  ))
  for (snapshot in legacy) {
    expect_equal(NROW(snapshot$Raw_Death), 0)
    expect_false(any(snapshot$Raw_STUDCOMP$compreas %in% "Death"))
  }
})

test_that("study completion death reasons fit within the configured death target", {
  test_at_log_threshold()
  skip_if_not_installed("gsm.mapping")
  mappings <- c("SUBJ", "ENROLL", "STUDY", "SITE", "STUDCOMP", "Death")
  set.seed(1234)
  snapshots <- suppressWarnings(generate_study_snapshots(
    "TEST", 300, 6, 2, "1 month", mappings
  ))
  for (snapshot in snapshots) {
    expect_equal(nrow(snapshot$Raw_Death), .death_count(nrow(snapshot$Raw_SUBJ)))
    reasons <- snapshot$Raw_STUDCOMP
    reasons <- reasons$subjid[reasons$compyn %in% "N" & reasons$compreas %in% "Death"]
    enrolled <- snapshot$Raw_SUBJ$subjid[snapshot$Raw_SUBJ$enrollyn %in% "Y"]
    expect_true(all(intersect(reasons, enrolled) %in% snapshot$Raw_Death$subjid))
  }
})

test_that("death_rate is appended after existing study builder arguments (#617)", {
  builders <- list(
    create_longitudinal_study,
    quick_longitudinal_study,
    create_multiple_longitudinal_studies,
    generate_study_snapshots
  )
  for (builder in builders) {
    expect_identical(utils::tail(names(formals(builder)), 1), "death_rate")
  }
})
