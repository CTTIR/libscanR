# From individual spectra to scan maps

A line scan records many positions on the same material. A repeat over
those positions can change the signal. This example keeps the sequence
visible and retains a leading reference reading in the export.

``` r

library(libscanR)
knitr::opts_chunk$set(fig.width = 7, fig.height = 3.1, dpi = 125)
```

## Establish the acquisition order

Create a fictional two-column ESAWIN export for three scans, each
starting at a reference position. Each file contains one shot. The
header records the channel code. Values below zero are valid after
background subtraction.

``` r

folder <- tempfile()
dir.create(folder)
files <- file.path(folder, sprintf("reading%03d.spa", 1:27))
wl <- seq(410, 414, by = 0.1)
for (i in seq_along(files)) {
  pos <- (i - 1) %% 9
  pass <- (i - 1) %/% 9 + 1
  peak <- if (pos == 0) 0 else (10 - abs(pos - 4)) / pass
  y <- -0.5 + 0.1 * cos(wl * i) + peak * exp(-((wl - 412) / 0.15)^2)
  writeLines(c("Wavelength 1-0-1-1", sprintf("%.1f\t%.5f", wl, y)), files[i])
}
x <- ls_read_scans(files, positions = 0:8, series = "Plate-A", exclude = 0)
stopifnot(x$n_spectra == 27, sum(x$sample_info$included) == 24)
head(x$sample_info)
```

    ## # A tibble: 6 × 7
    ##   sample_id           source_id  file           series   scan position included
    ##   <chr>               <chr>      <chr>          <chr>   <int>    <int> <lgl>   
    ## 1 Plate-A__reading001 reading001 reading001.spa Plate-A     1        0 FALSE   
    ## 2 Plate-A__reading002 reading002 reading002.spa Plate-A     1        1 TRUE    
    ## 3 Plate-A__reading003 reading003 reading003.spa Plate-A     1        2 TRUE    
    ## 4 Plate-A__reading004 reading004 reading004.spa Plate-A     1        3 TRUE    
    ## 5 Plate-A__reading005 reading005 reading005.spa Plate-A     1        4 TRUE    
    ## 6 Plate-A__reading006 reading006 reading006.spa Plate-A     1        5 TRUE

Supply paths in verified acquisition order. With multiple folders, pass
a vector of series labels in the same order as the file paths. A missing
file will usually cause an incomplete scan error. Count checks alone
cannot detect an extra file replacing a missing one or a time rollover.
Compare the path list with the acquisition log. The ASCII reader rejects
binary SPA and requires a shared, increasing wavelength axis for a
batch.

## Inspect the signed data

Keep the small design table separate from the long channel table. The
sample ID links each shot and wavelength back to its position.

``` r

long <- ls_tidy_spectra(x, c(411.5, 412.5))
head(long)
```

    ## # A tibble: 6 × 4
    ##   sample_id            shot wavelength_nm intensity
    ##   <chr>               <int>         <dbl>     <dbl>
    ## 1 Plate-A__reading001     1          412.    -0.600
    ## 2 Plate-A__reading001     1          412.    -0.600
    ## 3 Plate-A__reading001     1          412.    -0.599
    ## 4 Plate-A__reading001     1          412.    -0.597
    ## 5 Plate-A__reading001     1          412.    -0.594
    ## 6 Plate-A__reading001     1          412     -0.590

``` r

stopifnot(nrow(long) == 27 * 11)
```

## Compare scans

Here the two flanks estimate a local background. Both flanks have equal
weight, even on a non-uniform grid. Each interval includes its
endpoints. The line in this example is fictional. Select real bands
independently using the instrument calibration and suitable reference
material.

``` r

windows <- list("Model peak" = c(410.6, 411.2, 411.8, 412.2, 412.8, 413.4))
values <- ls_scan_bands(x, windows)
ls_scan_summary(values)
```

    ## # A tibble: 3 × 9
    ##   series   scan band           n excluded  mean    sd median   iqr
    ##   <chr>   <int> <chr>      <int>    <int> <dbl> <dbl>  <dbl> <dbl>
    ## 1 Plate-A     1 Model peak     8        1  4.20 0.678   4.20 0.966
    ## 2 Plate-A     2 Model peak     8        1  2.10 0.339   2.10 0.535
    ## 3 Plate-A     3 Model peak     8        1  1.40 0.228   1.39 0.347

``` r

ls_plot_scans(values)
```

![Three rows show a central maximum that fades on later passes. The
leading column is excluded.](repeated-scans_files/figure-html/map-1.png)

The position spread measures variation along the scan. Use independent
specimen identifiers for biological or material-level inference. The
three passes revisit the same plate and the first pass has the highest
contrast.

``` r

write.csv(values, file.path(folder, "bands.csv"), row.names = FALSE)
write.csv(ls_scan_summary(values), file.path(folder, "summary.csv"), row.names = FALSE)
unlink(folder, recursive = TRUE)
```
