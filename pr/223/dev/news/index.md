# Changelog

## gsm.datasim (development version)

- Added deterministic ActionLog simulators and source-neutral
  `AllRiskSignals` and `Actions` domains for workflow and report testing
  ([\#134](https://github.com/Gilead-Public/gsm.datasim/issues/134)).
- Added
  [`simulate_action_log_reviews()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log_reviews.md)
  to generate reproducible review scenarios for action-aware Site Risk
  Score examples
  ([\#134](https://github.com/Gilead-Public/gsm.datasim/issues/134)).
- Aligned simulated ActionLog records with grail’s source-neutral
  reporting schema
  ([\#134](https://github.com/Gilead-Public/gsm.datasim/issues/134)).
- [`build_testdata_bundle()`](https://gilead-public.github.io/gsm.datasim/dev/reference/build_testdata_bundle.md)
  skips metric workflows whose spec needs an input that no mapping
  produces, such as gsm.kri’s ActionLog-based `srs0002`, so bundles can
  be built with packages that include them
  ([\#134](https://github.com/Gilead-Public/gsm.datasim/issues/134)).
- [`build_testdata_bundle()`](https://gilead-public.github.io/gsm.datasim/dev/reference/build_testdata_bundle.md)
  now publishes `reportingActionLog` (`reportingActionLog.rds` and
  `.csv`), a synthetic ActionLog built from the bundle’s own site-level
  KRI results: one frozen
  [`simulate_action_log_reviews()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log_reviews.md)
  extraction per snapshot, with lifecycle dates kept from the first
  extraction that saw each signal or action. Because it’s built from the
  same `reportingResults`, it always matches them
  ([\#134](https://github.com/Gilead-Public/gsm.datasim/issues/134)).
- The pkgdown site has a new Test Data Explorer (Examples menu). It’s a
  standalone page for browsing the objects gsm.core serves (`lSource`
  tables, `analytics*`, `reporting*`) from any published `data-*` test
  data bundle, with sort, search and a schema summary. The
  `explorer-data` workflow keeps it current by rebuilding the
  `explorer-data` branch from the releases
  ([\#155](https://github.com/Gilead-Public/gsm.datasim/issues/155)).
- New
  [`apply_premature_death_derivations()`](https://gilead-public.github.io/gsm.datasim/dev/reference/apply_premature_death_derivations.md)
  simulates the four premature death fields from the Premature Death
  data spec (Gilead-BioStats/gsm.roadmap#121) on `Raw_SUBJ`:
  `drv_days_lapsed_enrl_death`, `drv_premature_death_status`,
  `drv_treatment_related_death` and `drv_ae_medra_coded_terms`. They are
  derived from the snapshot’s `Raw_Death`, `Raw_AE` and `Raw_STUDCOMP`
  without RNG draws
  ([\#213](https://github.com/Gilead-Public/gsm.datasim/issues/213)).
- Both raw-data generation paths now add upstream study disposition
  fields on every snapshot, including unenrolled participants. The
  simulation follows the draft gsm.roadmap#61 date-precedence examples
  without defining metric denominators.
- New
  [`apply_premature_death_derivations()`](https://gilead-public.github.io/gsm.datasim/dev/reference/apply_premature_death_derivations.md)
  simulates the four premature death fields from the Premature Death
  data spec (Gilead-BioStats/gsm.roadmap#121) on `Raw_SUBJ`:
  `drv_days_lapsed_enrl_death`, `drv_premature_death_status`,
  `drv_treatment_related_death` and `drv_ae_medra_coded_terms`. They are
  derived from the snapshot’s `Raw_Death`, `Raw_AE` and `Raw_STUDCOMP`
  without RNG draws
  ([\#213](https://github.com/Gilead-Public/gsm.datasim/issues/213)).
- Simulated `Raw_ENROLL` data now carries the screen-failure reason
  `sfreas` on screen-failure rows. As in raw+, `sfreas` is blank for
  Inclusion/Exclusion failures; those participants get a violated
  criterion in `Raw_IE` instead, and gsm.mapping derives the I/E reason.
  The codelist is provisional until the raw+ codelist is confirmed
  ([\#215](https://github.com/Gilead-Public/gsm.datasim/issues/215)).
- Simulated data now covers every category of the COD tracker
  distributions (Gilead-BioStats/gsm.roadmap#617), all without extra RNG
  draws:
  - `Raw_Death` dates are aligned with enrollment, so both
    premature-death windows (1-30 and 31-90 days) occur. Every enrolled
    participant whose `Raw_STUDCOMP` reason is “Death” gets a death
    record.
  - `Raw_STUDCOMP` adds a “Physician Decision” reason, giving the “Study
    Discontinuation: Other” disposition.
  - `Raw_Consents` adds consent withdrawals that match `Raw_STUDCOMP`,
    giving the “Withdrawal by Participant” disposition. Every “Withdrew
    Consent” participant gets one, so no simulated disposition is
    “Blank”.
  - `Raw_PD` adds a “Stratification error” category.
- New `death_rate` argument to
  [`create_study_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_study_config.md),
  [`create_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_longitudinal_study.md),
  [`generate_data_from_workflows()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_data_from_workflows.md)
  and related study builders sets the share of participants with a death
  record. The default (1/85) leaves output unchanged
  ([\#617](https://github.com/Gilead-Public/gsm.datasim/issues/617)).
- The test data bundle config accepts `raw_domains`, which are simulated
  but not mapped. The bundle now simulates `Raw_Consents` this way, so
  `lSource` carries it
  ([\#617](https://github.com/Gilead-Public/gsm.datasim/issues/617)).

## gsm.datasim v2.2.0

This minor release makes gsm.datasim the source of the shared gsm test
data: it builds the bundles that gsm.core serves, and publishes them
automatically.

- New
  [`build_testdata_bundle()`](https://gilead-public.github.io/gsm.datasim/dev/reference/build_testdata_bundle.md)
  produces the shared gsm test data (`lSource`, `analytics*`,
  `reporting*`) for use in other gsm packages
  ([\#151](https://github.com/Gilead-Public/gsm.datasim/issues/151),
  [\#187](https://github.com/Gilead-Public/gsm.datasim/issues/187)).
  [`read_testdata_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/read_testdata_config.md),
  [`read_testdata_object()`](https://gilead-public.github.io/gsm.datasim/dev/reference/read_testdata_object.md)
  and
  [`read_testdata_snapshot()`](https://gilead-public.github.io/gsm.datasim/dev/reference/read_testdata_snapshot.md)
  read a bundle’s configuration, objects and snapshot.
- Bundles are fingerprinted by R object digest using gsm.core’s exported
  snapshot tools (snapshot format 2), so fingerprints no longer depend
  on CSV line endings, RDS compression or R version. gsm.core moves from
  Suggests to Imports
  ([\#188](https://github.com/Gilead-Public/gsm.datasim/issues/188)).
- Test data bundles are published automatically as `data-<fp12>`
  releases when gsm.datasim, or another gsm package that feeds the
  bundle, merges to `dev` or `main`
  ([\#153](https://github.com/Gilead-Public/gsm.datasim/issues/153),
  [\#182](https://github.com/Gilead-Public/gsm.datasim/issues/182),
  [\#183](https://github.com/Gilead-Public/gsm.datasim/issues/183)).
- New
  [`use_gsm_datasim()`](https://gilead-public.github.io/gsm.datasim/dev/reference/use_gsm_datasim.md)
  adds
  `options(gsm.testdata_builder = "gsm.datasim::build_testdata_bundle")`
  to your `.Rprofile`, so gsm.core builds test data from local gsm code
  when needed
  ([\#190](https://github.com/Gilead-Public/gsm.datasim/issues/190)).
- Simulated `Raw_AE` data now carries AE outcome (`aeout`), derived
  relatedness (`aereldrv`) and serious-death flag (`aesdth`), with
  deterministic fatal-AE cases linked to `Raw_Death`: participants with
  one, several or no qualifying fatal AEs, related, not related and
  missing relatedness, plus a fatal AE on a participant with no death
  record
  ([\#142](https://github.com/Gilead-Public/gsm.datasim/issues/142)).

## gsm.datasim v2.1.0

This minor release adds simulated data for the IP Compliance (IP
non-starters and premature treatment discontinuation) and Repeat
Measurements analytics, and keeps longitudinal snapshots consistent from
one snapshot to the next.

### New Features

- `Raw_VS` is a new vital signs simulator (weight, systolic and
  diastolic blood pressure). It simulates consecutive repeated
  measurements at site-specific rates, and each site keeps its risk band
  across snapshots. A new `risk_profile` argument, accepted by the
  study-creation functions alongside `participants`/`sites`, controls
  how many sites land in each risk band
  ([\#113](https://github.com/Gilead-Public/gsm.datasim/issues/113),
  [\#143](https://github.com/Gilead-Public/gsm.datasim/issues/143),
  [\#170](https://github.com/Gilead-Public/gsm.datasim/issues/170)).

- Simulated `Raw_SUBJ` data now covers IP non-starter, kit assignment
  and premature treatment discontinuation scenarios, with more realistic
  dosing timelines and study completion records consistent with each
  subject’s status
  ([\#122](https://github.com/Gilead-Public/gsm.datasim/issues/122),
  [\#140](https://github.com/Gilead-Public/gsm.datasim/issues/140),
  [\#157](https://github.com/Gilead-Public/gsm.datasim/issues/157),
  [\#138](https://github.com/Gilead-Public/gsm.datasim/issues/138),
  [\#173](https://github.com/Gilead-Public/gsm.datasim/issues/173)).

### Bug Fixes

- [`create_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_longitudinal_study.md)
  /
  [`generate_study_snapshots()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_study_snapshots.md)
  snapshots no longer generate independent single-snapshot studies.
  Instead, each snapshot builds off the previous one, preserving
  subject, site, and enrollment continuity and letting exposure
  accumulate across snapshots
  ([\#165](https://github.com/Gilead-Public/gsm.datasim/issues/165)).
- `RunWorkflows()` is now called with its full `lWorkflows` argument
  name, removing a partial-match warning
  ([\#158](https://github.com/Gilead-Public/gsm.datasim/issues/158)).

## gsm.datasim v2.0.0

This major release introduces a composable study builder API,
longitudinal multi-snapshot study support, workflow-driven data
generation, a domain registry, and parquet export. Analytics and
reporting are now powered by the `workr` workflow engine.

### Breaking Changes

- [`generate_rawdata_for_single_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_rawdata_for_single_study.md)
  and
  [`raw_data_generator()`](https://gilead-public.github.io/gsm.datasim/dev/reference/raw_data_generator.md)
  are deprecated in favour of the study builder API
  ([`create_study_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_study_config.md) +
  [`generate_study_data()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_study_data.md)).
  Existing calls still work but emit a deprecation warning.
- `gsm.core`, `gsm.kri`, `gsm.mapping`, and `gsm.reporting` moved from
  hard dependencies to `Suggests`, as pipelines now run on the `workr`
  engine. Install those packages only if you run the analytics/reporting
  pipelines.

### New Features

- **Study builder API:** build study configs with
  [`create_study_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_study_config.md)
  (or
  [`create_standard_study_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_standard_study_config.md)),
  refine them with
  [`set_outlier_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/set_outlier_config.md),
  [`set_temporal_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/set_temporal_config.md),
  and
  [`add_dataset_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/add_dataset_config.md)
  /
  [`remove_dataset_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/remove_dataset_config.md),
  validate with
  [`validate_study_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/validate_study_config.md),
  and generate data via
  [`generate_study_data()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_study_data.md).
- **Longitudinal studies:**
  [`create_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_longitudinal_study.md)
  and
  [`quick_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/quick_longitudinal_study.md)
  generate complete multi-snapshot studies with optional
  analytics/reporting;
  [`create_multiple_longitudinal_studies()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_multiple_longitudinal_studies.md)
  and
  [`export_multiple_studies()`](https://gilead-public.github.io/gsm.datasim/dev/reference/export_multiple_studies.md)
  handle portfolios. Extract results with
  [`get_snapshot_data()`](https://gilead-public.github.io/gsm.datasim/dev/reference/get_snapshot_data.md),
  [`get_domain_timeline()`](https://gilead-public.github.io/gsm.datasim/dev/reference/get_domain_timeline.md),
  and
  [`get_available_domains()`](https://gilead-public.github.io/gsm.datasim/dev/reference/get_available_domains.md)
  (the latter also serves as a standalone registry lookup when called
  with no arguments), and run pipelines on existing studies with
  [`run_longitudinal_analytics()`](https://gilead-public.github.io/gsm.datasim/dev/reference/run_longitudinal_analytics.md)
  /
  [`run_longitudinal_reporting()`](https://gilead-public.github.io/gsm.datasim/dev/reference/run_longitudinal_reporting.md).
- **Domain registry & workflow-driven generation:**
  [`get_domain_registry()`](https://gilead-public.github.io/gsm.datasim/dev/reference/get_domain_registry.md)
  exposes known domains;
  [`generate_data_from_workflows()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_data_from_workflows.md)
  and
  [`generate_raw_data_for_endpoints()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_raw_data_for_endpoints.md)
  generate data directly from `gsm.mapping` workflow specs;
  [`generate_unknown_domain()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_unknown_domain.md)
  handles domains outside the registry via inferred column types.
- **Parquet export:**
  [`export_study_data()`](https://gilead-public.github.io/gsm.datasim/dev/reference/export_study_data.md)
  now supports `"csv"` (default), `"parquet"`, or `"both"` via the
  `format` argument (parquet requires the `arrow` package).
- **New domains:** added `Raw_VISIT`, `Raw_Death` (including a
  `deathcls` classification column), `Raw_Consents`, `Raw_Baseline`,
  `Raw_Randomization`, `Raw_OverallResponse`, and `Raw_GENERAL`, plus
  gradual enrollment simulation and timestamp support across existing
  domains.

## gsm.datasim v1.1.3

This patch release makes the following updates:

- Added `strStartDate` to
  [`generate_rawdata_for_single_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_rawdata_for_single_study.md)
  and
  [`raw_data_generator()`](https://gilead-public.github.io/gsm.datasim/dev/reference/raw_data_generator.md)
  to allow arbitrary snapshot start dates.
- Added `db_lock_dt` generation in `Raw_STUDY` based on the snapshot
  global max date.
- Updated default count scaling for `SDRGCOMP` and `AntiCancer` records
  in
  [`generate_rawdata_for_single_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_rawdata_for_single_study.md).

## gsm.datasim v1.1.2

This release resolves a bug involving duplicate records in the
randomization domain.

## gsm.datasim v1.1.1

This release adds new contributor guidelines and standardized issue
templates.

## gsm.datasim v1.1.0

### Notable Changes:

**New Mapping Workflows Support:** - Additional workflow support for
“IE” domain - dates/timestamp support for many domains now available.

## gsm.datasim v1.0.0

We are excited to announce the first major release of the `gsm.datasim`
package, a collection of functions to generate synthetic test data for
the RBQM of Clinical Trials based on several parameters.

### Notable Changes:

**User-facing functions** -
[`generate_rawdata_for_single_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_rawdata_for_single_study.md)
can create snapshot(s) for a single study when provided with the proper
parameters and appropriate mapping specifications. -
[`raw_data_generator()`](https://gilead-public.github.io/gsm.datasim/dev/reference/raw_data_generator.md)
is a wrapper to run
[`generate_rawdata_for_single_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_rawdata_for_single_study.md)
to create multiple studies if providing a template/dataset containing a
variety of these parameters.

**New Mapping Workflows Support:** - All workflows that exist in
`gsm.mapping`’s `inst/workflow/1_mappings` are now supported, with
“STUDY”, “SUBJ”, “SITE” and “ENROLL” always being required. - There are
many `gsm.endpoints` specific domains, such as `Anticancer` and
`OverallResponse` that now have support as well.

**Replacing `clindata` with `gsm.datasim`:** - The object
[`gsm.core::lSource`](https://gilead-public.github.io/gsm.core/reference/lSource.html)
was created using `gsm.datasim` for examples, tests, and vignettes
across the `gsm` ecosystem. This object is based on “core mappings”
which include: “AE”, “COUNTRY”, “DATACHG”, “DATAENT”, “ENROLL”, “LB”,
“PD”, “PK”, “QUERY”, “STUDY”, “STUDCOMP”, “SDRGCOMP”, “SITE”, “SUBJ”
