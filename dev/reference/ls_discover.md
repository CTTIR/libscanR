# Discover differences across complete spectra before choosing elements

Groups spectra without using sample classes, concentrations, reference
lines or wavelength windows. The first step is exploratory. Clustering
always partitions varying data, including noise. Inspect silhouettes,
cluster sizes, acquisition order and robustness to scaling before
interpreting any split. Use
[`ls_probe_elements()`](https://cttir.github.io/libscanR/dev/reference/ls_probe_elements.md)
as a separate step.

## Usage

``` r
ls_discover(
  x,
  k = 2:5,
  mode = c("shape", "raw"),
  unit = c("spectrum", "scan"),
  n_regions = 12L,
  separation_nm = 0.3,
  baseline = c("none", "median", "asls")
)
```

## Arguments

- x:

  A
  [`ls_dataset()`](https://cttir.github.io/libscanR/dev/reference/ls_dataset.md).
  Each spectrum contributes its shot mean. A logical `included` column,
  if present, excludes FALSE rows from both steps. All retained spectra
  need the same preprocessing history.

- k:

  Candidate numbers of groups, integers of at least two. Only cuts below
  the number of units and above the distance noise floor are evaluated.
  The highest mean silhouette wins, ties favour fewer groups.

- mode:

  Use `"shape"` for median subtraction and L2 normalisation within each
  unit followed by angular distance in radians. Constant spectra have no
  direction. Use `"raw"` for Euclidean distances in input intensity
  units. Shape suppresses additive offsets and positive gain changes,
  but cannot remove all measurement effects.

- unit:

  Use `"spectrum"` for individual readings. With `"scan"`, average
  included positions within each (series, scan) before any
  transformation. Only acquisition keys and the inclusion flag are read
  from the sample table. Each unit contributes equally to fitting.

- n_regions:

  Maximum number of separated local maxima to return.

- separation_nm:

  Minimum spacing between selected maxima in nm.

- baseline:

  Optional correction applied to each unit after aggregation, before
  shape normalisation or Euclidean comparison. The default leaves
  intensities unchanged. `"median"` subtracts a running median with
  radius 20 channels and reflected edges. `"asls"` uses asymmetric least
  squares with a curvature penalty on actual wavelengths, lambda 1e5,
  asymmetry 0.01 and up to ten iterations. Segments are processed
  independently. This setting does not change the input used for line
  contrasts.

## Value

A list with selected `k`, candidate `diagnostics`, `scores` per unit,
`assignments` per included acquisition, two PCA variance fractions,
distances, the fitted average-linkage `tree`, transformed cluster means,
a per-channel `channels` table and its ranked subset `regions`. The
`basis` holds centred scores along all numerically resolved axes for
[`ls_embed()`](https://cttir.github.io/libscanR/dev/reference/ls_embed.md).
The input is retained for alignment checks. Sample IDs in scan scores
refer to scan units.

## Details

Average-linkage clustering uses full distances. PCA is a centred
two-dimensional display, with a zero second axis for rank-one data.
Silhouette is (b - a) / max(a, b) for mean within-group distance a and
smallest mean distance to any other group b. Singletons score zero. The
algorithm requires quadratic storage in the number of units.

Channel importance is the between-group sum of squares for that channel
divided by the total centred sum of squares across all channels. Its sum
is the fraction explained by the selected partition. The within-channel
fraction is `eta2`. Maxima can reflect continuum or artefacts as well as
emission features. The ranking is descriptive, computed on the same
observations as the groups, with no p-values. A step larger than five
times the median grid spacing breaks a region. No resampling or
interpolation of the wavelength axis is performed.

## Examples

``` r
x <- ls_simulate_scans()
d <- ls_discover(x, unit = "scan")
d$diagnostics
#> # A tibble: 4 × 3
#>       k silhouette smallest
#>   <int>      <dbl>    <int>
#> 1     2      0.664        6
#> 2     3      0.681        6
#> 3     4      0.520        3
#> 4     5      0.374        2
head(d$regions)
#> # A tibble: 6 × 5
#>    rank wavelength_nm importance variance_share  eta2
#>   <int>         <dbl>      <dbl>          <dbl> <dbl>
#> 1     1          412     0.113          0.114   0.990
#> 2     2          414     0.0308         0.0313  0.985
#> 3     3          416.    0.00436        0.00446 0.978
#> 4     4          410.    0.00334        0.00369 0.906
#> 5     5          415.    0.00305        0.00326 0.935
#> 6     6          411.    0.00253        0.00271 0.933
ls_plot_discovery(d)
```
