test_that("constype and conscat return constant vectors of the requested length", {
  expect_equal(constype(4), rep("WITHDRAWAL OF CONSENT", 4))
  expect_equal(conscat(4), rep("MAIN STUDY CONSENT", 4))
  expect_length(constype(0), 0)
  expect_length(conscat(0), 0)
})

# cons_dt ignores n and recycles a single date, so the generated column is
# filled by data.frame recycling rather than by the generator itself.
test_that("cons_dt returns the start date itself rather than an n-length vector", {
  start <- as.Date("2020-06-15")

  d <- cons_dt(50, start)

  expect_s3_class(d, "Date")
  expect_equal(d, start)
})

test_that("Raw_Consents generates a complete dataset from scratch", {
  set.seed(6632)
  data <- make_consents_data()
  start_date <- as.Date("2012-01-01")

  res <- Raw_Consents(
    data,
    previous_data = list(),
    spec = make_consents_spec(),
    startDate = start_date,
    n = 5
  )

  expect_s3_class(res, "data.frame")
  expect_equal(nrow(res), 5)
  expect_named(res, c("subjid", "studyid", "cons_dt", "constype", "conscat"))
  expect_in(res$subjid, data$Raw_SUBJ$subjid)
  expect_equal(anyDuplicated(res$subjid), 0)
  expect_true(all(res$studyid == "PROT-001"))
  expect_true(all(res$cons_dt == start_date))
  expect_true(all(res$constype == "WITHDRAWAL OF CONSENT"))
  expect_true(all(res$conscat == "MAIN STUDY CONSENT"))
})

test_that("Raw_Consents appends only the delta rows to previous data", {
  set.seed(6632)
  data <- make_consents_data()
  spec <- make_consents_spec()
  start_date <- as.Date("2012-01-01")

  first <- Raw_Consents(data, list(), spec, start_date, n = 3)
  second <- Raw_Consents(
    data,
    previous_data = list(Raw_Consents = first),
    spec = spec,
    startDate = start_date,
    n = 7
  )

  expect_equal(nrow(second), 7)
  expect_equal(second[seq_len(3), ], first)
  expect_equal(anyDuplicated(second$subjid), 0)
})

test_that("Raw_Consents registry adapter does not reuse subjects across snapshots (#617)", {
  data <- make_consents_data()
  context <- list(
    data = data,
    previous_data = list(),
    combined_specs = make_consents_spec(),
    n = 1,
    start_date = as.Date("2012-01-01")
  )
  first <- generate_domain_from_registry("Raw_Consents", context)
  context$previous_data <- list(Raw_Consents = first)
  context$n <- 2
  second <- generate_domain_from_registry("Raw_Consents", context)

  expect_equal(nrow(second), 2)
  expect_equal(second$subjid[[1]], first$subjid[[1]])
  expect_equal(anyDuplicated(second$subjid), 0)
  expect_in(second$subjid, data$Raw_SUBJ$subjid)
})

test_that("Raw_Consents returns previous data unchanged when the target count is met", {
  set.seed(6632)
  data <- make_consents_data()
  spec <- make_consents_spec()
  start_date <- as.Date("2012-01-01")

  first <- Raw_Consents(data, list(), spec, start_date, n = 4)
  again <- Raw_Consents(
    data,
    previous_data = list(Raw_Consents = first),
    spec = spec,
    startDate = start_date,
    n = 4
  )

  expect_identical(again, first)
})

test_that("Raw_Consents returns previous data when it already exceeds the target count (#617)", {
  set.seed(6632)
  data <- make_consents_data()
  spec <- make_consents_spec()
  start_date <- as.Date("2012-01-01")

  first <- Raw_Consents(data, list(), spec, start_date, n = 4)
  again <- Raw_Consents(
    data,
    previous_data = list(Raw_Consents = first),
    spec = spec,
    startDate = start_date,
    n = 2
  )

  expect_identical(again, first)
})

test_that("Raw_Consents renames columns per source_col in the spec", {
  set.seed(6632)
  spec <- make_consents_spec()
  spec$Raw_Consents$constype$source_col <- "CONSTYPE"

  res <- Raw_Consents(
    make_consents_data(),
    previous_data = list(),
    spec = spec,
    startDate = as.Date("2012-01-01"),
    n = 5
  )

  expect_contains(names(res), "CONSTYPE")
  expect_disjoint(names(res), "constype")
})

