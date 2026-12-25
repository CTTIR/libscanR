# Import repeated scans in acquisition order

Supply one single-shot file per position, in verified acquisition order
within each series. The first file in each series starts scan 1. Scan
numbers restart for each series. No ordering is inferred from filenames.
An incomplete scan is an error. Verify the file manifest independently,
as counts alone cannot detect a missing file replaced by an extra file.

## Usage

``` r
ls_read_scans(files, positions, series = "run", exclude = integer())
```

## Arguments

- files:

  Character vector of distinct paths accepted by
  [`ls_read_auto()`](https://cttir.github.io/libscanR/dev/reference/ls_read_auto.md).

- positions:

  Distinct integer labels in the order visited in one scan.

- series:

  One character label or one per file.

- exclude:

  Position labels to retain with `included = FALSE`.

## Value

A
[`ls_dataset()`](https://cttir.github.io/libscanR/dev/reference/ls_dataset.md)
with one row per file in `sample_info`. Sample IDs identify
acquisitions, not independent samples. They combine the series label and
the file stem. The original source ID remains in `source_id`.

## Examples

``` r
f <- replicate(2, tempfile(fileext = ".spa"))
for (p in f) writeLines(c("Wavelength 1-0", "400 -2", "401 5"), p)
ds <- ls_read_scans(f, positions = 0:1, exclude = 0)
ds$sample_info
#> # A tibble: 2 × 7
#>   sample_id             source_id        file     series  scan position included
#>   <chr>                 <chr>            <chr>    <chr>  <int>    <int> <lgl>   
#> 1 run__file18c520a0ead8 file18c520a0ead8 file18c… run        1        0 FALSE   
#> 2 run__file18c547291099 file18c547291099 file18c… run        1        1 TRUE    
unlink(f)
```
