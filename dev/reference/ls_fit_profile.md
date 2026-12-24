# Fit and reuse a local spectral reference profile

For each centre, remove a local polynomial by least squares on the
recorded wavelengths. Concatenate the residuals and take the difference
of their means in two disjoint sets of acquisitions as the template T.
For residual vector X, the signed amplitude is 100 times the dot product
of X and T divided by the squared length of T. Thus the mean difference
between fitting groups is 100 by construction. The background mean need
not be zero. Net scores subtract the fitted background mean.

## Usage

``` r
ls_fit_profile(
  x,
  reference,
  background,
  centres,
  half_width = 6L,
  degree = 1L,
  max_gap_nm = NULL
)

ls_score_profile(x, profile)

ls_plot_profile(profile)
```

## Arguments

- x:

  A
  [`ls_dataset()`](https://cttir.github.io/libscanR/dev/reference/ls_dataset.md)
  of single-shot acquisitions.

- reference, background:

  Non-empty character vectors of unique sample IDs in `x`. Excluded
  acquisitions cannot contribute to fitting.

- centres:

  Distinct channel wavelengths in nm, exactly on the grid.

- half_width:

  Number of channels on either side of each centre. The resulting
  windows must be complete and disjoint.

- degree:

  Degree of local polynomial, 0 to 2. At least one residual degree of
  freedom must remain in each window.

- max_gap_nm:

  Optional maximum adjacent channel spacing inside any window in nm. By
  default no spacing threshold is imposed.

- profile:

  A result from `ls_fit_profile()`.

## Value

`ls_fit_profile()` returns a list containing a template table, fitting
IDs, baseline settings, spectral contract and background score.
`ls_score_profile()` returns a tibble with the sample ID, raw projection
(`score`), background-centred projection (`net`), and cosine similarity
of X and T (`NA` for negligible residuals). All rows are returned,
including flagged acquisitions, in input order. The wavelength axis and
preprocessing history must match the fitting data. `ls_plot_profile()`
returns a ggplot of the profile in intensity units.

## Details

Use independent acquisitions to assess transfer. Check that the selected
centres, grid, instrument response and references are appropriate.
Scores reflect amplitude on a chosen scale. They cannot establish
chemical identity, concentration, specificity or a detection limit.
Acquisitions receive equal weight. Repeated positions are technical
observations. Choose reference IDs before inspecting the test scores.

## Examples

``` r
x <- ls_simulate_scans()
m <- x$sample_info
train <- m$included & m$series == "Run A"
fit <- ls_fit_profile(x, m$sample_id[train & m$level == "Strong"],
                      m$sample_id[train & m$level == "Blank"], c(412, 414))
ls_plot_profile(fit)

head(ls_score_profile(x[m$series == "Run B"], fit))
#> # A tibble: 6 × 4
#>   sample_id   score     net  cosine
#>   <chr>       <dbl>   <dbl>   <dbl>
#> 1 demo_118   0.400   0.527   0.0439
#> 2 demo_119   2.58    2.70    0.279 
#> 3 demo_120  -0.0963  0.0310 -0.0104
#> 4 demo_121  -3.27   -3.14   -0.359 
#> 5 demo_122  -2.41   -2.28   -0.275 
#> 6 demo_123   1.87    2.00    0.189 
```
