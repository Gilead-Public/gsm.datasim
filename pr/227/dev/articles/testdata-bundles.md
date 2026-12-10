# Test data bundles

The gsm packages share one set of example data, which is used to
illustrate how the packages work together. This example data is
available as
[`gsm.core::lSource`](https://gilead-public.github.io/gsm.core/reference/lSource.html)
(raw data), `gsm.core::analytics*` (analytics tables), and
`gsm.core::reporting*` (reporting tables). However, this data is not
statically stored in gsm.core. Instead, every time the data changes (via
changes in any gsm package), gsm.datasim simulates a study, runs it
through the gsm pipeline, and publishes the results as a *test data
bundle* GitHub release. The first time you use one of these objects,
gsm.core downloads the bundle built with the same gsm package versions
you have installed, and caches it.

Because each bundle comes from the real pipeline, the example data stays
in step with the packages: when gsm.kri adds a metric or gsm.mapping
changes a mapping, the next bundle includes the change.

This article explains what to do as a developer to ensure that the test
data bundles stay up to date with your changes.

## Where your data comes from

gsm.core looks for the bundle that was built with exactly the gsm
package versions you have installed. If there isn’t one, it uses a
heuristic to pick the closest match:

- A bundle built from the same package commit takes precedence over one
  built from the same package version, which in turn takes precedence
  over one built from an older version.
- Bundles built from newer versions than yours are never used.
- When several bundles are equally close, gsm.core takes the most
  recent.
- If none fits, it warns you and keeps using the data it downloaded last
  time.

Downloads are checked and cached, so later sessions work offline. The
“Release selection” section of
[`?gsm.core::lSource`](https://gilead-public.github.io/gsm.core/reference/lSource.html)
has the full rules.

To choose the data yourself:

``` r

gsm.core::use_testdata_tag("data-8cde53949d4d") # a specific published bundle
gsm.core::use_testdata_snapshot("bundle")       # a bundle folder on disk
gsm.core::use_testdata_cache_dir("~/gsm-cache") # where downloads are cached
```

## Working on gsm packages locally

To ensure that your local changes are reflected in the test data
bundles, you need to build a bundle from your local code. To make sure
gsm.core builds a bundle to match your local changes, run this once:

``` r

gsm.datasim::use_gsm_datasim() # impacts all local projects
# gsm.datasim::use_gsm_datasim("project") # impacts only the active project
```

This adds a line to your `.Rprofile` (or the project’s `.Rprofile`).
After you restart R, load or install your edited packages (for example,
with `devtools::load_all()` or `devtools::install()`). gsm.core and
gsm.datasim then build a bundle from your local code the next time you
access one of the gsm.core datasets and no published bundle matches it.
This only happens when at least one gsm package is a local install; if
everything is installed from GitHub, you get published data. The build
runs the whole pipeline and takes several minutes, so gsm.core caches
the result. If you change the code again, run
[`gsm.core::rebuild_local_testdata()`](https://gilead-public.github.io/gsm.core/reference/rebuild_local_testdata.html)
to reset your cache.

You can also build a bundle by hand and point gsm.core at it:

``` r

gsm.datasim::build_testdata_bundle("bundle", allow_local = TRUE)
gsm.core::use_testdata_snapshot("bundle")
```

Without `allow_local = TRUE`,
[`build_testdata_bundle()`](https://gilead-public.github.io/gsm.datasim/dev/reference/build_testdata_bundle.md)
stops if any gsm package wasn’t installed from a GitHub commit (for
example, a local install), because nobody else has that code and so
nobody else could use the bundle. Use `overwrite = TRUE` to replace a
bundle you built earlier.

## Working on gsm packages on GitHub

GitHub Actions automatically builds bundles in any GSM repository whose
code feeds the data.

When you open a pull request, a bundle is built from your branch (plus
the dev version of gsm.datasim and its dependencies other than the
package you’re modifying), and the PR’s tests use it. This bundle is
updated if you push additional changes, and it is deleted when the PR
closes.

When a PR is merged to `dev` or `main`, gsm.datasim builds a new bundle
from its equivalent branch and its declared dependencies. If the data is
new, it is published as a pre-release named `data-` plus the first 12
characters of the data’s fingerprint (see [What’s in a
bundle](#whats-in-a-bundle)). If the data matches an existing bundle,
that bundle is reused for the new package versions. Either way, the data
is associated with that specific set of packages (by version and SHA),
and anyone with those package versions gets the right data.

Published bundles never change. The same package versions must always
produce the same data; if a rebuild produces different data, publishing
fails. That usually means something in the simulation or pipeline isn’t
deterministic.

If the bundle starts to depend on a package it didn’t use before, add
that package to `.bundle_packages` in gsm.datasim’s
`R/build_testdata_bundle.R`. Only packages on that list trigger builds
when they change, and gsm.core uses only those packages to pick a
bundle.

## Changing the data

### Simulation settings

The simulated study is defined in gsm.datasim in
`fs::path_package("gsm.datasim", "testdata", "bundle-config.yaml")`:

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
| `seed` | Random seed. The data doesn’t depend on your R session’s RNG settings. |
| `study_id`, `participants`, `sites` | The study to simulate, passed to [`create_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_longitudinal_study.md). |
| `snapshots`, `interval`, `snapshot_dates` | How many snapshots to simulate, how far apart, and the `SnapshotDate` of each. List one date per snapshot, earliest first. |
| `domains` | Raw domains to simulate. Each name is also the gsm.mapping workflow that maps it. |
| `extra_mappings` | gsm.mapping workflows with no raw domain of their own, such as `IPNS`, which is built from other mapped data. |

To check your edits, run
[`read_testdata_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/read_testdata_config.md).
It reports the same errors
[`build_testdata_bundle()`](https://gilead-public.github.io/gsm.datasim/dev/reference/build_testdata_bundle.md)
would, without the wait.

Two things about the data come from the build itself rather than the
config:

- Every site is marked `Active`
- Every gsm.kri metric is run, including inactive ones, so the example
  reports show all of them.

### Adding or changing a domain

A new raw domain needs work in gsm.datasim and gsm.mapping, in this
order:

1.  In gsm.mapping, add `inst/workflow/1_mappings/<DOMAIN>.yaml`. This
    PR must be installed locally or merged before the next step.

2.  In gsm.datasim, write the `Raw_<DOMAIN>()` generator and register it
    in `R/domain_registry.R`. See the [domain
    registry](https://gilead-public.github.io/gsm.datasim/dev/articles/domain-registry.md)
    article.

3.  In gsm.datasim, add the domain to `domains` in
    `inst/testdata/bundle-config.yaml`. If it’s a mapping with no raw
    domain, add it to `extra_mappings` instead.

4.  In gsm.datasim, add a test to
    `tests/testthat/test-build_testdata_bundle.R` that checks `lSource`
    has the columns and cases the domain’s metrics need. It simulates a
    small study for real and swaps in fakes for the slow pipeline
    stages:

    ``` r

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

Once the gsm.datasim change is merged to `dev`, a new bundle is
published and
[`gsm.core::lSource`](https://gilead-public.github.io/gsm.core/reference/lSource.html)
includes the domain for anyone whose installed packages match that
build. gsm.core needs no change.

Pick the mapping name with care: workflows are matched by substring, so
a new name must not contain an existing one. A mapping called
`SITEBURDEN` would be run wherever `SITE` is asked for.

Changing an existing domain, such as adding a mapped column, usually
only needs a change to its gsm.mapping workflow. If the new column comes
from a raw column the simulation doesn’t produce yet, add that column to
the `Raw_<DOMAIN>()` generator in gsm.datasim.

### Adding a metric

A new KRI needs no change to gsm.datasim. Add its workflow to
`inst/workflow/2_metrics` in gsm.kri, and the next bundle runs it along
with every other gsm.kri metric, including inactive ones. gsm.qtl
metrics are picked up the same way.

The metric’s results appear in the `reporting*` tables.

If the metric needs mapped data that doesn’t exist yet, add it first, as
described in [Adding or changing a
domain](#adding-or-changing-a-domain).

## What’s in a bundle

A bundle is a folder:

    <output_dir>/
      snapshot.json
      lSource.rds
      analytics{Input,Summary}.rds / .csv
      analytics{Input,Summary}_country.csv
      reporting{Results,Groups,Bounds,Metrics}{,_country,_study}.rds / .csv

| Object | Contents |
|----|----|
| `lSource` | The raw data (`Raw_*` tables) from the last snapshot. |
| `analyticsInput`, `analyticsSummary` | `Analysis_Input` and `Analysis_Summary` of `kri0001`, last snapshot. |
| `analyticsInput_country`, `analyticsSummary_country` | The same for `cou0001`. CSV only. |
| `reportingResults`, `reportingGroups`, `reportingBounds`, `reportingMetrics` | Site-level reporting tables. Results and Bounds include every snapshot. Groups and Metrics come from the last snapshot only. |
| `*_country`, `*_study` | The same reporting tables at country (`cou*`) and study (`qtl*`) level. Each Groups table also has the Study rows. |

The RDS files are what gsm.core loads. The CSVs hold the same tables,
for reading outside R.

`snapshot.json` lists each RDS file with a checksum and records the
version and commit of every package that built the bundle. Two values in
it identify the bundle:

- `fingerprint` is a hash of the data. Bundles with identical data have
  the same fingerprint.
- `inputs_hash` is a hash of the package versions and commits. gsm.core
  computes it from your installed packages to look up the matching
  bundle.

``` r

snapshot <- read_testdata_snapshot("bundle")
snapshot$metadata$fingerprint
snapshot$metadata$inputs_hash
```

[`read_testdata_object()`](https://gilead-public.github.io/gsm.datasim/dev/reference/read_testdata_object.md)
reads one object and checks it against its checksum:

``` r

lSource <- read_testdata_object("bundle", "lSource")
results <- read_testdata_object("bundle", "reportingResults")
```

[`?build_testdata_bundle`](https://gilead-public.github.io/gsm.datasim/dev/reference/build_testdata_bundle.md)
documents `snapshot.json` in full.

To browse the objects in any published bundle (`lSource` tables,
`analytics*`, `reporting*`), use the [Test Data
Explorer](https://gilead-public.github.io/gsm.datasim/dev/testdata-explorer/index.md).

## Troubleshooting

| Problem | What to do |
|----|----|
| gsm.core warns that no published bundle matches your packages | The warning names the package that ruled out every bundle. Update it (or the other gsm packages) to a released or `dev` version, or pin a bundle with [`gsm.core::use_testdata_tag()`](https://gilead-public.github.io/gsm.core/reference/use_testdata_snapshot.html). |
| [`build_testdata_bundle()`](https://gilead-public.github.io/gsm.datasim/dev/reference/build_testdata_bundle.md) stops with “No RemoteSha” | One of your gsm packages is a local install. Pass `allow_local = TRUE`, or set up [`use_gsm_datasim()`](https://gilead-public.github.io/gsm.datasim/dev/reference/use_gsm_datasim.md). |
| The example data doesn’t reflect your latest local changes | Run [`gsm.core::rebuild_local_testdata()`](https://gilead-public.github.io/gsm.core/reference/rebuild_local_testdata.html). |
| The build fails after you add a domain to the config | The gsm.mapping workflow for it probably isn’t merged or installed yet. |
| Publishing fails because a rebuild produced different data | Something in the simulation or pipeline isn’t deterministic for the same package versions. |
