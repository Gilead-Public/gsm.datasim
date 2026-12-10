# Package index

## Study configuration

- [`create_study_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_study_config.md)
  : Create Study Configuration
- [`create_standard_study_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_standard_study_config.md)
  : Create Study Configuration for Standard Datasets
- [`add_dataset_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/add_dataset_config.md)
  : Add Dataset Configuration
- [`remove_dataset_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/remove_dataset_config.md)
  : Remove Dataset Configuration
- [`set_temporal_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/set_temporal_config.md)
  : Set Temporal Configuration
- [`set_outlier_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/set_outlier_config.md)
  : Set Outlier Configuration
- [`validate_study_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/validate_study_config.md)
  : Validate Study Configuration
- [`validate_study_inputs()`](https://gilead-public.github.io/gsm.datasim/dev/reference/validate_study_inputs.md)
  : Study Utility Functions
- [`study_config_examples`](https://gilead-public.github.io/gsm.datasim/dev/reference/study_config_examples.md)
  : Example of config interface usage

## Generating study data

- [`generate_study_data()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_study_data.md)
  : Generate study data with configuration
- [`generate_study_snapshots()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_study_snapshots.md)
  : Generate study data across multiple snapshots
- [`generate_raw_data_from_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_raw_data_from_config.md)
  : Generate raw data from a study config
- [`generate_raw_data_for_endpoints()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_raw_data_for_endpoints.md)
  : Generate raw data for endpoints study (multi-package)
- [`generate_data_from_workflows()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_data_from_workflows.md)
  : Generate Raw Data from Workflow Specifications
