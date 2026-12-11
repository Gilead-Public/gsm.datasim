# Metric workflows the simulated data can run

Drops metric workflows whose spec declares an input that no mapping
produces and that isn't a `Mapped_*` domain, such as gsm.kri's
`srs0002`, which scores a persisted `Analysis_Summary` against a
`Reporting_ActionLog`. A missing `Mapped_*` input is kept so the run
still fails loudly on a simulation gap.

## Usage

``` r
.runnable_metric_workflows(metrics, mapped)
```

## Arguments

- metrics:

  Named list of metric workflows.

- mapped:

  Named list of mapped domains.

## Value

`metrics` without the workflows that can't run.
