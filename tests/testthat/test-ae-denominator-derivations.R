aed_subj <- function() {
  data.frame(
    studyid = "X",
    subjid = paste0("S", c(1000, 1001, 1002, 1003, 1004, 1005, 1006, 1007, 1008)),
    enrollyn = c(rep("Y", 8), "N"),
    drv_enrollment_dt = as.Date(c(rep("2025-01-01", 8), NA)),
    drv_ip_first_dose_dt = as.Date(c(rep("2025-01-11", 7), NA, NA)),
    drv_drg_completion = c("", "Y", "Y", "", "", "N", "Y", "", ""),
    drv_treatment_discontinuation_dt = as.Date(c(
      NA, "2025-02-10", "2025-05-10", NA, NA, "2025-03-01", NA, NA, NA
    )),
    drv_study_disposition = c(
      "Ongoing", "Ongoing", "Ongoing", "Withdrawal by Participant", "Death",
      "Ongoing", "Study Completion", "Ongoing", "Screen Failure"
    ),
    drv_last_contact_dt = as.Date(c(
      "2025-05-20", "2025-05-20", "2025-05-20", "2025-04-20", "2025-04-30",
      "2025-05-20", "2025-03-31", "2025-05-20", NA
    )),
    drv_withdrawn_dt = as.Date(c(NA, NA, NA, "2025-04-01", NA, NA, NA, NA, NA)),
    drv_death_dt = as.Date(c(NA, NA, NA, NA, "2025-03-15", NA, NA, NA, NA)),
    drv_ae_death_dt = as.Date(NA),
    stringsAsFactors = FALSE
  )
}

aed_snapshot <- as.Date("2025-05-31")

test_that("Time on Study runs from enrollment to the snapshot while Ongoing, else to the Study Disposition Date (#212)", {
  res <- apply_ae_denominator_derivations(aed_subj(), aed_snapshot)

  expect_type(res$drv_time_on_study, "integer")
  # 2025-01-01..2025-05-31 is 151 days; withdrawal 2025-04-01 is day 91;
  # death 2025-03-15 is day 74; completion last contact 2025-03-31 is day 90.
  expect_identical(
    res$drv_time_on_study,
    c(151L, 151L, 151L, 91L, 74L, 151L, 90L, 151L, NA)
  )
})

test_that("Time on Treatment follows each treatment-status branch (#212)", {
  res <- apply_ae_denominator_derivations(aed_subj(), aed_snapshot)

  expect_type(res$drv_time_on_treatment, "integer")
  expect_identical(
    res$drv_time_on_treatment,
    c(
      141L, # ongoing: 2025-01-11..snapshot
      61L, # completed, window complete: IP end 02-10 + 30 = 03-12
      141L, # completed, still in window: 05-10 + 30 is after the snapshot
      81L, # withdrawal: earliest of last contact and withdrawal, 04-01
      64L, # death: 03-15, window not applied
      80L, # dated discontinuation (AE-Q5 provisional): 03-01 + 30 = 03-31
      57L, # completed without a date: IP end 01-11 + 26 (1006 %% 28) = 02-06, + 30, before the 03-31 completion
      NA, # never dosed (AE-Q6)
      NA # not enrolled
    )
  )
})

test_that("the safety follow-up window is a parameter and 0 ends at the IP end date (#212)", {
  res <- apply_ae_denominator_derivations(
    aed_subj(), aed_snapshot, nSafetyWindowDays = 0
  )

  expect_identical(res$drv_time_on_treatment[c(2, 3, 6)], c(31L, 120L, 50L))
})

test_that("SAE Exposure Period runs from consent, before enrollment, to the same end as Time on Study (#212)", {
  res <- apply_ae_denominator_derivations(aed_subj(), aed_snapshot)
  consent_offset <- c(1000, 1001, 1002, 1003, 1004, 1005, 1006, 1007) %% 29

  expect_type(res$drv_sae_exposure_period, "integer")
  expect_identical(
    res$drv_sae_exposure_period,
    c(res$drv_time_on_study[1:8] + as.integer(consent_offset), NA)
  )
  expect_true(all(res$drv_sae_exposure_period >= res$drv_time_on_study, na.rm = TRUE))
})