- [`raw_data_generator()`](https://gilead-public.github.io/gsm.datasim/dev/reference/raw_data_generator.md)
  : Generate Raw Data for Study Snapshots
- [`prepare_combined_specs_for_generation()`](https://gilead-public.github.io/gsm.datasim/dev/reference/prepare_combined_specs_for_generation.md)
  : Prepare combined specs for generation
- [`ensure_core_mappings()`](https://gilead-public.github.io/gsm.datasim/dev/reference/ensure_core_mappings.md)
  : Ensure core mappings are included
- [`generate_column_by_type()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_column_by_type.md)
  : Generate a Single Column by Inferred Type
- [`generate_unknown_domain()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_unknown_domain.md)
  : Generate Data for an Unknown Domain
- [`parse_interval_to_snapshot_width()`](https://gilead-public.github.io/gsm.datasim/dev/reference/parse_interval_to_snapshot_width.md)
  : Parse interval string to snapshot width

## Longitudinal studies

- [`create_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_longitudinal_study.md)
  : High-Level Study Creation API
- [`create_longitudinal_study_data()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_longitudinal_study_data.md)
  : Create Longitudinal Study Data Structure
- [`quick_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/quick_longitudinal_study.md)
  : Quick longitudinal study creation
- [`create_multiple_longitudinal_studies()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_multiple_longitudinal_studies.md)
  : Create Multiple Longitudinal Studies
- [`study_portfolio()`](https://gilead-public.github.io/gsm.datasim/dev/reference/study_portfolio.md)
  : Create a portfolio of studies from a base config and per-study
  variants
- [`summarize_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/summarize_longitudinal_study.md)
  : Get Summary of Longitudinal Study
- [`get_snapshot_data()`](https://gilead-public.github.io/gsm.datasim/dev/reference/get_snapshot_data.md)
  : Get Data for Specific Snapshot
- [`summary(`*`<multiple_longitudinal_studies>`*`)`](https://gilead-public.github.io/gsm.datasim/dev/reference/summary.multiple_longitudinal_studies.md)
  : Summary method for multiple longitudinal studies
- [`print(`*`<multiple_longitudinal_studies>`*`)`](https://gilead-public.github.io/gsm.datasim/dev/reference/print.multiple_longitudinal_studies.md)
  : Print method for multiple longitudinal studies
- [`print(`*`<summary.multiple_longitudinal_studies>`*`)`](https://gilead-public.github.io/gsm.datasim/dev/reference/print.summary.multiple_longitudinal_studies.md)
  : Print method for summary of multiple longitudinal studies

## Analytics and reporting

- [`execute_analytics_pipeline()`](https://gilead-public.github.io/gsm.datasim/dev/reference/execute_analytics_pipeline.md)
  : Execute analytics pipeline
- [`execute_reporting_pipeline()`](https://gilead-public.github.io/gsm.datasim/dev/reference/execute_reporting_pipeline.md)
  : Execute the reporting pipeline using gsm.reporting workflows
- [`run_longitudinal_analytics()`](https://gilead-public.github.io/gsm.datasim/dev/reference/run_longitudinal_analytics.md)
  : Run Analytics Pipeline on Longitudinal Study
- [`run_longitudinal_reporting()`](https://gilead-public.github.io/gsm.datasim/dev/reference/run_longitudinal_reporting.md)
  : Run Reporting Pipeline on Longitudinal Study
- [`generate_analytics_layers()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_analytics_layers.md)
  : Generate analytics layers from raw data
- [`generate_reporting_layers()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_reporting_layers.md)
  : Generate reporting layers from analytics results

## Domain registry

- [`get_domain_registry()`](https://gilead-public.github.io/gsm.datasim/dev/reference/get_domain_registry.md)
  **\[experimental\]** : Domain Registry (draft)
- [`get_available_domains()`](https://gilead-public.github.io/gsm.datasim/dev/reference/get_available_domains.md)
  **\[experimental\]** : Get Available Domain Names
- [`get_domain_timeline()`](https://gilead-public.github.io/gsm.datasim/dev/reference/get_domain_timeline.md)
  : Get Domain Timeline Data

## Exporting

- [`export_study_data()`](https://gilead-public.github.io/gsm.datasim/dev/reference/export_study_data.md)
  : Export Complete Study Data to Disk
- [`export_multiple_studies()`](https://gilead-public.github.io/gsm.datasim/dev/reference/export_multiple_studies.md)
  : Export multiple longitudinal studies to disk

## Test data bundles

Build and read the shared gsm test data. See the Test data bundles
article.

- [`build_testdata_bundle()`](https://gilead-public.github.io/gsm.datasim/dev/reference/build_testdata_bundle.md)
  : Build the shared gsm test data bundle
- [`read_testdata_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/read_testdata_config.md)
  : Read and validate a test data bundle config
- [`read_testdata_snapshot()`](https://gilead-public.github.io/gsm.datasim/dev/reference/read_testdata_snapshot.md)
  : Read a test data bundle snapshot description
- [`read_testdata_object()`](https://gilead-public.github.io/gsm.datasim/dev/reference/read_testdata_object.md)
  : Read one object from a test data bundle
- [`use_gsm_datasim()`](https://gilead-public.github.io/gsm.datasim/dev/reference/use_gsm_datasim.md)
  : Use gsm.datasim as gsm.core's local test data builder

## ActionLog simulation

Simulate source-neutral ActionLog data for action-aware Site Risk Score
examples and tests.

- [`simulate_action_log()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log.md)
  : Simulate a frozen ActionLog extraction
- [`simulate_action_log_domains()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log_domains.md)
  : Simulate source-neutral Action Log input domains
- [`simulate_action_log_reviews()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log_reviews.md)
  : Simulate source-aligned review scenarios
- [`simulate_action_log_lookback_scenarios()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log_lookback_scenarios.md)
  : Simulate deterministic Action Log lookback scenarios
- [`simulate_risk_signal_work_items()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_risk_signal_work_items.md)
  : Simulate Azure DevOps risk signal work items
- [`project_action_log_domains()`](https://gilead-public.github.io/gsm.datasim/dev/reference/project_action_log_domains.md)
  : Project synthetic ADO work items into source-neutral Action Log
  domains

## AI skills

Install AI agent skills for working with gsm test data.

- [`Skill_AddDataset()`](https://gilead-public.github.io/gsm.datasim/dev/reference/Skill_AddDataset.md)
  **\[experimental\]** : Use an AI skill to add a dataset to the test
  data bundles
