# Changelog

## gsm.datasim (development version)

This minor release expands simulated data for site risk assessments and
adds tools for exploring and extending the shared test data bundles.

- `Raw_SUBJ` now carries subject-level `drv_sae_exposure_period` for
  participants with at least one SAE. The integer is calculated from
  main-study consent through the study-disposition end date, using
  `(end - start) + 1`; participants without an SAE or with incomplete
  start/end dates receive `NA`. Enrollment is used as a fallback only
  when no consent extract is provided.
- Simulated `Raw_AE` now carries the SAE late flag `drv_sae_late_flag`
  from the SAE Timeliness data spec (Gilead-BioStats/gsm.roadmap#451):
  `NA` for non-serious AEs, `"Y"`/`"N"` for SAEs. Each site’s SAEs
  follow a pattern keyed on the site ID, so most sites report on time,
  some report one SAE late and recover, and a minority report late
  repeatedly; the bundle’s sites reach every SAE Timeliness status (Red,
  Yellow, Green after recovery, Green). An SAE’s `mincreated_dts` now
  agrees with its flag (0-1 days after the AE start date on time, 2-5
  days late) and is never after the snapshot date. The flag is derived
  without RNG draws
  ([\#228](https://github.com/Gilead-Public/gsm.datasim/issues/228)).
- The test data bundle fills the previous-snapshot and change columns of
  `reportingResults`, `reportingResults_country` and
  `reportingResults_study` (`Flag_Previous`, `Score_Change` and the
  like) from the second snapshot on. They were all `NA`
  ([\#234](https://github.com/Gilead-Public/gsm.datasim/issues/234)).
- New `apply_ae_denominator_derivations()` simulates the two AE / SAE
  Rate exposure denominators proposed in Gilead-BioStats/gsm.roadmap#481
  on `Raw_SUBJ`: `drv_time_on_study` and `drv_time_on_treatment`
  (integer days). They are derived from the simulated enrollment, first
  dose, treatment completion and study disposition fields on every
  snapshot, with a 30-day safety follow-up window and without RNG draws
  ([\#212](https://github.com/Gilead-Public/gsm.datasim/issues/212)).
  `drv_sae_exposure_period` is derived separately from SAE and consent
  records.
- New `Raw_SDRWORKLOAD` domain simulates the Redshift SDR Workload
  product per site (`study_id`, `site_id`, `pending_sdr_visit_count`,
  `upcoming_imv_flag`, `next_imv_start_date`, `as_of_date`) for the SDR
  Workload KRI. Every threshold boundary (15, 16, 20 and 21 pending
  visits, with and without an upcoming IMV) is present, and about 8% of
  sites are left without a row. It is in the test data bundle and leaves
  the other simulated domains unchanged. The bundle simulates raw data
  at its configured reporting snapshot dates
  ([\#229](https://github.com/Gilead-Public/gsm.datasim/issues/229),
  Gilead-BioStats/gsm.roadmap#451).
- New
  [`Skill_AddDataset()`](https://gilead-public.github.io/gsm.datasim/dev/reference/Skill_AddDataset.md)
  installs an AI agent skill (`add-dataset`) into a package repository.
  The skill walks through adding data to the test data bundles: a new
  raw domain (gsm.mapping, then gsm.datasim), a new KRI (gsm.kri or
  gsm.qtl only), or a new object (built and published in gsm.datasim,
  then served and documented in gsm.core)
  ([\#181](https://github.com/Gilead-Public/gsm.datasim/issues/181)).
- New `Raw_BURDEN` domain simulates the DQS active-protocol count per
  site (`edc_site_id`, `active_protocol_count`) for the Site Burden KRI,
  with about 8% of sites left without a row. It is in the test data
  bundle and leaves the other simulated domains unchanged
  ([\#203](https://github.com/Gilead-Public/gsm.datasim/issues/203)).
- New ActionLog simulators generate reproducible synthetic ActionLog
  data in grail’s source-neutral schema for testing action-aware
  workflows and reports such as the Site Risk Score:
  [`simulate_action_log()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log.md),
  [`simulate_action_log_reviews()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log_reviews.md),
  [`simulate_action_log_domains()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log_domains.md),
  [`simulate_action_log_lookback_scenarios()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log_lookback_scenarios.md),
  [`simulate_risk_signal_work_items()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_risk_signal_work_items.md),
  and
  [`project_action_log_domains()`](https://gilead-public.github.io/gsm.datasim/dev/reference/project_action_log_domains.md).
  The test data bundle now includes `reportingActionLog`, an ActionLog
  for the bundle’s flagged site KRI results across every snapshot, so it
  always matches `reportingResults`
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
    “Blank”. Every enrolled participant also gets an initial main-study
    consent (`constype` “CONSENT”), dated on enrollment, which starts
    `drv_sae_exposure_period`. The `Consents` mapping keeps only
    withdrawals, so mapped data is unchanged.
  - `Raw_PD` adds a “Stratification error” category.
- New `death_rate` argument to
  [`create_study_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_study_config.md),
  [`create_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_longitudinal_study.md),
  [`generate_data_from_workflows()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_data_from_workflows.md)
  and related study builders sets the share of participants with a death
  record. The default is 1/85. Study completion death reasons use
  available death slots; excess reasons are changed to “Physician
  Decision” so the target is preserved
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
