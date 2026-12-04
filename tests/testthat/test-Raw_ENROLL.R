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
})

test_that("apply_sfreas leaves I/E failures blank, as raw+ does (#215)", {
  enroll <- data.frame(subjid = sprintf("S%04d", 1:400), enrollyn = "N")
  bucket <- screen_failure_reason(enroll$subjid)

  res <- apply_sfreas(enroll)

  expect_true(all(is.na(res$sfreas[bucket %in% "I/E"])))
  expect_false(anyNA(res$sfreas[bucket %in% sfreas_values]))
  expect_equal(res$sfreas[!is.na(bucket) & bucket != "I/E"], bucket[!is.na(bucket) & bucket != "I/E"])
  # I/E failures are the most common reason; a few others stay unrecorded.
  expect_equal(names(which.max(table(bucket))), "I/E")
  expect_gt(sum(is.na(bucket)), 0)
  expect_lt(sum(is.na(bucket)), length(bucket) / 10)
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
  enroll <- data.frame(subjid = "S0070", ENROLLYN = "N")
  spec <- list(enrollyn = list(source_col = "ENROLLYN"))

  expect_false(is.na(apply_sfreas(enroll, spec)$sfreas))
  expect_identical(apply_sfreas(enroll), enroll)
  expect_null(apply_sfreas(NULL))
})

test_that("apply_sfreas writes to the sfreas column named in the spec (#215)", {
  enroll <- data.frame(subjid = "S0070", enrollyn = "N", SFREAS = NA_character_)

  res <- apply_sfreas(enroll, list(sfreas = list(source_col = "SFREAS")))
  expect_named(res, c("subjid", "enrollyn", "SFREAS"))
  expect_false(is.na(res$SFREAS))

  # gsm.mapping declares the column as sf_reason with source_col sfreas.
  res <- apply_sfreas(enroll[1:2], list(sf_reason = list(source_col = "sfreas")))
  expect_named(res, c("subjid", "enrollyn", "sfreas"))
  expect_false(is.na(res$sfreas))
})

test_that("apply_ie_screen_failures gives each I/E screen failure a violated criterion (#215)", {
  enroll <- data.frame(
    studyid = "PROT-001",
    subjid = sprintf("S%04d", 1:200),
    enrollyn = rep(c("N", "Y"), 100)
  )
  ie_sf <- enroll$subjid[
    enroll$enrollyn == "N" & screen_failure_reason(enroll$subjid) %in% "I/E"
  ]
  # One I/E screen failure already has a violation; it gets no extra row.
  ie <- data.frame(
    studyid = "PROT-001",
    subjid = c(ie_sf[[1]], "S0002"),
    tiver = "A1",
    ietestcd = c("excl3", "incl1"),
    ietest = c("Exclusion 3", "Inclusion 1"),
    ieorres = c("Yes", "Yes"),
    iecat = c("Exclusion", "Inclusion")
  )

  set.seed(1)
  before <- .Random.seed
  res <- apply_ie_screen_failures(ie, enroll)
  expect_identical(.Random.seed, before)

  expect_identical(res[1:2, ], ie)
  added <- res[-(1:2), ]
  expect_setequal(added$subjid, ie_sf[-1])
  expect_named(res, names(ie))
  expect_true(all(added$studyid == "PROT-001"))
  violated <- (grepl("incl", added$ietestcd) & added$ieorres == "No") |
    (grepl("excl", added$ietestcd) & added$ieorres == "Yes")
  expect_true(all(violated))
  expect_identical(apply_ie_screen_failures(res, enroll), res)
})

test_that("apply_ie_screen_failures passes through unusable input (#215)", {
  enroll <- data.frame(subjid = "S0002", enrollyn = "N")
  ie <- data.frame(subjid = "S0001", ietestcd = "incl1", ieorres = "Yes")

  expect_null(apply_ie_screen_failures(NULL, enroll))
  expect_identical(apply_ie_screen_failures(ie, NULL), ie)
  expect_identical(apply_ie_screen_failures(ie[1:2], enroll), ie[1:2])

  res <- apply_ie_screen_failures(ie, enroll)
  expect_named(res, names(ie))
  expect_equal(res$subjid, c("S0001", "S0002"))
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
  sf <- second[second$enrollyn == "N", ]
  expected <- screen_failure_reason(sf$subjid)
  expected[expected %in% "I/E"] <- NA_character_
  expect_equal(sf$sfreas, expected)
})

test_that("a multi-site study produces every sfreas value, mostly blank I/E failures, stable across snapshots (#215)", {
  test_at_log_threshold()
  skip_if_not_installed("gsm.mapping")
  snapshots <- core_shaped_run()

  final <- snapshots[[length(snapshots)]]$Raw_ENROLL
  expect_true(all(is.na(final$sfreas[final$enrollyn == "Y"])))
  sf <- final$sfreas[final$enrollyn == "N"]
  expect_setequal(stats::na.omit(sf), sfreas_values)
  expect_gt(mean(is.na(sf)), 0.4)

  first <- snapshots[[1]]$Raw_ENROLL
  expect_equal(
    final$sfreas[match(first$subjid, final$subjid)],
    first$sfreas
  )
})
