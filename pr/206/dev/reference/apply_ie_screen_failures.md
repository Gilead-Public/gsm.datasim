# Give I/E screen failures a violated criterion in `Raw_IE`

raw+ leaves `sfreas` blank when a participant fails screening on I/E
criteria, so the reason has to come from `Raw_IE`. For each screen
failure that
[`screen_failure_reason()`](https://gilead-public.github.io/gsm.datasim/dev/reference/screen_failure_reason.md)
buckets as `"I/E"` and that has no violated criterion yet, this appends
one row: a failed inclusion criterion (`ieorres = "No"`) for even
subject numbers and a met exclusion criterion (`ieorres = "Yes"`) for
odd ones. No RNG draws are made.

## Usage

``` r
apply_ie_screen_failures(ie, enroll)
```

## Arguments

- ie:

  A `Raw_IE` frame with `subjid`, `ietestcd` and `ieorres`, or `NULL`.

- enroll:

  The snapshot's `Raw_ENROLL` with `subjid` and `enrollyn`.

## Value

`ie` with appended rows, or unchanged when either frame lacks the needed
columns.
