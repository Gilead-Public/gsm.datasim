---
name: add-dataset
description: Add data to the gsm test data bundles that gsm.core serves (lSource, analytics*, reporting*). Covers three changes. A new raw domain (a Raw_* table in lSource) needs a gsm.mapping workflow, then a gsm.datasim generator, domain registry entry and bundle config entry. A new KRI or QTL metric needs only a gsm.kri or gsm.qtl workflow, which the next bundle runs. A new dataset (object) is built in gsm.datasim's build_testdata_bundle(), published in a data-* release, then served and documented in gsm.core. Use when asked to add or change a raw domain, add a KRI, metric or QTL to the test data, or add, ship, or expose a new test data object, example dataset, or reporting table in gsm.datasim, gsm.mapping, gsm.kri, gsm.qtl or gsm.core.
---

# Add data to the test data bundles

The gsm packages share example data (`gsm.core::lSource`, `gsm.core::analytics*`, `gsm.core::reporting*`).
gsm.core does not store it.
gsm.datasim simulates a study, runs it through the gsm pipeline, and publishes the results as a *test data bundle* (a `data-<fp12>` GitHub release, where `<fp12>` is the first 12 characters of the data's fingerprint).
gsm.core downloads the bundle that matches the installed gsm package versions.

Merging to `dev` or `main` in any gsm package that feeds the data builds a new bundle, and publishes it if the data is new.
A pull request gets its own bundle, built from its branch, which its tests use.
Published bundles never change, and the same package versions must always produce the same data; if a rebuild produces different data, publishing fails.

## Pick the change

| To add | Change | Section |
|---|---|---|
| A raw domain: a `Raw_<DOMAIN>` table in `lSource`, mapped to `Mapped_<DOMAIN>` | gsm.mapping, then gsm.datasim | [Add a raw domain](#add-a-raw-domain) |
| A KRI or QTL: new results in the `reporting*` tables | gsm.kri or gsm.qtl only (add a domain first if it needs new mapped data) | [Add a KRI](#add-a-kri) |
| A dataset: a new object alongside `lSource` and the `analytics*` and `reporting*` tables | gsm.datasim, then gsm.core | [Add a dataset](#add-a-dataset) |

To change an existing domain, such as adding a mapped column, see [Change an existing domain](#change-an-existing-domain).

## Add a raw domain

A new raw domain needs work in gsm.mapping and gsm.datasim, in this order.
`Raw_BURDEN` (Gilead-Public/gsm.datasim#203) is the worked example.
Replace `<DOMAIN>` with the domain's name, and use the same name for the gsm.mapping workflow, the generator (`Raw_<DOMAIN>()`) and the bundle config.

### Step 1: Map it in gsm.mapping

Add `inst/workflow/1_mappings/<DOMAIN>.yaml` to gsm.mapping.
gsm.datasim reads the mapping workflows from the installed gsm.mapping, so merge this change, or install it locally, before the gsm.datasim steps.

Pick the name with care: mapping workflows are matched by substring, so a new name must not contain an existing one.
A mapping called `SITEBURDEN` would be run wherever `SITE` is asked for.

### Step 2: Simulate it in gsm.datasim

1. **Write the generator**, `Raw_<DOMAIN>()`, in `R/Raw_<DOMAIN>.R`, following `R/Raw_BURDEN.R`.
   If it draws random numbers, restore the caller's `.Random.seed` on exit, as `Raw_BURDEN()` does.
   Otherwise adding the domain changes the data of every domain simulated after it.
2. **Register it** in `get_domain_registry()` in `R/domain_registry.R`, with `dataset`, `required_inputs`, `count_fn` and `generate_fn`.
   The domain registry vignette (`vignettes/domain-registry.Rmd`) explains each field.
3. **Set its prerequisites.**
   Registry domains wait for `Raw_SITE` and `Raw_SUBJ` by default.
   If the new domain needs different upstream domains, add it to `.registry_prerequisites_met()` in `R/generate_data_from_workflows.R`.
   `Raw_BURDEN` is site-level, so it waits only for `Raw_SITE`.
4. **Test the generator** in `tests/testthat/test-Raw_<DOMAIN>.R`, including that it leaves the caller's RNG state unchanged.
   `tests/testthat/test-Raw_BURDEN.R` is an example.

### Step 3: Add it to the bundle config

Add the domain to `inst/testdata/bundle-config.yaml`, in the list that fits:

| Field | Use for |
|---|---|
| `domains` | Raw domains that are simulated and mapped. Each name is also the gsm.mapping workflow that maps it. Most new domains go here. |
| `extra_mappings` | gsm.mapping workflows with no raw domain of their own, such as `IPNS`, which is built from other mapped data. |
| `raw_domains` | Raw domains that are simulated (so `lSource` carries them) but not mapped, such as `Consents`, whose mapping needs gsm.endpoints (Gilead-BioStats/gsm.roadmap#617). |

Check the edit with `read_testdata_config()`.
It reports the same errors `build_testdata_bundle()` would, without the wait.

If the bundle starts to depend on a package it didn't use before, add that package to `.bundle_packages` in `R/build_testdata_bundle.R`.
Only packages on that list trigger bundle builds when they change, and gsm.core uses only those packages to pick a bundle.

### Step 4: Test it in the bundle

In `tests/testthat/test-build_testdata_bundle.R`, add a test that `lSource` has the columns and cases the domain's metrics need.
It simulates a small study for real and swaps in fakes for the slow pipeline stages (the helpers are in `tests/testthat/helper-testdata_bundle.R`).
"the bundle's lSource$Raw_AE carries death-linked fatal AEs" is an existing example.

```r
test_that("the bundle's lSource has Raw_NEWDOMAIN", {
  skip_if_not_installed("withr")
  skip_if_no_bundle_pipeline()
  local_mocked_bindings(
    .bundle_workflows = function(config) list(),
    .run_bundle_pipeline = fake_pipeline
  )
  local_fake_package_versions()
  out <- withr::local_tempdir()
  build_testdata_bundle(out, small_bundle_config())

  lSource <- read_testdata_object(out, "lSource")
  expect_in(c("subjid", "newcol"), names(lSource$Raw_NEWDOMAIN))
})
```

Add a `NEWS.md` entry, then run `devtools::test()` and `devtools::check()`.

### Step 5: Publish it

Merging the gsm.datasim change to `dev` publishes a new bundle.
`gsm.core::lSource` then includes `Raw_<DOMAIN>` for anyone whose installed packages match that build.
gsm.core needs no change.
Bundles published earlier don't have the domain, so `gsm.core::lSource$Raw_<DOMAIN>` is `NULL` with older packages.

### Change an existing domain

Changing an existing domain, such as adding a mapped column, usually only needs a change to its gsm.mapping workflow.
If the new column comes from a raw column the simulation doesn't produce yet, also add that column to the `Raw_<DOMAIN>()` generator in gsm.datasim, and test it as in Step 4.

## Add a KRI

A new KRI needs no change to gsm.datasim.

1. **Add its workflow** to `inst/workflow/2_metrics` in gsm.kri.
   The bundle runs every gsm.kri metric, including inactive ones, so the example reports show them all.
   Active gsm.qtl metrics, from gsm.qtl's `inst/workflow/2_metrics`, are picked up the same way.
2. **Add its data first**, if it needs mapped data that doesn't exist yet: see [Add a raw domain](#add-a-raw-domain).
3. **Merge it.**
   The pull request's bundle, and the bundle published after the merge, run the metric.
   Its results appear in the `reporting*` tables: site-level metrics in `reportingResults`, `reportingBounds` and `reportingMetrics`, country (`cou*`) metrics in the `*_country` tables, and QTLs (`qtl*`) in the `*_study` tables.

Check the bundle build's log for the metric:

- Metrics that need a non-mapped input the pipeline doesn't produce are skipped, with the message "Skipping metric workflow… with inputs the simulated data doesn't provide".
  For example, gsm.kri's `srs0002` needs a `Reporting_ActionLog` during the pipeline run, so the bundle doesn't run it.
- A missing `Mapped_*` input is not skipped: the build fails, so gaps in the simulation are caught.
  Add the missing domain (see [Add a raw domain](#add-a-raw-domain)).

Downstream tests shouldn't hard-code the number of metrics or rows, because they change between releases.

## Add a dataset

A new dataset is a new object in the bundle, served by gsm.core alongside `lSource` and the `analytics*` and `reporting*` tables.
It needs work in gsm.datasim first, then gsm.core, in this order:

1. Build it in gsm.datasim.
2. Publish it (by merging the gsm.datasim change).
3. Serve and document it in gsm.core.
4. Use it downstream.

The steps use `reportingActionLog` (Gilead-Public/gsm.datasim#134, Gilead-Public/gsm.core#183) as the worked example.
Replace `reportingNEWOBJECT` with the new object's name.

### Step 1: Build it in gsm.datasim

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

#### Test it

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

### Step 2: Publish it

Merging the gsm.datasim change to `dev` runs the `testdata-build.yaml` workflow.
A new object changes the fingerprint, so this publishes a new `data-<fp12>` release and records it on the `data-index` branch.

After the merge, confirm:

- The release's `snapshot.json` lists the object under `objects`.
- The release has `snapshot.json`, one `.rds` per object, and `data-<fp12>.zip` (the whole bundle folder, CSVs included) with its `.sha256`.

Note the release tag for the gsm.core work; `reportingActionLog` was first published in `data-93c32c4a8ce3`, for example.

Published bundles never change, and the same package versions must always produce the same data.
If publishing fails because a rebuild produced different data, something in the new generator isn't deterministic (see Step 1, item 2).

### Step 3: Serve and document it in gsm.core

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

### Step 4: Use it downstream

Other packages read the object as `gsm.core::<name>`.
For example, gsm.kri reads `gsm.core::reportingActionLog` (Gilead-Public/gsm.kri#281).
Don't hard-code row counts in tests, because they change between releases.

### Older bundles

Bundles published before the object was added don't have it.
If gsm.core selects one (for example, because the installed packages predate the object), the binding returns `NULL` with a warning.
A local build from `gsm.core::rebuild_local_testdata()` also lacks it if the installed gsm.datasim is older: update gsm.datasim and rerun `gsm.core::rebuild_local_testdata()`.
To test against a specific release, set `GSM_TESTDATA_TAG=data-<fp12>` or call `gsm.core::use_testdata_tag()`.

## Checklists

### Raw domain

- [ ] gsm.mapping: `inst/workflow/1_mappings/<DOMAIN>.yaml`, named so it contains no existing mapping name; merged or installed locally
- [ ] gsm.datasim: `Raw_<DOMAIN>()` generator that restores the caller's RNG state
- [ ] gsm.datasim: registered in `get_domain_registry()`; prerequisites in `.registry_prerequisites_met()` (if not `Raw_SITE` and `Raw_SUBJ`)
- [ ] gsm.datasim: listed in `domains` (or `extra_mappings` / `raw_domains`) in `inst/testdata/bundle-config.yaml`; `read_testdata_config()` passes
- [ ] gsm.datasim: new packages in `.bundle_packages` (if any)
- [ ] gsm.datasim: generator tests, `lSource` bundle test, NEWS
- [ ] Merged to `dev`; the new bundle's `lSource` has `Raw_<DOMAIN>`

### KRI

- [ ] Its mapped data exists (or the raw domain was added first)
- [ ] gsm.kri (or gsm.qtl): workflow in `inst/workflow/2_metrics`
- [ ] The bundle build ran it (not skipped, no missing `Mapped_*` input); results are in `reporting*`

### Dataset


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
