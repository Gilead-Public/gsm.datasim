# Test data bundles

The gsm packages share one set of example data:
[`gsm.core::lSource`](https://gilead-public.github.io/gsm.core/reference/lSource.html)
(raw data), the `analytics*` tables and the `reporting*` tables.
gsm.datasim builds this data as a **test data bundle**, publishes it as
a GitHub release, and gsm.core downloads and caches the release that
matches your installed packages.

This article explains what a bundle contains, how it is configured,
built and published, how gsm.core picks one, and how to add a new raw
domain to it. A bundle build runs the full gsm pipeline and takes
several minutes, so none of the code here runs when the site is built.

## What a bundle contains

[`build_testdata_bundle()`](https://gilead-public.github.io/gsm.datasim/dev/reference/build_testdata_bundle.md)
writes one folder:

    <output_dir>/
      snapshot.json
      lSource.rds
      analytics{Input,Summary}{,_country}.rds / .csv
      reporting{Results,Groups,Bounds,Metrics}{,_country,_study}.rds / .csv

| Object | Contents |
|----|----|
| `lSource` | The raw data (`Raw_*` tables) from the final simulated snapshot. |
| `analyticsInput`, `analyticsSummary` | `Analysis_Input` and `Analysis_Summary` of `kri0001`, final snapshot. `_country` versions use `cou0001`. |
| `reportingResults`, `reportingGroups`, `reportingBounds`, `reportingMetrics` | Site-level reporting tables. Results and Bounds stack every snapshot; Groups and Metrics describe the final snapshot. |
| `*_country`, `*_study` | The same reporting tables at country (`cou*`) and study (`qtl*`) level. |

The RDS files are the data. The CSVs are a convenience copy and are not
part of the bundle’s identity.

`snapshot.json` describes the bundle in gsm.core’s refresh snapshot
format (version 2). It lists each RDS object with its digest and records
the version and `RemoteSha` of every package that built it:

``` r

snapshot <- read_testdata_snapshot("bundle")
names(snapshot)
#> [1] "refresh_snapshot" "key" "created" "objects" "packages" "metadata"
snapshot$metadata$fingerprint
snapshot$metadata$inputs_hash
```

Two hashes identify a bundle:

- **`fingerprint`**: a hash of the object digests. Two builds with
  identical data share a fingerprint, whenever and wherever they were
  built.
- **`inputs_hash`**: a hash of the building packages’ versions and
  `RemoteSha`s. gsm.core computes the same hash from your installed
  packages to find the matching bundle.

[`read_testdata_object()`](https://gilead-public.github.io/gsm.datasim/dev/reference/read_testdata_object.md)
reads one object back and checks it against its digest:

``` r

lSource <- read_testdata_object("bundle", "lSource")
results <- read_testdata_object("bundle", "reportingResults")
```

See
[`?build_testdata_bundle`](https://gilead-public.github.io/gsm.datasim/dev/reference/build_testdata_bundle.md)
for the full `snapshot.json` specification.

## Configuration

The simulation parameters live in `inst/testdata/bundle-config.yaml`:

``` yaml
seed: 1235
study_id: AA-AA-000-0000
participants: 1000
sites: 150
snapshots: 3
interval: 1 month
snapshot_dates:
  - 2025-02-01
  - 2025-03-01
  - 2025-04-01
domains:
  - AE
  - COUNTRY
  # ...
extra_mappings:
  - IPNS
```

| Field | Meaning |
|----|----|
| `seed` | RNG seed. The build pins the RNG kinds too, so it doesn’t depend on your session. |
| `study_id`, `participants`, `sites` | Passed to [`create_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_longitudinal_study.md). |
| `snapshots`, `interval`, `snapshot_dates` | Number of snapshots and the `SnapshotDate` stamped on each one. Needs one strictly increasing date per snapshot. |
| `domains` | Domains to simulate. Each one is also the name of a gsm.mapping workflow that maps it. |
| `extra_mappings` | Extra gsm.mapping workflows to run that have no raw domain of their own (for example `IPNS`, derived from other mapped data). |

[`read_testdata_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/read_testdata_config.md)
reads and validates the file. It runs the same input checks as
[`create_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_longitudinal_study.md),
so a bad config fails before anything is built:

``` r

cfg <- read_testdata_config()
cfg$domains
```

## How a bundle is built

[`build_testdata_bundle()`](https://gilead-public.github.io/gsm.datasim/dev/reference/build_testdata_bundle.md)
runs these steps:

1.  Simulate raw data with
    [`create_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_longitudinal_study.md)
    using the config, and mark every site `Active`.
2.  For each snapshot, ingest the raw data with
    [`gsm.mapping::Ingest()`](https://gilead-public.github.io/gsm.mapping/reference/Ingest.html)
    and run the gsm.mapping workflows named in `domains` and
    `extra_mappings`.
3.  Run every gsm.kri metric workflow, **including inactive ones** so
    that the example reports show them, and the gsm.qtl metric
    workflows.
4.  Run the gsm.reporting workflows and stamp each snapshot’s
    `SnapshotDate`.
5.  Stack the reporting tables across snapshots, split them by group
    level, sort them on fixed keys, and write the CSV and RDS files and
    `snapshot.json`.

The workflows come from the **installed** gsm.mapping, gsm.kri, gsm.qtl
and gsm.reporting packages, not from this repository. A bundle therefore
reflects the exact package versions that built it, which is why gsm.core
matches bundles to packages.

Rows are sorted on explicit keys, so identical inputs always produce
byte-identical files and the same fingerprint. If the same package
versions ever produce a different fingerprint, publishing fails because
the build is not reproducible.

### Building one locally

``` r

build_testdata_bundle("bundle")
```

By default this refuses to run if any pipeline package was installed
without a `RemoteSha` (for example with `devtools::load_all()` or a
local install), because such a bundle could not be matched to published
package versions. Pass `allow_local = TRUE` for a bundle you only use
yourself. `overwrite = TRUE` replaces an existing bundle; a failed build
always leaves the old one in place.

To use a local bundle from gsm.core:

``` r

gsm.core::use_testdata_snapshot("bundle")
```

## How bundles are published

Publishing happens in GitHub Actions. You don’t need to run anything by
hand.

- **Pull requests.** In any repo that feeds the data, the `testdata-pr`
  workflow builds a bundle from the PR’s head commit, and the other test
  workflows in that PR use it. The bundle is deleted when the PR closes.
- **Merges to `dev` or `main`.** The `testdata` workflow in the merging
  repo asks gsm.datasim to run `testdata-build` on the same branch. That
  installs gsm.datasim and its `Remotes`, builds the bundle and:
  1.  creates a pre-release tagged `data-<first 12 hex of fingerprint>`
      if the data is new. Each release holds the zipped bundle,
      `snapshot.json` and one asset per RDS object, and is never changed
      once created.
  2.  records the build in `builds/<inputs_hash>.json` on the
      `data-index` branch and regenerates `index.json` there.

A build whose data is unchanged adds only a `data-index` entry pointing
at the existing release.

The packages that feed the data are listed in `.bundle_packages` (in
`R/build_testdata_bundle.R`) and published to `packages.json` on
`data-index`. The `data-index` branch README describes the index format.

## How gsm.core loads a bundle

The first time you use
[`gsm.core::lSource`](https://gilead-public.github.io/gsm.core/reference/lSource.html)
(or another test data object), gsm.core:

1.  computes the `inputs_hash` of your installed gsm packages and looks
    it up in `index.json` on gsm.datasim’s `data-index` branch. If
    there’s no exact match, each installed package narrows the candidate
    builds (by commit, then version) and the most recently built
    candidate is used;
2.  downloads that release’s objects, checks each against its digest,
    and caches them, so later sessions work offline.

See the “Release selection” section of
[`?gsm.core::lSource`](https://gilead-public.github.io/gsm.core/reference/lSource.html)
for the matching rules. To override the choice:

``` r

gsm.core::use_testdata_tag("data-8cde53949d4d") # one exact release
gsm.core::use_testdata_snapshot("bundle")       # a local bundle folder
gsm.core::use_testdata_cache_dir("~/gsm-cache") # where downloads are cached
```

### Working on gsm packages locally

When you change a gsm package locally, no published bundle matches your
code. Run this once:

``` r

use_gsm_datasim()
```

It adds
`options(gsm.testdata_builder = "gsm.datasim::build_testdata_bundle")`
to your `.Rprofile`. From then on, when your installed packages don’t
match a published build and at least one is local, gsm.core builds a
bundle from your local code with
`build_testdata_bundle(allow_local = TRUE)` and caches it. Run
[`gsm.core::rebuild_local_testdata()`](https://gilead-public.github.io/gsm.core/reference/rebuild_local_testdata.html)
after further code changes.

## Adding a domain to the bundle

Adding a raw domain to the shared data takes changes in two repos,
merged in order.

1.  **gsm.datasim: a generator.** Write the `Raw_<DOMAIN>()` generator
    and register it in `R/domain_registry.R`. The [domain
    registry](https://gilead-public.github.io/gsm.datasim/dev/articles/domain-registry.md)
    vignette covers registry entries, dependencies and count functions.

2.  **gsm.mapping: a mapping workflow.** Add
    `inst/workflow/1_mappings/<DOMAIN>.yaml` (its `spec` block and
    steps) and **merge it first**. The bundle build runs the installed
    gsm.mapping workflows, so a config entry without a merged mapping
    fails the build.

3.  **gsm.datasim: the config entry.** Add the domain to `domains` in
    `inst/testdata/bundle-config.yaml`. If the mapping has no raw domain
    of its own, add it to `extra_mappings` instead.

4.  **gsm.datasim: a bundle test.** In
    `tests/testthat/test-build_testdata_bundle.R`, build a small bundle
    with the real simulation and check that `lSource$Raw_<DOMAIN>` has
    the columns and cases the downstream metrics need. The fast fixtures
    in `helper-testdata_bundle.R` replace only the slow mapping, metric
    and reporting stage:

    ``` r

    test_that("the bundle's lSource has Raw_NEWDOMAIN (#NNN)", {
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

Merging the gsm.datasim PR to `dev` publishes a new bundle, after which
[`gsm.core::lSource`](https://gilead-public.github.io/gsm.core/reference/lSource.html)
includes the domain. No change to gsm.core is needed.

**Choose the mapping name carefully.** Workflows are selected by name
with substring matching, so a new name must not contain an existing one.
For example, a `SITEBURDEN` mapping would also be picked up wherever
`SITE` is requested.
