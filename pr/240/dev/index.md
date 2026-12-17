# gsm.datasim

## Overview

[gsm.datasim](https://github.com/Gilead-Public/gsm.datasim) generates
synthetic clinical trial data for testing and development of clinical
monitoring applications. It produces multi-snapshot longitudinal
datasets across a configurable set of clinical domains (SDTM-style and
custom) and can run configurable analytics and reporting pipelines on
the generated data via the
[`workr`](https://github.com/Gilead-Public/workr) workflow engine.

## Installation

You can install the latest release of gsm.datasim from
[GitHub](https://github.com/) with:

``` r

# install.packages("pak")
pak::pak("Gilead-Public/gsm.datasim@*release")
```

You can install the development version of gsm.datasim from
[GitHub](https://github.com/) with:

``` r

# install.packages("pak")
pak::pak("Gilead-Public/gsm.datasim")
```

## Quick Start

``` r

library(gsm.datasim)

# Generate a standard 6-month study with analytics + reporting
study <- quick_longitudinal_study(
  study_name       = "DEMO-001",
  participants     = 200,
  sites            = 15,
  months_duration  = 6,
  study_type       = "standard"
)

# Access raw data, analytics, and reporting results
names(study)          # $study_id, $config, $raw_data, $analytics, $reporting
names(study$raw_data) # one entry per snapshot date

# Inspect the first snapshot
snap <- get_snapshot_data(study, 1)
nrow(snap$Raw_SUBJ)
nrow(snap$Raw_AE)

# Track a domain across all snapshots
ae_counts <- sapply(get_domain_timeline(study, "AE"), nrow)
```

## Key Functions

### Study disposition test data

Raw snapshots include `drv_study_disposition`, `drv_last_contact_dt`,
`drv_withdrawn_dt`, `drv_death_dt`, `drv_ae_death_dt`, and `rbqm_flags`
on `Raw_SUBJ`, including participants who are not enrolled. These fields
are recomputed after source-domain generation on every snapshot.

The simulation follows the **draft** status and date-precedence rules in
[gsm.roadmap#61](https://github.com/Gilead-BioStats/gsm.roadmap/issues/61).
It does not settle the open metric-denominator or definition questions.
`drv_withdrawn_dt` is the provisional spelling used by the related
mapping; the upstream withdrawal-date contract still needs DWG
confirmation. Withdrawal and death dates come from the simulated
consent, death, and fatal AE records, not from Study Completion reasons
alone.

``` r

table(snap$Raw_SUBJ$drv_study_disposition, useNA = "ifany")
```

### Study generation

| Function | Description |
|----|----|
| [`quick_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/quick_longitudinal_study.md) | Single-call entry point: raw data + analytics + reporting |
| [`create_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_longitudinal_study.md) | Full control over domains, intervals, and pipelines |
| [`create_multiple_longitudinal_studies()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_multiple_longitudinal_studies.md) | Generate a portfolio of studies in one call |
| [`create_study_config()`](https://gilead-public.github.io/gsm.datasim/dev/reference/create_study_config.md) | Build a config object for low-level control |
| [`generate_study_data()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_study_data.md) | Generate raw data from a config object |

### Study access helpers

| Function | Description |
|----|----|
| [`get_snapshot_data()`](https://gilead-public.github.io/gsm.datasim/dev/reference/get_snapshot_data.md) | Extract data for a specific snapshot |
| [`get_domain_timeline()`](https://gilead-public.github.io/gsm.datasim/dev/reference/get_domain_timeline.md) | All snapshots for a single domain |
| [`get_available_domains()`](https://gilead-public.github.io/gsm.datasim/dev/reference/get_available_domains.md) | List all domains present in the study |
| [`summarize_longitudinal_study()`](https://gilead-public.github.io/gsm.datasim/dev/reference/summarize_longitudinal_study.md) | Print a study summary |

### Pipelines

| Function | Description |
|----|----|
| [`run_longitudinal_analytics()`](https://gilead-public.github.io/gsm.datasim/dev/reference/run_longitudinal_analytics.md) | Run (or re-run) the analytics pipeline (powered by `workr`) |
| [`run_longitudinal_reporting()`](https://gilead-public.github.io/gsm.datasim/dev/reference/run_longitudinal_reporting.md) | Run (or re-run) the reporting pipeline |
| [`generate_analytics_layers()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_analytics_layers.md) | Run analytics on already-generated raw data |
| [`generate_reporting_layers()`](https://gilead-public.github.io/gsm.datasim/dev/reference/generate_reporting_layers.md) | Run reporting on analytics results |

### ActionLog simulation

| Function | Description |
|----|----|
| [`simulate_risk_signal_work_items()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_risk_signal_work_items.md) | Create synthetic `grail.ado::GetWorkItems()`-compatible risk signals |
| [`project_action_log_domains()`](https://gilead-public.github.io/gsm.datasim/dev/reference/project_action_log_domains.md) | Project work items to source-neutral `AllRiskSignals` and `Actions` domains |
| [`simulate_action_log_domains()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log_domains.md) | Generate work items plus both source-neutral inbound domains |
| [`simulate_action_log()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log.md) | Build a final synthetic ActionLog from the projected domains |
| [`simulate_action_log_lookback_scenarios()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log_lookback_scenarios.md) | Generate deterministic three-snapshot histories for configurable lookback tests |

### Export

| Function | Description |
|----|----|
| [`export_study_data()`](https://gilead-public.github.io/gsm.datasim/dev/reference/export_study_data.md) | Write study to structured folder hierarchy (CSV or Parquet) |

### Local gsm test data

When you develop gsm packages locally (e.g. with
`devtools::load_all()`), gsm.core can build its test data
([`gsm.core::lSource`](https://gilead-public.github.io/gsm.core/reference/lSource.html),
etc.) from your local code instead of a published build. Register
gsm.datasim as the builder once:

``` r

gsm.datasim::use_gsm_datasim()            # ~/.Rprofile
gsm.datasim::use_gsm_datasim("project")   # ./.Rprofile
```

This adds
`options(gsm.testdata_builder = "gsm.datasim::build_testdata_bundle")`.
Restart R; gsm.core then builds the data once, caches it, and reuses it
in later sessions.

See the [Test data
bundles](https://gilead-public.github.io/gsm.datasim/articles/testdata-bundles.html)
article for how the shared test data is built and published, and how to
add a domain to it.

## Common Patterns

### Data generation only (no pipeline)

``` r

data_only <- create_longitudinal_study(
  study_id      = "DATA-001",
  participants  = 200,
  sites         = 15,
  snapshots     = 6,
  interval      = "1 month",
  domains       = c("AE", "LB", "VISIT", "QUERY"),
  run_analytics = FALSE,
  run_reporting = FALSE
)
```

### Increased outlier prevalence

``` r

study <- quick_longitudinal_study(
  study_name        = "DEMO-OUTLIER-HIGH",
  participants      = 200,
  sites             = 15,
  months_duration   = 6,
  outlier_intensity = 2.5   # default is 1
)
```

### Stepwise pipeline execution

``` r

# Step 1 — raw data
study <- create_longitudinal_study(
  study_id      = "STEP-001",
  participants  = 100,
  sites         = 10,
  snapshots     = 4,
  interval      = "1 month",
  domains       = c("AE", "LB", "VISIT"),
  run_analytics = FALSE,
  run_reporting = FALSE
)

# Step 2 — add analytics
study <- run_longitudinal_analytics(study)

# Step 3 — add reporting
study <- run_longitudinal_reporting(study)
```

### Low-level config API

``` r

config <- create_study_config(
  study_id          = "CUSTOM-001",
  participant_count = 300,
  site_count        = 20,
  analytics_package = "gsm.kri"
) |>
  set_temporal_config(start_date = "2023-01-01", snapshot_count = 12, snapshot_width = "months") |>
  add_dataset_config("Raw_AE",    enabled = TRUE) |>
  add_dataset_config("Raw_LB",    enabled = TRUE) |>
  add_dataset_config("Raw_VISIT", enabled = TRUE)

raw_data  <- generate_study_data(config)
analytics <- generate_analytics_layers(raw_data, config)
reporting <- generate_reporting_layers(analytics, config)
```

### Multiple studies

``` r

studies <- create_multiple_longitudinal_studies(
  study_names   = c("TRIAL-001", "TRIAL-002", "TRIAL-003"),
  participants  = 200,
  sites         = 12,
  snapshots     = 6,
  domains       = c("AE", "LB", "VISIT", "PD"),
  run_analytics = TRUE
)
```

### ActionLog histories

ActionLog simulation is self-contained: it does not connect to Azure
DevOps, require credentials, or install private packages. It generates
raw ADO-compatible work items, source-neutral `AllRiskSignals` and
`Actions` domains, and a final synthetic ActionLog for downstream
workflow tests. The AA integration repository separately checks these
schemas against the owning `grail.ado` and `grail` implementations.

``` r

kri_results <- data.frame(
  StudyID = "DEMO-001",
  SnapshotDate = as.Date(c("2026-01-01", "2026-02-01")),
  GroupLevel = "Site",
  GroupID = "1001",
  MetricID = "Analysis_kri0001",
  Flag = 1L
)

simulated <- simulate_action_log(
  kri_results,
  seed = 134,
  duplicate_probability = 0.1,
  include_intermediates = TRUE
)

names(simulated)
#> [1] "work_items" "all_risk_signals" "actions" "action_log"

lookback <- simulate_action_log_lookback_scenarios()
lookback$expectations
#>         Scenario GroupID Lookback1 Lookback2 Lookback3
#> 1     older-open    1001     FALSE     FALSE      TRUE
#> 2  recent-closed    1002     FALSE      TRUE      TRUE
#> 3   current-open    1003      TRUE      TRUE      TRUE
#> 4      no-action    1004     FALSE     FALSE     FALSE
#> 5 awaiting-triage    1005     FALSE     FALSE     FALSE
```

### Export

``` r

export_study_data(
  study      = study,
  output_dir = "./output",
  format     = "parquet",   # or "csv" (default) or "both"
  overwrite  = TRUE
)
```

## Examples

Full worked examples are in the Examples section of the website:

- `example_demo.html` — complete walkthrough of all major features
- `example_longitudinal.html` — longitudinal data generation patterns
- `example_domain_registry.html` — extending the Domain Registry

## Domain Registry

The Domain Registry is an extensible system for per-domain data
generation. Each entry defines how data should be generated for a single
`Raw_*` dataset — independently testable and overridable without
modifying core generation code.

``` r

registry <- get_domain_registry()
cat("Registry-backed domains:", paste(names(registry), collapse = ", "), "\n")
```

Domains not yet in the registry are handled by a legacy dispatcher and
can be migrated incrementally.
