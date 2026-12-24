# Align heatmap panels to one full-spectrum partition

Prepare unscaled matrices and a common column order. The order follows
the original average-linkage tree or the first appearance of each unit
in the input. No annotation or candidate line enters the fit.

## Usage

``` r
ls_heatmap_data(
  discovery,
  probe = NULL,
  annotations = NULL,
  order = c("cluster", "acquisition"),
  n_regions = 12L,
  n_bins = 160L
)
```

## Arguments

- discovery:

  A result of
  [`ls_discover()`](https://cttir.github.io/libscanR/dev/reference/ls_discover.md).

- probe:

  Optional result of
  [`ls_probe_elements()`](https://cttir.github.io/libscanR/dev/reference/ls_probe_elements.md)
  for the same fit.

- annotations:

  Optional data frame keyed by acquisition `sample_id`. Include one to
  four additional columns. IDs must be unique and cover all included
  acquisitions. Values must be constant within each scan when the fit
  uses scan means. Extra rows are ignored. Use numeric vectors for
  continuous data and factors for categories.

- order:

  Use the fitted `"cluster"` order or `"acquisition"` order.

- n_regions:

  Maximum number of previously ranked maxima to show.

- n_bins:

  Target number of contiguous channel bins for the overview. Bins split
  at detector gaps even if this increases their count.

## Value

A list with ordered `metadata`, unscaled `regions` (ranked channels),
`overview` (within-bin means), `elements` (signed contrasts or `NULL`),
and the original `distance` matrix in the same order. The first two
panels use the representation chosen in discovery. Each column is a
unit. Line contrasts use input intensities and are averaged over
included acquisitions per unit. `bins` records inclusive one-based
channel ranges, `ranking` the displayed regions and `lines` all targets
including unsupported lines. Use
[`ls_plot_heatmap()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_heatmap.md)
to draw.

## Examples

``` r
x <- ls_simulate_scans()
d <- ls_discover(x, unit = "scan")
h <- ls_heatmap_data(d, annotations = x$sample_info[c("sample_id", "series")])
head(h$metadata)
#> # A tibble: 6 × 6
#>   sample_id unit_id     n cluster silhouette series
#>   <chr>       <int> <int> <fct>        <dbl> <chr> 
#> 1 scan_10        10    12 1            0.688 Run B 
#> 2 scan_11        11    12 1            0.689 Run B 
#> 3 scan_12        12    12 1            0.705 Run B 
#> 4 scan_2          2    12 1            0.703 Run A 
#> 5 scan_1          1    12 1            0.696 Run A 
#> 6 scan_3          3    12 1            0.717 Run A 
dim(h$regions)
#> [1] 12 18
```
