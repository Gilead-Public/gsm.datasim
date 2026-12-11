# Get a column, or `NA`s when it's absent

Get a column, or `NA`s when it's absent

## Usage

``` r
.bundle_col(x, name)
```

## Arguments

- x:

  A data frame.

- name:

  Column name.

## Value

`x[[name]]`, or `NA` repeated `nrow(x)` times.
