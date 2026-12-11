# Find the root of the package repo

Find the root of the package repo

## Usage

``` r
GetPkgRoot(strPkgRoot, envCall = rlang::caller_env())
```

## Arguments

- strPkgRoot:

  (`length-1 character`) The path to a directory in the package. Will be
  expanded to the package root using
  [`pkgload::pkg_path()`](https://pkgload.r-lib.org/reference/packages.html).

- envCall:

  (`environment`) The environment to use for error reporting.

## Value

The path to the root of the package.
