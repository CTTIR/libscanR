# Decompose balanced repeated scans by source and pass

Apply analysis of variance simultaneous component analysis (ASCA) to
scan-level spectra after
[`ls_discover()`](https://cttir.github.io/libscanR/dev/reference/ls_discover.md).
Source and pass labels are supplied only here. They do not change
discovery or cluster membership.

## Usage

``` r
ls_scan_effects(discovery, source, pass)
```

## Arguments

- discovery:

  An unchanged
  [`ls_discover()`](https://cttir.github.io/libscanR/dev/reference/ls_discover.md)
  result with `unit = "scan"`.

- source, pass:

  Vectors of source and pass labels, one per scan in `discovery$scores`
  order. If named, names must match the scan sample IDs exactly in that
  order. Both factors require at least two observed levels and exactly
  one scan per source and pass combination. A source must identify the
  same unit across passes. Check labels within each scan.

## Value

A list including `design` in scan order, `shares` giving each effect's
share of total centred sum of squares, numerical rank and the first two
fractions within the effect, `scores` and `loadings` of those axes,
`residualized` (spectra minus pass means), `comparison` (separate PCA
scores before and after that subtraction), and `omissions` (shares after
leaving out one level at a time while retaining at least two levels per
factor). A constant subset has undefined shares (`NA`).

## Details

Each scan is weighted equally, regardless of the number of retained
positions. The analysis uses the same representation as discovery,
including any preprocessing. Omissions hold this representation fixed.
In the grand-mean-centred matrix the two main effects are the respective
group means repeated at each observation. The residual contains both the
interaction and measurement error, which are inseparable here. These
matrices are orthogonal for the complete balanced design. Shares
describe the Euclidean variation of the represented spectra, even if
discovery used angles for clustering. They do not establish causal
effects.

PCA is fitted separately to each effect. Its loading of largest absolute
magnitude on each axis is oriented positively. Missing axes have zero
scores and loadings. Within-effect fractions are undefined for a zero
effect. Removing pass means eliminates their contribution by
construction and can remove signal of interest. The remaining structure
can still reflect acquisition order. No significance tests are
performed.

## Examples

``` r
x <- ls_simulate_scans()
d <- ls_discover(x, unit = "scan")
first <- !duplicated(d$assignments$unit_id)
i <- match(d$assignments$sample_id[first], x$sample_info$sample_id)
m <- x$sample_info[i, ]
f <- ls_scan_effects(d, interaction(m$series, m$level), m$pass)
f$shares
#> # A tibble: 3 × 5
#>   effect    share  rank pc1_fraction pc2_fraction
#>   <chr>     <dbl> <int>        <dbl>        <dbl>
#> 1 source   0.957      5        0.949       0.0296
#> 2 pass     0.0133     2        0.790       0.210 
#> 3 residual 0.0293    10        0.252       0.178 
ls_plot_effects(f, "adjusted")
```
