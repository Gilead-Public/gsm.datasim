# Freeze ActionLog lifecycle dates across extractions

When an ActionLog is stacked from one
[`simulate_action_log_reviews()`](https://gilead-public.github.io/gsm.datasim/dev/reference/simulate_action_log_reviews.md)
extraction per snapshot, each extraction stamps its own creation and
resolution dates. This keeps the first-observed `CreatedDate` per risk
signal and `ResolvedDate`, `ActionCreatedDate`, and `ActionResolvedDate`
per action (or per signal when it has no action), then recomputes
`RiskSignalAge` from those dates.

## Usage

``` r
.freeze_action_log_lifecycle(action_log)
```

## Arguments

- action_log:

  A stacked ActionLog data frame.

## Value

`action_log` with frozen lifecycle dates.
