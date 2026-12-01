pd_subj <- function() {
  data.frame(
    studyid = "X",
    subjid = paste0("S", 1:7),
    enrollyn = c(rep("Y", 6), "N"),
    drv_enrollment_dt = as.Date(c(rep("2025-01-01", 6), NA)),
    stringsAsFactors = FALSE
  )
}

pd_death <- function() {
  data.frame(
    subjid = c("S1", "S2", "S3", "S7"),
    death_dt = as.Date(c("2025-01-10", "2025-03-01", "2025-05-01", "2025-01-05")),
    stringsAsFactors = FALSE
  )
}

pd_ae <- function() {
  data.frame(
    subjid = c("S1", "S1", "S1", "S1", "S2", "S3", "S4"),
    aereldrv = c("Yes", "Yes", "Yes", "No", "No", "Yes", "Yes"),
    aetoxgr = c(5L, 3L, 2L, 5L, 5L, 3L, 5L),
    aesdth = c("No", "No", "Yes", "Yes", "Yes", "No", "Yes"),
    aeout = c(NA, "Fatal", NA, "Fatal", "Fatal", "Recovered/Resolved", "Fatal"),
    mdrpt_nsv = c(
      "Cardiac arrest", "Sepsis", "Cardiac arrest", "Pneumonia",
      "Sepsis", "Nausea", "Respiratory failure"
    ),
    stringsAsFactors = FALSE
  )
}

test_that("days from enrollment to death count inclusively and only for enrolled subjects with a death (#213)", {
  res <- apply_premature_death_derivations(
    pd_subj(), pd_death(), endDate = as.Date("2025-06-01")
  )

  expect_type(res$drv_days_lapsed_enrl_death, "integer")
  expect_identical(
    res$drv_days_lapsed_enrl_death,
    c(10L, 60L, 121L, NA, NA, NA, NA)
  )
})

test_that("death and alive statuses follow the spec precedence (#213)", {
  res <- apply_premature_death_derivations(
    pd_subj(), pd_death(), endDate = as.Date("2025-06-01")
  )

  expect_identical(
    res$drv_premature_death_status,
    c(
      "Premature Death (1-30 days)",
      "Premature Death (31-90 days)",
      "Alive at 90 Days",
      "Alive at 90 Days",
      "Alive at 90 Days",
      "Alive at 90 Days",
      NA
    )
  )
})

test_that("within 90 days a living subject is Ongoing unless compyn is Y or N (#213)", {
  studcomp <- data.frame(
    subjid = c("S4", "S5", "S6", "S3"),
    compyn = c(NA, "Y", "N", ""),
    stringsAsFactors = FALSE
  )
  res <- apply_premature_death_derivations(
    pd_subj(), Raw_STUDCOMP = studcomp, endDate = as.Date("2025-02-15")
  )

  expect_identical(
    res$drv_premature_death_status,
    c(
      "Ongoing",
      "Ongoing",
      "Ongoing",
      "Ongoing",
      "Non-Death Study Completion <= 90 Days",
      "Non-Death Study Completion <= 90 Days",
      NA
    )
  )
})

test_that("only related fatal AEs of subjects who died set the treatment-related flag and terms (#213)", {
  res <- apply_premature_death_derivations(
    pd_subj(), pd_death(), pd_ae(), endDate = as.Date("2025-06-01")
  )

  expect_identical(
    res$drv_treatment_related_death,
    c("Y", NA, NA, NA, NA, NA, NA)
  )
  expect_identical(
    res$drv_ae_medra_coded_terms,
    c("Cardiac arrest, Sepsis", NA, NA, NA, NA, NA, NA)
  )
})

test_that("missing source domains leave the AE fields NA and still classify (#213)", {
  res <- apply_premature_death_derivations(
    pd_subj(), endDate = as.Date("2025-06-01")
  )

  expect_true(all(is.na(res$drv_days_lapsed_enrl_death)))
  expect_true(all(is.na(res$drv_treatment_related_death)))
  expect_true(all(is.na(res$drv_ae_medra_coded_terms)))
  expect_identical(
    res$drv_premature_death_status,
    c(rep("Alive at 90 Days", 6), NA)
  )
})

test_that("the derivation and placeholders draw no random numbers (#213)", {
  set.seed(1)
  before <- .Random.seed
  apply_premature_death_derivations(
    pd_subj(), pd_death(), pd_ae(), endDate = as.Date("2025-06-01")
  )
  drv_days_lapsed_enrl_death(3)
  drv_premature_death_status(3)
  drv_treatment_related_death(3)
  drv_ae_medra_coded_terms(3)

  expect_identical(.Random.seed, before)
})
