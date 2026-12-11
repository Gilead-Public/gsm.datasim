# Normalize bundle config types

Coerces `snapshot_dates` to `Date` and `domains`/`extra_mappings`/
`raw_domains` to character (`extra_mappings` and `raw_domains` default
to empty).

## Usage

``` r
.normalize_config(config)
```

## Arguments

- config:

  A config list.

## Value

The normalized config.
