# Bucket a screen failure's reason from its subject ID

Buckets the numeric part of `subjid` without RNG draws, so a subject
keeps its reason across snapshots. Of 40 buckets, 20 are I/E failures
(`"I/E"`), 5 withdrew consent, 3 each lost to follow-up, outside of
visit window and adverse event, 2 each investigator's discretion and
other, and 2 are `NA` (reason not recorded).

## Usage

``` r
screen_failure_reason(subjid)
```

## Arguments

- subjid:

  Subject IDs.

## Value

A character vector of `"I/E"`, an `.sfreas_values` entry, or `NA`.
