slf_subj <- function() {
  # Site keys come from the last digit of invid: 0 on time, 6 recovering,
  # 8 repeat.
  data.frame(
    subjid = c("S1001", "S1002", "S1003", "S1004"),
    invid = c("0X1000", "0X1006", "0X1008", "0X1008"),
    stringsAsFactors = FALSE
  )
}

slf_ae <- function() {
  # Five SAEs a week apart per site (the repeat site's are split across two
  # participants), then two non-serious AEs.
  weeks <- as.Date("2025-01-01") + 7 * c(0:4, 0:4, 0:4, 2, 3)
  data.frame(
    row = 1:17,
    studyid = "X",
    subjid = c(
      rep("S1001", 5),
      rep("S1002", 5),
      "S1003", "S1004", "S1003", "S1004", "S1003",
      "S1001", "S1003"
    ),
    aeser = c(rep("Y", 15), "N", "N"),
    aest_dt = weeks,
    mincreated_dts = as.POSIXct("2025-01-01", tz = "UTC"),
    stringsAsFactors = FALSE
  )
}

slf_end <- as.Date("2025-03-01")

slf_entry_lag <- function(res) {
  as.integer(as.Date(format(res$mincreated_dts, "%Y-%m-%d")) - res$aest_dt)
}

test_that("non-serious AEs get NA and SAEs get Y or N (#228)", {
  res <- apply_sae_late_flags(slf_ae(), slf_subj(), endDate = slf_end)

  expect_type(res$drv_sae_late_flag, "character")
  expect_true(all(is.na(res$drv_sae_late_flag[res$aeser != "Y"])))
  expect_in(res$drv_sae_late_flag[res$aeser == "Y"], c("Y", "N"))
  expect_false(anyNA(res$drv_sae_late_flag[res$aeser == "Y"]))
})

test_that("each site follows its site-keyed late pattern in SAE date order (#228)", {
  res <- apply_sae_late_flags(slf_ae(), slf_subj(), endDate = slf_end)
  flags <- split(res$drv_sae_late_flag[1:15], rep(1:3, each = 5))

  expect_identical(flags[["1"]], rep("N", 5)) # on time
  expect_identical(flags[["2"]], c("Y", "N", "N", "N", "N")) # recovering
  expect_identical(flags[["3"]], c("Y", "Y", "N", "Y", "Y")) # repeat: L, L, O
})

test_that("the site patterns reach Red, Yellow and recovered Green (#228)", {
  res <- apply_sae_late_flags(slf_ae(), slf_subj(), endDate = slf_end)
  res$invid <- slf_subj()$invid[match(res$subjid, slf_subj()$subjid)]
  sae <- res[res$aeser == "Y", ]
  sae <- sae[order(sae$aest_dt), ]
  status <- function(rows) {
    vapply(
      split(sae$drv_sae_late_flag[rows], sae$invid[rows]),
      sae_timeliness_status_naive,
      integer(1)
    )
  }

  # Early on, both late-reporting sites are Yellow.
  early <- status(sae$aest_dt < as.Date("2025-01-15"))
  expect_identical(early, c("0X1000" = 0L, "0X1006" = 1L, "0X1008" = 1L))
  # Later the recovering site is Green again and the repeat site is Red.
  expect_identical(
    status(seq_len(nrow(sae))),
    c("0X1000" = 0L, "0X1006" = 0L, "0X1008" = 2L)
  )
})

test_that("SAE entry dates agree with the flag; other AEs keep theirs (#228)", {
  ae <- slf_ae()
  res <- apply_sae_late_flags(ae, slf_subj(), endDate = slf_end)
  lag <- slf_entry_lag(res)
  sae <- res$aeser == "Y"

  expect_s3_class(res$mincreated_dts, "POSIXct")
  expect_identical(res$drv_sae_late_flag[sae] == "Y", lag[sae] > 1)
  expect_true(all(lag[sae] >= 0 & lag[sae] <= 5))
  expect_identical(res$mincreated_dts[!sae], ae$mincreated_dts[!sae])
})

test_that("advancing snapshot cutoffs preserves existing SAE flags and entry dates (#228)", {
  ae <- data.frame(
    subjid = "S1003",
    aeser = "Y",
    aest_dt = as.Date("2025-01-31"),
    mincreated_dts = as.POSIXct("2025-01-01", tz = "UTC"),
    stringsAsFactors = FALSE
  )

  first <- apply_sae_late_flags(
    ae,
    slf_subj(),
    endDate = as.Date("2025-01-31")
  )
  later <- apply_sae_late_flags(
    first,
    slf_subj(),
    endDate = as.Date("2025-02-28")
  )

  expect_identical(first$drv_sae_late_flag, "N")
  expect_identical(as.Date(first$mincreated_dts), as.Date("2025-01-31"))
  expect_identical(later$drv_sae_late_flag, first$drv_sae_late_flag)
  expect_identical(later$mincreated_dts, first$mincreated_dts)
})

