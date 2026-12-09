# Simulate the bundle's ActionLog

Builds `reportingActionLog` from the build's own site-level KRI results,
so it always describes the reporting data it ships with. Each snapshot
date is a frozen extraction:
[`simulate_action_log_reviews()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log_reviews.md)
sees only results up to that date. Extractions are stacked, their action
IDs made consistent with
[`.stabilize_action_ids()`](https://gilead-public.github.io/gsm.datasim/dev/reference/dot-stabilize_action_ids.md),
and their lifecycle dates frozen with
[`.freeze_action_log_lifecycle()`](https://gilead-public.github.io/gsm.datasim/dev/reference/dot-freeze_action_log_lifecycle.md).
Metric labels come from `reportingMetrics`; site labels
(`InvestigatorLastName`) and countries from `reportingGroups`.

## Usage

``` r
.bundle_action_log(reporting)
```

## Arguments

- reporting:

  Output of
  [`.split_reporting()`](https://gilead-public.github.io/gsm.datasim/dev/reference/dot-split_reporting.md);
  uses `reportingResults`, `reportingMetrics`, and `reportingGroups`.

## Value

An ActionLog data frame (zero rows when nothing is flagged).

## Details

RNG kinds are pinned (the simulator seeds itself with
[`set.seed()`](https://rdrr.io/r/base/Random.html)) and the caller's RNG
state is restored.
