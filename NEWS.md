# gsm.datasim v2.3.0

This minor release expands simulated data for site risk assessments and adds tools for exploring and extending the shared test data bundles.

- New `Raw_BURDEN` domain simulates per-site active-protocol counts for the Site Burden KRI and is included in the test data bundle (#203).
- New `Raw_SDRWORKLOAD` domain simulates per-site pending SDR visits and upcoming IMVs for the SDR Workload KRI, covering every threshold boundary, and is included in the test data bundle (#229).
- Simulated `Raw_AE` now carries the SAE late flag `drv_sae_late_flag`, with site patterns that reach every SAE Timeliness status (#228).
- Simulated `Raw_SUBJ` now carries `drv_sae_exposure_period` for participants with at least one SAE (#228).
- New `apply_ae_denominator_derivations()` simulates the AE / SAE Rate exposure denominators `drv_time_on_study` and `drv_time_on_treatment` on `Raw_SUBJ` (#212).
- New `apply_premature_death_derivations()` simulates the four Premature Death fields on `Raw_SUBJ` (#213).
- Simulated raw data now includes upstream study disposition fields on every snapshot (#169).
- Simulated `Raw_ENROLL` now carries the screen-failure reason `sfreas`, with Inclusion/Exclusion failures backed by `Raw_IE` (#215).
- Simulated data now covers every COD tracker category for deaths, study discontinuations, consent withdrawals and protocol deviations (#215).
- New `death_rate` argument to `create_study_config()` and related study builders sets the share of participants with a death record (#215).
- The test data bundle config accepts `raw_domains`, which are simulated but not mapped; the bundle now includes `Raw_Consents` this way (#215).
- The test data bundle now fills the previous-snapshot and change columns of the `reportingResults*` objects (#234).
- New ActionLog simulators (`simulate_action_log()` and friends) generate synthetic ActionLog data in grail's schema, and the test data bundle now includes a matching `reportingActionLog` (#134).
- New `Skill_AddDataset()` installs an AI agent skill that walks through adding raw domains, KRIs or objects to the test data bundles (#181).
- The pkgdown site has a new Test Data Explorer for browsing objects in any published test data bundle (#155).

# gsm.datasim v2.2.0

This minor release makes gsm.datasim the source of the shared gsm test data: it builds the bundles that gsm.core serves, and publishes them automatically.

- New `build_testdata_bundle()` produces the shared gsm test data (`lSource`, `analytics*`, `reporting*`) for use in other gsm packages (#151, #187). `read_testdata_config()`, `read_testdata_object()` and `read_testdata_snapshot()` read a bundle's configuration, objects and snapshot.
- Bundles are fingerprinted by R object digest using gsm.core's exported snapshot tools (snapshot format 2), so fingerprints no longer depend on CSV line endings, RDS compression or R version. gsm.core moves from Suggests to Imports (#188).
- Test data bundles are published automatically as `data-<fp12>` releases when gsm.datasim, or another gsm package that feeds the bundle, merges to `dev` or `main` (#153, #182, #183).
- New `use_gsm_datasim()` adds `options(gsm.testdata_builder = "gsm.datasim::build_testdata_bundle")` to your `.Rprofile`, so gsm.core builds test data from local gsm code when needed (#190).
- Simulated `Raw_AE` data now carries AE outcome (`aeout`), derived
  relatedness (`aereldrv`) and serious-death flag (`aesdth`), with
  deterministic fatal-AE cases linked to `Raw_Death`: participants with one,
  several or no qualifying fatal AEs, related, not related and missing
  relatedness, plus a fatal AE on a participant with no death record (#142).

# gsm.datasim v2.1.0

This minor release adds simulated data for the IP Compliance (IP non-starters and premature treatment discontinuation) and Repeat Measurements analytics, and keeps longitudinal snapshots consistent from one snapshot to the next.

## New Features

- `Raw_VS` is a new vital signs simulator (weight, systolic and diastolic blood pressure). It simulates consecutive repeated measurements at site-specific
  rates, and each site keeps its risk band across snapshots. A new
  `risk_profile` argument, accepted by the study-creation functions
  alongside `participants`/`sites`, controls how many sites land in each risk
  band (#113, #143, #170).

- Simulated `Raw_SUBJ` data now covers IP non-starter, kit assignment and
  premature treatment discontinuation scenarios, with more realistic dosing
  timelines and study completion records consistent with each subject's status
  (#122, #140, #157, #138, #173).

## Bug Fixes

- `create_longitudinal_study()` / `generate_study_snapshots()` snapshots no longer generate independent single-snapshot studies. Instead, each snapshot builds off the previous one, preserving subject, site, and enrollment continuity and letting exposure accumulate across snapshots (#165).
- `RunWorkflows()` is now called with its full `lWorkflows` argument name, removing a partial-match warning (#158).

# gsm.datasim v2.0.0

This major release introduces a composable study builder API, longitudinal multi-snapshot study support, workflow-driven data generation, a domain registry, and parquet export. Analytics and reporting are now powered by the `workr` workflow engine.

## Breaking Changes

- `generate_rawdata_for_single_study()` and `raw_data_generator()` are deprecated in favour of the study builder API (`create_study_config()` + `generate_study_data()`). Existing calls still work but emit a deprecation warning.
- `gsm.core`, `gsm.kri`, `gsm.mapping`, and `gsm.reporting` moved from hard dependencies to `Suggests`, as pipelines now run on the `workr` engine. Install those packages only if you run the analytics/reporting pipelines.

## New Features

- **Study builder API:** build study configs with `create_study_config()` (or `create_standard_study_config()`), refine them with `set_outlier_config()`, `set_temporal_config()`, and `add_dataset_config()` / `remove_dataset_config()`, validate with `validate_study_config()`, and generate data via `generate_study_data()`.
- **Longitudinal studies:** `create_longitudinal_study()` and `quick_longitudinal_study()` generate complete multi-snapshot studies with optional analytics/reporting; `create_multiple_longitudinal_studies()` and `export_multiple_studies()` handle portfolios. Extract results with `get_snapshot_data()`, `get_domain_timeline()`, and `get_available_domains()` (the latter also serves as a standalone registry lookup when called with no arguments), and run pipelines on existing studies with `run_longitudinal_analytics()` / `run_longitudinal_reporting()`.
- **Domain registry & workflow-driven generation:** `get_domain_registry()` exposes known domains; `generate_data_from_workflows()` and `generate_raw_data_for_endpoints()` generate data directly from `gsm.mapping` workflow specs; `generate_unknown_domain()` handles domains outside the registry via inferred column types.
- **Parquet export:** `export_study_data()` now supports `"csv"` (default), `"parquet"`, or `"both"` via the `format` argument (parquet requires the `arrow` package).
- **New domains:** added `Raw_VISIT`, `Raw_Death` (including a `deathcls` classification column), `Raw_Consents`, `Raw_Baseline`, `Raw_Randomization`, `Raw_OverallResponse`, and `Raw_GENERAL`, plus gradual enrollment simulation and timestamp support across existing domains.

# gsm.datasim v1.1.3

This patch release makes the following updates:

- Added `strStartDate` to `generate_rawdata_for_single_study()` and `raw_data_generator()` to allow arbitrary snapshot start dates.
- Added `db_lock_dt` generation in `Raw_STUDY` based on the snapshot global max date.
- Updated default count scaling for `SDRGCOMP` and `AntiCancer` records in `generate_rawdata_for_single_study()`.

# gsm.datasim v1.1.2
This release resolves a bug involving duplicate records in the randomization domain.

# gsm.datasim v1.1.1
This release adds new contributor guidelines and standardized issue templates.

# gsm.datasim v1.1.0

## Notable Changes:
**New Mapping Workflows Support:**
- Additional workflow support for "IE" domain
- dates/timestamp support for many domains now available.

# gsm.datasim v1.0.0

We are excited to announce the first major release of the `gsm.datasim` package, 
a collection of functions to generate synthetic test data for the RBQM of Clinical Trials based on several parameters.

## Notable Changes:
**User-facing functions**
- `generate_rawdata_for_single_study()` can create snapshot(s) for a single study when provided with the proper parameters and appropriate mapping specifications.
- `raw_data_generator()` is a wrapper to run `generate_rawdata_for_single_study()` to create multiple studies if providing a template/dataset containing a variety of these parameters.

**New Mapping Workflows Support:**
- All workflows that exist in `gsm.mapping`'s `inst/workflow/1_mappings` are now supported, 
with "STUDY", "SUBJ", "SITE" and "ENROLL" always being required. 
- There are many `gsm.endpoints` specific domains, such as `Anticancer` and `OverallResponse` 
that now have support as well.

**Replacing `clindata` with `gsm.datasim`:**
- The object `gsm.core::lSource` was created using `gsm.datasim` for examples, tests, and vignettes across the `gsm` ecosystem.
This object is based on "core mappings" which include: "AE", "COUNTRY", "DATACHG", "DATAENT", "ENROLL", "LB", "PD", "PK", "QUERY", "STUDY", "STUDCOMP", "SDRGCOMP", "SITE", "SUBJ" 