test_that("no SAE is entered after the snapshot date (#228)", {
  # Positions 1 and 2 of a repeat site are both late in the pattern, but the
  # second is too close to the cut to be entered late.
  ae <- data.frame(
    subjid = "S1003",
    aeser = "Y",
    aest_dt = as.Date(c("2025-01-29", "2025-01-31")),
    mincreated_dts = as.POSIXct("2025-01-01", tz = "UTC"),
    stringsAsFactors = FALSE
  )
  end <- as.Date("2025-01-31")
  res <- apply_sae_late_flags(ae, slf_subj(), endDate = end)

  expect_identical(res$drv_sae_late_flag, c("Y", "N"))
  expect_true(all(res$aest_dt + slf_entry_lag(res) <= end))
  expect_identical(res$drv_sae_late_flag == "Y", slf_entry_lag(res) > 1)
})

test_that("flags follow SAE dates, not row order, and earlier SAEs keep them (#228)", {
  ae <- slf_ae()
  res <- apply_sae_late_flags(ae, slf_subj(), endDate = slf_end)

  shuffled <- apply_sae_late_flags(ae[c(17:1), ], slf_subj(), endDate = slf_end)
  shuffled <- shuffled[order(shuffled$row), ]
  rownames(shuffled) <- NULL
  expect_identical(shuffled, res)

  # SAEs tied on site, date and participant keep their flags when reversed.
  tied <- data.frame(
    subjid = "S1002",
    aeser = "Y",
    aest_dt = as.Date("2025-01-01"),
    mdrpt_nsv = c("term1", "term2"),
    mincreated_dts = as.POSIXct("2025-01-01", tz = "UTC"),
    stringsAsFactors = FALSE
  )
  tied_res <- apply_sae_late_flags(tied, slf_subj(), endDate = slf_end)
  tied_rev <- apply_sae_late_flags(tied[2:1, ], slf_subj(), endDate = slf_end)
  tied_rev <- tied_rev[2:1, ]
  rownames(tied_rev) <- NULL
  expect_identical(tied_res$drv_sae_late_flag, c("Y", "N"))
  expect_identical(tied_rev, tied_res)

  early <- ae$aest_dt < as.Date("2025-01-20")
  res_early <- apply_sae_late_flags(ae[early, ], slf_subj(), endDate = slf_end)
  expect_identical(
    res_early$drv_sae_late_flag,
    res$drv_sae_late_flag[early]
  )
  expect_identical(res_early$mincreated_dts, res$mincreated_dts[early])
})

test_that("SAEs without a site or an AE start date are handled (#228)", {
  ae <- slf_ae()[c(11, 12, 16), ]
  ae$subjid[1] <- "S9999"
  ae$aest_dt[2] <- NA

  res <- apply_sae_late_flags(ae, slf_subj(), endDate = slf_end)
  # Unknown sites report on time; a missing date can't be assessed.
  expect_identical(res$drv_sae_late_flag, c("N", NA, NA))
  expect_identical(res$mincreated_dts[2], ae$mincreated_dts[2])

  no_subj <- apply_sae_late_flags(slf_ae(), NULL, endDate = slf_end)
  expect_identical(
    unique(no_subj$drv_sae_late_flag[no_subj$aeser == "Y"]),
    "N"
  )
})

test_that("frames without rows or entry dates still carry the flag (#228)", {
  expect_null(apply_sae_late_flags(NULL, slf_subj(), endDate = slf_end))

  empty <- apply_sae_late_flags(slf_ae()[0, ], slf_subj(), endDate = slf_end)
  expect_identical(nrow(empty), 0L)
  expect_type(empty$drv_sae_late_flag, "character")

  ae <- slf_ae()
  ae$mincreated_dts <- NULL
  res <- apply_sae_late_flags(ae, slf_subj(), endDate = slf_end)
  expect_false("mincreated_dts" %in% names(res))
  expect_identical(
    res$drv_sae_late_flag[1:15],
    apply_sae_late_flags(slf_ae(), slf_subj(), slf_end)$drv_sae_late_flag[1:15]
  )
})

test_that("the derivation and placeholder draw no random numbers (#228)", {
  set.seed(1)
  before <- .Random.seed
  apply_sae_late_flags(slf_ae(), slf_subj(), endDate = slf_end)
  expect_identical(drv_sae_late_flag(3), rep(NA_character_, 3))

  expect_identical(.Random.seed, before)
})

test_that("sae_timeliness_status_naive() matches the specification's worked examples (#228)", {
  examples <- list(
    list(c("N", "N", "N"), 0L),
    list(c("N", "Y"), 1L),
    list(c("Y", "N"), 1L),
    list(c("Y", "N", "N"), 0L),
    list(c("Y", "Y", "Y", "N"), 2L),
    list(c("Y", "Y", "Y", "N", "N"), 0L),
    list(character(0), 0L)
  )
  for (ex in examples) {
    expect_identical(sae_timeliness_status_naive(ex[[1]]), ex[[2]])
  }
})
