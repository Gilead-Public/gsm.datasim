test_that("subjectid builds sequential S-prefixed identifiers", {
  expect_equal(subjectid(3), c("S1", "S2", "S3"))
  expect_length(subjectid(10), 10)
})

test_that("subject_to_enrollment draws subjects and derives subjectid", {
  set.seed(5813)
  data <- make_enroll_data()

  res <- subject_to_enrollment(4, data, previous_data = NULL)

  expect_named(res, c("subjid", "invid", "country", "enrollyn", "subjectid"))
  expect_equal(nrow(res), 4)
  expect_equal(res$subjectid, paste0("XX-", res$subjid))
})

# Passing already-enrolled subjids exercises the pool-exclusion branch.
test_that("subject_to_enrollment excludes previously enrolled subjects", {
  set.seed(5813)
  data <- make_enroll_data()
  already <- data$Raw_SUBJ$subjid[1:6]

  res <- subject_to_enrollment(4, data, previous_data = already)

  expect_disjoint(res$subjid, already)
})

test_that("Raw_ENROLL generates a complete dataset from scratch", {
  set.seed(5813)
  data <- make_enroll_data()

  res <- Raw_ENROLL(
    data,
    previous_data = list(),
    spec = make_enroll_spec(),
    startDate = as.Date("2012-01-01"),
    n_enroll = 5,
    split_vars = enroll_split
  )

  expect_s3_class(res, "data.frame")
  expect_equal(nrow(res), 5)
  expect_setequal(
    names(res),
    c("studyid", "invid", "country", "subjid", "subjectid", "enrollyn", "sfreas")
  )
  expect_true(all(res$studyid == "PROT-001"))
  expect_in(res$subjid, data$Raw_SUBJ$subjid)
})

test_that("Raw_ENROLL appends only the delta when previous data exists", {
  set.seed(5813)
  data <- make_enroll_data()
  spec <- make_enroll_spec()

  first <- Raw_ENROLL(
    data,
    list(),
    spec,
    startDate = as.Date("2012-01-01"),
    n_enroll = 4,
    split_vars = enroll_split
  )
  second <- Raw_ENROLL(
    data,
    previous_data = list(Raw_ENROLL = first),
    spec = spec,
    startDate = as.Date("2012-01-01"),
    n_enroll = 7,
    split_vars = enroll_split
  )

  expect_equal(nrow(second), 7)
  expect_equal(second[seq_len(nrow(first)), ], first)
})

test_that("Raw_ENROLL returns previous data unchanged when the target count is met", {
  set.seed(5813)
  data <- make_enroll_data()
  spec <- make_enroll_spec()

  first <- Raw_ENROLL(
    data,
    list(),
    spec,
    startDate = as.Date("2012-01-01"),
    n_enroll = 4,
    split_vars = enroll_split
  )
  again <- Raw_ENROLL(
    data,
    previous_data = list(Raw_ENROLL = first),
    spec = spec,
    startDate = as.Date("2012-01-01"),
    n_enroll = nrow(first),
    split_vars = enroll_split
  )

  expect_identical(again, first)
})

test_that("Raw_ENROLL renames columns per source_col in the spec", {
  set.seed(5813)
  spec <- make_enroll_spec()
  spec$Raw_ENROLL$studyid$source_col <- "STUDYID"

  res <- Raw_ENROLL(
    make_enroll_data(),
    previous_data = list(),
    spec = spec,
    startDate = as.Date("2012-01-01"),
    n_enroll = 4,
    split_vars = enroll_split
  )

  expect_contains(names(res), "STUDYID")
  expect_disjoint(names(res), "studyid")
})

sfreas_values <- c(
  "Inclusion/Exclusion criteria not met",
  "Withdrew consent",
  "Lost to follow-up",
  "Other"
)

test_that("apply_sfreas sets a reason only on screen failures (#215)", {
  enroll <- data.frame(
    subjid = sprintf("S%04d", 1:400),
    enrollyn = rep(c("Y", "N"), 200)
  )

  res <- apply_sfreas(enroll)

  expect_true(all(is.na(res$sfreas[res$enrollyn == "Y"])))
  sf <- res$sfreas[res$enrollyn == "N"]
  expect_in(stats::na.omit(sf), sfreas_values)
  expect_setequal(stats::na.omit(sf), sfreas_values)
  counts <- table(sf)
  expect_equal(names(which.max(counts)), sfreas_values[[1]])
  # A few screen failures stay blank so consumers exercise "Not recorded".
  expect_gt(sum(is.na(sf)), 0)
  expect_lt(sum(is.na(sf)), length(sf) / 10)
})

test_that("apply_sfreas is keyed on subjid and draws no random numbers (#215)", {
  enroll <- data.frame(subjid = c("S0001", "S0702", "S1403"), enrollyn = "N")

  set.seed(1)
  before <- .Random.seed
  res <- apply_sfreas(enroll)
  expect_identical(.Random.seed, before)

  rev <- apply_sfreas(enroll[3:1, ])
  expect_equal(rev$sfreas, rev(res$sfreas))
  expect_identical(apply_sfreas(res), res)
})

test_that("apply_sfreas follows a renamed enrollyn column and skips frames without one (#215)", {
  enroll <- data.frame(subjid = "S0001", ENROLLYN = "N")
  spec <- list(enrollyn = list(source_col = "ENROLLYN"))

  expect_false(is.na(apply_sfreas(enroll, spec)$sfreas))
  expect_identical(apply_sfreas(enroll), enroll)
  expect_null(apply_sfreas(NULL))
})

test_that("sfreas and sf_reason placeholders draw no random numbers (#215)", {
  set.seed(1)
  before <- .Random.seed
  expect_equal(sfreas(3), rep(NA_character_, 3))
  expect_equal(sf_reason(2), rep(NA_character_, 2))
  expect_identical(.Random.seed, before)
})

test_that("Raw_ENROLL adds sfreas to new and appended screen failures (#215)", {
  set.seed(5813)
  data <- make_enroll_data()
  data$Raw_SUBJ$enrollyn <- rep(c("Y", "N"), length.out = nrow(data$Raw_SUBJ))
  spec <- make_enroll_spec()

  first <- Raw_ENROLL(
    data,
    list(),
    spec,
    startDate = as.Date("2012-01-01"),
    n_enroll = 4,
    split_vars = enroll_split
  )
  second <- Raw_ENROLL(
    data,
    previous_data = list(Raw_ENROLL = first),
    spec = spec,
    startDate = as.Date("2012-01-01"),
    n_enroll = 8,
    split_vars = enroll_split
  )

  expect_contains(names(first), "sfreas")
  expect_identical(second[1:4, ], first)
  expect_true(all(is.na(second$sfreas[second$enrollyn == "Y"])))
  expect_in(stats::na.omit(second$sfreas), sfreas_values)
  expect_true(any(second$enrollyn == "N" & !is.na(second$sfreas)))
})

test_that("a multi-site study produces every sfreas value, mostly I/E failures, stable across snapshots (#215)", {
  test_at_log_threshold()
  skip_if_not_installed("gsm.mapping")
  snapshots <- core_shaped_run()

  final <- snapshots[[length(snapshots)]]$Raw_ENROLL
  expect_true(all(is.na(final$sfreas[final$enrollyn == "Y"])))
  sf <- final$sfreas[final$enrollyn == "N"]
  expect_setequal(stats::na.omit(sf), sfreas_values)
  expect_equal(names(which.max(table(sf))), sfreas_values[[1]])

  first <- snapshots[[1]]$Raw_ENROLL
  expect_equal(
    final$sfreas[match(first$subjid, final$subjid)],
    first$sfreas
  )
})
