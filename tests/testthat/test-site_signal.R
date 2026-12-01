# DEMO-ONLY site signal (demo/cod-e2e)

test_that("normalize_site_signal() handles NULL, TRUE and partial lists", {
  expect_null(normalize_site_signal(NULL))
  expect_null(normalize_site_signal(FALSE))
  expect_identical(normalize_site_signal(TRUE), default_site_signal())
  sig <- normalize_site_signal(list(ae = 4))
  expect_equal(sig$ae, 4)
  expect_equal(sig$pd, default_site_signal()$pd)
  expect_error(normalize_site_signal(list(dPctOutlier = 2)))
  expect_error(normalize_site_signal(list(unknown = 1)))
})

test_that("apply_sf_reason() fills screen failures only", {
  enroll <- data.frame(
    subjid = sprintf("S%05d", 1:40),
    enrollyn = rep(c("Y", "N"), 20),
    sf_reason = NA_character_
  )
  res <- apply_sf_reason(enroll)
  expect_true(all(is.na(res$sf_reason[res$enrollyn == "Y"])))
  expect_true(all(res$sf_reason[res$enrollyn == "N"] %in% .sf_reason_values))
  expect_identical(apply_sf_reason(enroll[, 1:2]), enroll[, 1:2])
})

test_that("site_signal simulates disposition, death windows and PD categories", {
  test_at_log_threshold()
  set.seed(1)
  study <- suppressWarnings(create_longitudinal_study(
    study_id = "SIGNAL", participants = 300, sites = 20, snapshots = 4,
    domains = c("AE", "PD", "STUDCOMP", "IE", "Death", "Randomization", "Consents"),
    site_signal = TRUE,
    study_attributes = list(phase = "P3")
  ))
  snap <- study$raw_data[[4]]

  expect_true(all(snap$Raw_STUDY$phase == "P3"))
  expect_true("Stratification error" %in% snap$Raw_PD$crocategory)
  expect_true(all(
    c("Withdrawal by Participant", "Lost to Follow-Up") %in%
      snap$Raw_SUBJ$drv_study_disposition
  ))
  dy <- as.numeric(
    snap$Raw_Death$death_dt -
      snap$Raw_Randomization$rgmn_dt[
        match(snap$Raw_Death$subjid, snap$Raw_Randomization$subjid)
      ]
  )
  expect_true(any(dy >= 1 & dy <= 30))
  expect_true(any(dy > 30 & dy <= 90))
  expect_false(any(snap$Raw_SUBJ$enrollyn %in% "N" &
    snap$Raw_SUBJ$subjid %in% snap$Raw_STUDCOMP$subjid[snap$Raw_STUDCOMP$compyn %in% "Y"]))
})
