# Compute, summarise and display scan contrasts

Each band is the mean of the recorded channels inside its inclusive
wavelength limits. Subtract the average of the two flank means, giving
each flank equal weight even if the windows contain different numbers of
channels. This is a signed contrast in the original intensity units.
There is no interpolation, wavelength weighting, line identification or
clipping. Check instrument gaps and alignment before defining windows.

## Usage

``` r
ls_scan_bands(x, bands, max_gap_nm = NULL)

ls_scan_summary(values)

ls_plot_scans(values)
```

## Arguments

- x:

  A
  [`ls_read_scans()`](https://cttir.github.io/libscanR/dev/reference/ls_read_scans.md)
  dataset with one shot per file.

- bands:

  Named list of numeric vectors. Each has six increasing endpoints in nm
  giving the left background, signal and right background intervals in
  that order. Equal limits within a pair select one channel.

- max_gap_nm:

  Optional positive maximum permitted step in nm between successive
  recorded wavelengths from the first left-flank channel to the last
  right-flank channel, including the spaces between windows. Choose it
  from the instrument grid. With the default `NULL` only coverage of
  each window and the overall recorded range are checked.

- values:

  A table returned by `ls_scan_bands()`, optionally filtered.

## Value

`ls_scan_bands()` returns one row per acquisition and band, including
the means, channel counts, background and signed `contrast`.
`ls_scan_summary()` reports the number, mean, standard deviation, median
and interquartile range of included positions in each scan and band.
These describe technical variation. `ls_plot_scans()` returns a ggplot
with excluded positions in grey and a common scale across panels.

## Examples

``` r
files <- replicate(3, tempfile(fileext = ".spa"))
for (i in seq_along(files)) {
  writeLines(c("Wavelength 1-0", "400 -1", paste(401, i), "402 1"), files[i])
}
x <- ls_read_scans(files, 0:2, exclude = 0)
y <- ls_scan_bands(x, list(peak = c(400, 400, 401, 401, 402, 402)))
ls_scan_summary(y)
#> # A tibble: 1 × 9
#>   series  scan band      n excluded  mean    sd median   iqr
#>   <chr>  <int> <chr> <int>    <int> <dbl> <dbl>  <dbl> <dbl>
#> 1 run        1 peak      2        1   2.5 0.707    2.5   0.5
ls_plot_scans(y)

unlink(files)
```
