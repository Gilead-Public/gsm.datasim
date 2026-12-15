# Use one action ID scheme across stacked extractions

The simulator reuses the work item ID as `ActionID` when no signal in an
extraction has more than one action, and uses `ACT-<signal>-<index>`
otherwise. Stacked extractions can mix the schemes, so the same action
changes identity. This rewrites single-action IDs (and their URLs) to
`ACT-<signal>-1`, so
[`.freeze_action_log_lifecycle()`](https://gilead-public.github.io/gsm.datasim/dev/reference/dot-freeze_action_log_lifecycle.md)
can match them.

## Usage

``` r
.stabilize_action_ids(action_log)
```

## Arguments

- action_log:

  A stacked ActionLog data frame.

## Value

`action_log` with consistent `ActionID` and `ActionURL` values.