make_withdrawal_data <- function() {
  subj <- data.frame(
    subjid = sprintf("S%03d", 1:8),
    enrollyn = c("Y", "Y", "Y", "Y", "Y", "N", "Y", "Y"),
    drv_enrollment_dt = as.Date("2012-01-01") + c(0, 5, 10, 15, 20, NA, 80, 200)
  )
  studcomp <- data.frame(
    subjid = c("S002", "S004", "S005"),
    compyn = c("N", "N", "N"),
    compreas = c("Lost to Follow-Up", "Withdrew Consent", "Physician Decision")
  )
  consents <- data.frame(
    studyid = "X",
    subjid = c("S006", "S001", "S002", "S003"),
    cons_dt = as.Date("2012-01-01"),
    constype = "WITHDRAWAL OF CONSENT",
    conscat = "MAIN STUDY CONSENT"
  )
  list(subj = subj, studcomp = studcomp, consents = consents)
}

test_that("apply_consent_withdrawals moves withdrawals onto enrolled subjects, Withdrew Consent first (#617)", {
  d <- make_withdrawal_data()
  end <- as.Date("2012-03-31")

  res <- apply_consent_withdrawals(d$consents, d$subj, d$studcomp, end)

  # Withdrew Consent subject first, then enrolled subjects without a
  # STUDCOMP record (highest id first); enrolled after endDate excluded.
  expect_equal(res$subjid, c("S004", "S007", "S003", "S001"))
  enrl <- d$subj$drv_enrollment_dt[match(res$subjid, d$subj$subjid)]
  expect_true(all(res$cons_dt >= enrl & res$cons_dt <= end))
  expect_equal(anyDuplicated(res$subjid), 0)
  expect_equal(res[, c("studyid", "constype", "conscat")], d$consents[, c("studyid", "constype", "conscat")])
})

test_that("apply_consent_withdrawals leaves carried-over rows and unmatched rows alone (#617)", {
  d <- make_withdrawal_data()
  end <- as.Date("2012-03-31")

  res <- apply_consent_withdrawals(d$consents, d$subj, d$studcomp, end, n_previous = 2)
  expect_equal(res[1:2, ], d$consents[1:2, ])
  # S001 already has a withdrawal, so it is not reused.
  expect_equal(res$subjid[3:4], c("S004", "S007"))

  # More rows than candidates: the extras keep their subject and date.
  many <- d$consents[rep(1:4, 2), ]
  many$subjid <- sprintf("S%03d", c(6, 6, 6, 6, 6, 6, 6, 6))
  res <- apply_consent_withdrawals(many, d$subj, d$studcomp, end)
  expect_equal(sum(res$subjid == "S006"), 4)
  expect_true(all(res$cons_dt[res$subjid == "S006"] == as.Date("2012-01-01")))
})

test_that("apply_consent_withdrawals adds a withdrawal for each uncovered Withdrew Consent subject (#617)", {
  d <- make_withdrawal_data()
  end <- as.Date("2012-03-31")
  d$studcomp$compreas[1] <- "Withdrew Consent"

  # One new row for two Withdrew Consent subjects: the second is appended.
  res <- apply_consent_withdrawals(d$consents[1:2, ], d$subj, d$studcomp, end, n_previous = 1)
  expect_equal(res$subjid, c("S006", "S002", "S004"))
  expect_equal(res[3, c("studyid", "constype", "conscat")], d$consents[2, c("studyid", "constype", "conscat")], ignore_attr = TRUE)
  expect_true(res$cons_dt[3] >= as.Date("2012-01-16") && res$cons_dt[3] <= end)

  # No new rows: uncovered subjects are still appended, carried-over ones kept.
  res <- apply_consent_withdrawals(d$consents[1:2, ], d$subj, d$studcomp, end, n_previous = 2)
  expect_equal(res$subjid, c("S006", "S001", "S002", "S004"))
  expect_equal(res[1:2, ], d$consents[1:2, ])
  # Already withdrawn subjects are not appended again.
  expect_identical(apply_consent_withdrawals(res, d$subj, d$studcomp, end, n_previous = 4), res)
})

test_that("apply_consent_withdrawals is RNG-free and passes through unusable input (#617)", {
  d <- make_withdrawal_data()
  end <- as.Date("2012-03-31")
  set.seed(9)
  before <- .Random.seed
  res <- apply_consent_withdrawals(d$consents, d$subj, d$studcomp, end)
  expect_identical(.Random.seed, before)
  expect_identical(apply_consent_withdrawals(res, d$subj, d$studcomp, end, n_previous = 4), res)

  expect_null(apply_consent_withdrawals(NULL, d$subj, d$studcomp, end))
  renamed <- d$consents
  names(renamed)[names(renamed) == "subjid"] <- "subject"
  expect_identical(apply_consent_withdrawals(renamed, d$subj, d$studcomp, end), renamed)
  expect_identical(apply_consent_withdrawals(d$consents, d$subj[, 1:2], d$studcomp, end), d$consents)
  # Without STUDCOMP every enrolled subject is a candidate.
  res <- apply_consent_withdrawals(d$consents, d$subj, NULL, end)
  expect_equal(res$subjid, c("S007", "S005", "S004", "S003"))
})

