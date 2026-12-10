---
name: add-dataset
description: Add a new dataset (object) to the gsm test data bundles, so gsm.core serves it alongside lSource and the analytics* and reporting* tables. Covers building it in gsm.datasim's build_testdata_bundle(), publishing it in a data-* release, serving and documenting it in gsm.core, and using it downstream. Use when asked to add, ship, or expose a new test data object, example dataset, or reporting table in gsm.datasim or gsm.core.
---

# Add a dataset to the test data bundles

The gsm packages share example data (`gsm.core::lSource`, `gsm.core::analytics*`, `gsm.core::reporting*`).
gsm.core does not store it.
gsm.datasim simulates a study, runs it through the gsm pipeline, and publishes the results as a *test data bundle* (a `data-<fp12>` GitHub release, where `<fp12>` is the first 12 characters of the data's fingerprint).
gsm.core downloads the bundle that matches the installed gsm package versions.

A new dataset is a new object in that bundle.
It needs work in gsm.datasim first, then gsm.core, in this order:

1. Build it in gsm.datasim.
2. Publish it (by merging the gsm.datasim change).
3. Serve and document it in gsm.core.
4. Use it downstream.

The steps use `reportingActionLog` (Gilead-Public/gsm.datasim#134, Gilead-Public/gsm.core#183) as the worked example.
Replace `reportingNEWOBJECT` with the new object's name.

This skill is only for new *objects*.
A new raw domain (a new `Raw_*` table in `lSource`) or a new KRI is a different change; see the "Changing the data" section of gsm.datasim's `vignettes/articles/testdata-bundles.Rmd`.

## Step 1: Build it in gsm.datasim

All of these are in `R/build_testdata_bundle.R` unless noted.

1. **Generate** the object inside `build_testdata_bundle()`, using only objects from the same build.
   For example, `.bundle_action_log()` builds `reportingActionLog` from that build's site-level `reportingResults`, `reportingMetrics` and `reportingGroups`, so the ActionLog always matches the reporting data it ships with.
2. **Pin randomness.** If the generator is random, pin the seed and RNG kinds, and restore the caller's RNG state.
   `.bundle_action_log()` wraps its simulation in:

   ```r
   withr::local_seed(
     134,
     .rng_kind = "Mersenne-Twister",
     .rng_normal_kind = "Inversion",
     .rng_sample_kind = "Rejection"
   )
   ```

   Otherwise the same package versions can produce different data, and publishing fails.
3. **Write it.** Add the object to the tables passed to `.write_csvs()`, sorted with `.sort_reporting()`.
   Give it its own sort keys in `.sort_reporting()`, as the ActionLog has, so rows come out in a meaningful and repeatable order.
   Tables without keys are sorted on every column.
4. **Register it.** Add its name to `.bundle_data_names`.
   The build then reads the CSV back, writes `<name>.rds`, and lists it in `snapshot.json` `objects` and the fingerprint.
5. **Set column types.** If it has columns that `read.csv()` would misread, such as dates, logicals, or character IDs that look like numbers, add their types to `.bundle_col_types`.
   Otherwise `.read_bundle_csv()` guesses them, and the RDS gets the wrong types (`RiskSignalID`, for example, would become an integer).
   `GroupID` (character) and `SnapshotDate` (Date) are already handled for every table.
   The ActionLog's types are `.action_log_types` in `R/action_log_simulation.R`.
6. **Document it.** Update:
   - the `Layout` section and pipeline steps in `build_testdata_bundle()`'s roxygen (then run `devtools::document()`);
   - the bundle layout and object table in the "What's in a bundle" section of `vignettes/articles/testdata-bundles.Rmd`;
   - `NEWS.md`.

### Test it

In `tests/testthat/test-build_testdata_bundle.R`:

- Add the object's `.csv` and `.rds` files to the expected file lists in "build_testdata_bundle() writes the expected CSV and RDS files", and bump the RDS and CSV counts (`expect_length(rds, ...)`, `expect_length(csv, ...)`) in "snapshot.json follows the refresh snapshot format".
- Add a test for the object.
  `build_fake_bundle()` (in `tests/testthat/helper-testdata_bundle.R`) builds a small bundle with the slow pipeline stages replaced by fakes.
  If the new object needs inputs the fakes don't have, extend the fakes in that helper.

  ```r
  test_that("build_testdata_bundle() builds reportingNEWOBJECT", {
    out <- build_fake_bundle()
    x <- read_testdata_object(out, "reportingNEWOBJECT")
    expect_gt(nrow(x), 0)
    # The RDS matches the CSV read back with the bundle's column types.
    expect_identical(read_testdata_object(out, "reportingNEWOBJECT.csv"), x)
  })
  ```

- Test the generator directly: that it ignores the caller's RNG state, and what it returns when its inputs are empty.
  The `reportingActionLog` tests in that file cover both; follow their shape.

Run `devtools::test(filter = "build_testdata_bundle")`, then `devtools::check()`.

## Step 2: Publish it

Merging the gsm.datasim change to `dev` runs the `testdata-build.yaml` workflow.
A new object changes the fingerprint, so this publishes a new `data-<fp12>` release and records it on the `data-index` branch.

After the merge, confirm:

- The release's `snapshot.json` lists the object under `objects`.
- The release has `snapshot.json`, one `.rds` per object, and `data-<fp12>.zip` (the whole bundle folder, CSVs included) with its `.sha256`.

Note the release tag for the gsm.core work; `reportingActionLog` was first published in `data-93c32c4a8ce3`, for example.

Published bundles never change, and the same package versions must always produce the same data.
If publishing fails because a rebuild produced different data, something in the new generator isn't deterministic (see Step 1, item 2).

## Step 3: Serve and document it in gsm.core

Gilead-Public/gsm.core#183 is the worked example.

1. **Serve it.** Add the name to `.testdata_objects` in `R/testdata.R`, then run `devtools::document()`.
   `@evalNamespace fresh_exports(...)` exports a `keep_fresh()` binding for it.
   gsm.core has no `data/`, `data-raw/` or `LazyData`; don't add them.
2. **Document it** in `R/data-specs.R`, following the other test data objects:
   - a lifecycle badge (`experimental` for a new object)
   - the standard "Downloaded on first use…" paragraph
   - `@format A data frame.`
   - `@section Columns:`, starting "Columns may vary between test data releases. Typical columns:"
   - `@inheritSection lSource Release selection`
   - ``@source `<name>.rds` from a `data-*` release of <https://github.com/Gilead-Public/gsm.datasim/releases>.``
   - `@name`, `@docType data`, `@usage` and `@keywords datasets`, followed by `NULL`

   Don't give row counts; they can change between releases.
3. **Add it to the site.** Add it to the datasets list in `_pkgdown.yml`.
4. **Test it.**
   - Wrap tests that read test data in `skip_if_no_testdata()` (`tests/testthat/helper-testdata.R`).
     It calls `testdata_is_available()` on every object, so once the new object is in `.testdata_objects`, all data tests skip when the selected release lacks it.
   - Add a test with a fake release that lacks the object: the other objects still load, and the new binding returns `NULL` with a `gsm_testdata_unavailable` warning.
     See "a release without reportingActionLog still serves other objects" in `tests/testthat/test-testdata.R`.
5. **Add a NEWS entry** for users.

## Step 4: Use it downstream

Other packages read the object as `gsm.core::<name>`.
For example, gsm.kri reads `gsm.core::reportingActionLog` (Gilead-Public/gsm.kri#281).
Don't hard-code row counts in tests, because they change between releases.

## Older bundles

Bundles published before the object was added don't have it.
If gsm.core selects one (for example, because the installed packages predate the object), the binding returns `NULL` with a warning.
A local build from `gsm.core::rebuild_local_testdata()` also lacks it if the installed gsm.datasim is older: update gsm.datasim and rerun `gsm.core::rebuild_local_testdata()`.
To test against a specific release, set `GSM_TESTDATA_TAG=data-<fp12>` or call `gsm.core::use_testdata_tag()`.

## Checklist

- [ ] gsm.datasim: generator in `build_testdata_bundle()`, built only from the same build's objects
- [ ] gsm.datasim: seed and RNG kinds pinned with `withr::local_seed()` (if random)
- [ ] gsm.datasim: passed to `.write_csvs()`, with sort keys in `.sort_reporting()`
- [ ] gsm.datasim: name in `.bundle_data_names`
- [ ] gsm.datasim: column types in `.bundle_col_types` (if needed)
- [ ] gsm.datasim: roxygen `Layout`, "What's in a bundle" article section, NEWS
- [ ] gsm.datasim: expected file lists and file counts, object test, and generator tests
- [ ] Merged to `dev`; the new `data-<fp12>` release lists the object in `snapshot.json`
- [ ] gsm.core: name in `.testdata_objects`; `devtools::document()` run
- [ ] gsm.core: documented in `R/data-specs.R`; listed in `_pkgdown.yml`
- [ ] gsm.core: `skip_if_no_testdata()` and missing-object test; NEWS
- [ ] Downstream: read as `gsm.core::<name>`, no hard-coded row counts
