# Compare two text files, ignoring line endings

Compare two text files, ignoring line endings

## Usage

``` r
IsSameText(strPathA, strPathB)
```

## Arguments

- strPathA, strPathB:

  (`length-1 character`) Paths to the files.

## Value

`TRUE` if the files have the same text after converting CRLF line
endings to LF, otherwise `FALSE`.