test_that("Consents generation does not shift other domains and yields consistent withdrawals (#617)", {
  test_at_log_threshold()
  skip_if_not_installed("gsm.mapping")
  base <- c("SUBJ", "ENROLL", "STUDY", "SITE", "STUDCOMP", "AE")

  set.seed(1234)
  without <- suppressWarnings(generate_study_snapshots(
    "TEST", 150, 10, 3, "1 month", base
  ))
  set.seed(1234)
  with <- suppressWarnings(generate_study_snapshots(
    "TEST", 150, 10, 3, "1 month", c(base, "Consents")
  ))

  last <- with[[3]]
  # Consent withdrawals feed disposition fields and their downstream denominators.
  drop <- c(
    "drv_withdrawn_dt",
    "drv_study_disposition",
    "drv_time_on_study",
    "drv_time_on_treatment",
    "drv_sae_exposure_period"
  )
  for (d in names(without[[3]])) {
    a <- last[[d]]
    b <- without[[3]][[d]]
    if (d == "Raw_SUBJ") {
      a <- a[setdiff(names(a), drop)]
      b <- b[setdiff(names(b), drop)]
    }
    expect_identical(a, b, info = d)
  }
  cons <- last$Raw_Consents
  expect_gte(nrow(cons), ceiling(150 / 75))
  subj <- last$Raw_SUBJ[match(cons$subjid, last$Raw_SUBJ$subjid), ]
  expect_true(all(subj$enrollyn == "Y"))
  enrl_col <- intersect(c("drv_enrollment_dt", "enrolldt"), names(subj))[1]
  expect_true(all(cons$cons_dt >= as.Date(subj[[enrl_col]])))
  wc <- last$Raw_STUDCOMP$subjid[last$Raw_STUDCOMP$compreas %in% "Withdrew Consent"]
  # Whether a seed draws an enrolled "Withdrew Consent" reason is chance (and
  # shifts with the mapping specs), so coverage of that rule is asserted
  # deterministically in the apply_consent_withdrawals() tests above.
  wc <- intersect(wc, last$Raw_SUBJ$subjid[last$Raw_SUBJ$enrollyn %in% "Y"])
  expect_in(wc, cons$subjid)

  # Every enrolled subject has an initial main-study consent, so SAE subjects
  # get an exposure period from it.
  initial <- cons[cons$constype %in% "CONSENT", ]
  enrolled <- last$Raw_SUBJ$subjid[last$Raw_SUBJ$enrollyn %in% "Y" &
    !is.na(last$Raw_SUBJ[[enrl_col]])]
  expect_setequal(initial$subjid, enrolled)
  sae <- intersect(enrolled, last$Raw_AE$subjid[last$Raw_AE$aeser %in% "Y"])
  expect_gt(length(sae), 0)
  exposure <- last$Raw_SUBJ$drv_sae_exposure_period[match(sae, last$Raw_SUBJ$subjid)]
  expect_false(anyNA(exposure))
  # Later snapshots still add withdrawals beyond the carried-over initial consents.
  withdrawals <- function(s) sum(s$Raw_Consents$constype %in% "WITHDRAWAL OF CONSENT")
  expect_gt(withdrawals(with[[3]]), withdrawals(with[[1]]))
})

test_that("apply_main_study_consents adds one enrollment-dated consent per enrolled subject (#617)", {
  d <- make_withdrawal_data()
  end <- as.Date("2012-03-31")
  set.seed(1)
  before <- .Random.seed

  res <- apply_main_study_consents(d$consents, d$subj, end)

  expect_identical(.Random.seed, before)
  expect_equal(res[seq_len(nrow(d$consents)), ], d$consents)
  added <- res[-seq_len(nrow(d$consents)), ]
  enrolled <- d$subj$subjid[d$subj$enrollyn %in% "Y" & d$subj$drv_enrollment_dt <= end]
  expect_setequal(added$subjid, enrolled)
  expect_true(all(added$constype == "CONSENT"))
  expect_true(all(added$conscat == "MAIN STUDY CONSENT"))
  expect_true(all(added$studyid == "X"))
  expect_equal(added$cons_dt, d$subj$drv_enrollment_dt[match(added$subjid, d$subj$subjid)])
  expect_identical(apply_main_study_consents(res, d$subj, end), res)
  expect_null(apply_main_study_consents(NULL, d$subj, end))
})
