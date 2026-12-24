# Inspect signed channel values and repeated scan variation

Keep position-level observations visible before averaging. A high count
of equal minima may arise from rounding, truncation or a genuine flat
signal. This diagnostic never changes values or inclusion flags.

## Usage

``` r
ls_scan_qc(x, range_nm = NULL)

ls_plot_scan_spectra(x, group = "series", range_nm = NULL, max_gap_nm = NULL)

ls_plot_scan_trends(values)
```

## Arguments

- x:

  A single-shot dataset with scan metadata as in
  [`ls_read_scans()`](https://cttir.github.io/libscanR/dev/reference/ls_read_scans.md).

- range_nm:

  Two inclusive limits for the displayed or inspected region. The
  default uses all channels.

- group:

  A sample information column for grouping included spectra.

- max_gap_nm:

  Maximum step for joining adjacent channels with a line. By default,
  five times the median positive step of the complete grid. Check this
  heuristic for instruments with variable resolution.

- values:

  A table from
  [`ls_scan_bands()`](https://cttir.github.io/libscanR/dev/reference/ls_scan_bands.md).

## Value

`ls_scan_qc()` returns a row per acquisition, including excluded ones,
reporting channel count, signed range, mean, count of negative values
and count and fraction of channels at the exact minimum.
`ls_plot_scan_spectra()` plots medians and the central half of the
included readings by group. `ls_plot_scan_trends()` shows all included
positions, medians and interquartile ranges for each scan and band.
Plots are ggplot objects. Both spreads describe technical variation.

## Examples

``` r
d <- ls_simulate_scans()
head(ls_scan_qc(d, c(411.50, 411.75)))
#> # A tibble: 6 × 12
#>   sample_id series  scan position included channels minimum  maximum  mean
#>   <chr>     <chr>  <int>    <int> <lgl>       <int>   <dbl>    <dbl> <dbl>
#> 1 demo_001  Run A      1        0 FALSE          11   -2.71 -0.0453  -1.11
#> 2 demo_002  Run A      1        1 TRUE           11   -3.11 -0.458   -1.81
#> 3 demo_003  Run A      1        2 TRUE           11   -3.49  0.00129 -1.23
#> 4 demo_004  Run A      1        3 TRUE           11   -4.21  0.515   -1.78
#> 5 demo_005  Run A      1        4 TRUE           11   -3.04  0.407   -1.78
#> 6 demo_006  Run A      1        5 TRUE           11   -4.04  0.0630  -1.84
#> # ℹ 3 more variables: negative <dbl>, at_min <dbl>, fraction_at_min <dbl>
ls_plot_scan_spectra(d, "level")

bands <- list(A = c(411.5, 411.75, 411.9, 412.1, 412.25, 412.5))
ls_plot_scan_trends(ls_scan_bands(d, bands))
```