test_that("no denominator counts days after the snapshot date (#212)", {
  subj <- aed_subj()
  res <- apply_ae_denominator_derivations(subj, aed_snapshot)
  max_days <- as.integer(aed_snapshot - subj$drv_enrollment_dt) + 1L

  expect_true(all(res$drv_time_on_study <= max_days, na.rm = TRUE))
  expect_true(all(
    res$drv_time_on_treatment <=
      as.integer(aed_snapshot - subj$drv_ip_first_dose_dt) + 1L,
    na.rm = TRUE
  ))
})

test_that("an end date before the start date still counts the first day (#212)", {
  subj <- aed_subj()[4, ]
  subj$drv_withdrawn_dt <- as.Date("2024-12-01")
  res <- apply_ae_denominator_derivations(subj, aed_snapshot)

  expect_identical(res$drv_time_on_study, 1L)
  expect_identical(res$drv_time_on_treatment, 1L)
})

test_that("missing drv_ inputs fall back to the raw dates and treat everyone as Ongoing (#212)", {
  subj <- data.frame(
    subjid = c("S0001", "S0002"),
    enrollyn = c("Y", "Y"),
    enrolldt = as.Date(c("2025-05-01", "2025-05-01")),
    firstdosedate = as.Date(c("2025-05-11", NA)),
    stringsAsFactors = FALSE
  )
  res <- apply_ae_denominator_derivations(subj, aed_snapshot)

  expect_identical(res$drv_time_on_study, c(31L, 31L))
  expect_identical(res$drv_time_on_treatment, c(21L, NA))
})

test_that("frames without subjects are returned unchanged (#212)", {
  expect_null(apply_ae_denominator_derivations(NULL, aed_snapshot))
  empty <- aed_subj()[0, ]
  expect_identical(apply_ae_denominator_derivations(empty, aed_snapshot), empty)
})

test_that("the derivation and placeholders draw no random numbers (#212)", {
  set.seed(1)
  before <- .Random.seed
  apply_ae_denominator_derivations(aed_subj(), aed_snapshot)
  expect_identical(drv_time_on_study(3), rep(NA_integer_, 3))
  expect_identical(drv_time_on_treatment(3), rep(NA_integer_, 3))
  expect_identical(drv_sae_exposure_period(3), rep(NA_integer_, 3))

  expect_identical(.Random.seed, before)
})

test_that("a core-shaped run carries the denominators on every snapshot with both window branches (#212)", {
  test_at_log_threshold()
  skip_if_not_installed("gsm.mapping")
  snaps <- core_shaped_run()

  for (date in names(snaps)) {
    subj <- snaps[[date]]$Raw_SUBJ
    enr <- subj[subj$enrollyn %in% "Y", ]
    expect_equal(subj, apply_ae_denominator_derivations(subj, as.Date(date)))
    expect_true(all(is.na(subj$drv_time_on_study[!subj$enrollyn %in% "Y"])))
    expect_false(anyNA(enr$drv_time_on_study))
    expect_false(anyNA(enr$drv_sae_exposure_period))
    expect_identical(
      is.na(enr$drv_time_on_treatment),
      !enr$drv_ip_dosed %in% "Y"
    )
    expect_true(all(
      enr$drv_time_on_study <= as.integer(as.Date(date) - enr$drv_enrollment_dt) + 1L
    ))
  }

  subj <- snaps[[3]]$Raw_SUBJ
  d <- subj[subj$drv_ip_dosed %in% "Y", ]
  on_treatment_to_snapshot <- d$drv_time_on_treatment ==
    as.integer(as.Date(names(snaps)[3]) - d$drv_ip_first_dose_dt) + 1L
  completed <- d$drv_drg_completion %in% "Y"
  expect_true(any(completed & on_treatment_to_snapshot))
  expect_true(any(completed & !on_treatment_to_snapshot))
  expect_true(any(!completed & on_treatment_to_snapshot))
})
