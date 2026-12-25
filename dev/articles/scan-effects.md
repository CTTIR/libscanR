# Audit repeated LIBS scans from distances to line flanks

## What survives a change of pass?

A bright band may separate scans because a specimen differs, because the
instrument changed between passes, or both. This example starts with the
entire wavelength axis. It then uses a known repeated design to ask
where the variation sits. Only at the end do we inspect two fictional
lines. All observations are simulated. No reference database is needed.

``` r

library(libscanR)
x <- ls_simulate_scans(42)
d <- ls_discover(x, unit = "scan", mode = "shape")
table(x$sample_info$included)
#> 
#> FALSE  TRUE 
#>    18   216
table(d$assignments$unit_id)
#> 
#>  1  2  3  4  5  6  7  8  9 10 11 12 13 14 15 16 17 18 
#> 12 12 12 12 12 12 12 12 12 12 12 12 12 12 12 12 12 12
```

There are eighteen scan means. Each contains twelve retained positions.
The excluded leading reading in each scan stays in the source object.
The discovery fit uses the spectral shape, without level or pass labels.
A repeat at a different position still belongs to the same scan.

## Check the map against all distances

``` r

e <- ls_embed(d, methods = c("pca", "mds"), seed = 42)
ls_plot_embedding(e, ncol = 2)
```

![Two projections of the same eighteen scan means, coloured by the
original full-spectrum
groups.](scan-effects_files/figure-html/coordinates-1.png)

``` r

print(as.data.frame(e$diagnostics[, c("method", "neighborhood_recall",
   "distance_rho", "trustworthiness", "continuity", "stress", "converged")]),
   digits = 3)
#>   method neighborhood_recall distance_rho trustworthiness continuity stress
#> 1    pca                   1        0.978               1          1     NA
#> 2    mds                   1        0.992               1          1 0.0456
#>   converged
#> 1        NA
#> 2      TRUE
```

PCA projects onto directions of large variance. Metric multidimensional
scaling (MDS) iteratively fits the original dissimilarities in two
dimensions. Stress is the square root of the residual sum of squared
distances divided by the sum of squared target distances, with the ratio
taken inside the square root. Check convergence before reading a
solution. The PCA columns for MDS-specific diagnostics are empty by
design.

``` r

ls_plot_shepard(d, e)
```

![Shepard diagrams show how some near neighbours collapse in PCA despite
a strong overall
correlation.](scan-effects_files/figure-html/distances-1.png)

Each point represents one of 153 pairs. The axes are divided by their
own maxima for display. A point below the diagonal has a smaller
relative separation in the map. Both maps recover all five nearest
neighbours per scan in this example. The cloud at bottom left still
differs between methods. Trustworthiness penalises intrusions into the
neighbourhood, continuity penalises missing neighbours, and rank
correlation uses all pairs. These diagnostics quantify the map’s
fidelity to this fit.

``` r

starts <- lapply(c(42, 73, 101), function(seed) {
  z <- ls_embed(d, methods = "mds", seed = seed)$diagnostics
  data.frame(seed, z[c("stress", "iterations", "converged", "distance_rho")])
})
do.call(rbind, starts)
#>   seed     stress iterations converged distance_rho
#> 1   42 0.04559722        251      TRUE    0.9915899
#> 2   73 0.04450222        157      TRUE    0.9926253
#> 3  101 0.04408709        207      TRUE    0.9924008
```

Axes may reflect or rotate. Compare distances across starts. A larger
study can use `max_pairs` in the Shepard plot to reduce the number of
points drawn. This leaves the fitted diagnostics unchanged.

### Compare MDS implementations in R

Classical scaling uses an eigendecomposition. Fit the same spectral
angles and compare all pairwise distances. Negative eigenvalues can
occur because the angles need not be Euclidean. This example leaves them
uncorrected.

``` r

delta <- d$distances
classical <- stats::cmdscale(delta, k = 2L, eig = TRUE)
metric <- e$scores[e$scores$method == "mds", c("x", "y")]
fit_error <- function(x) sqrt(sum((stats::dist(x) - delta)^2) / sum(delta^2))
c(classical = fit_error(classical$points), metric = fit_error(metric))
#>  classical     metric 
#> 0.05981847 0.04559722
```

For an independent check, install the optional package
[smacof](https://CRAN.R-project.org/package=smacof). This example uses a
complete matrix with positive dissimilarities, equal pair weights and
the same random starting coordinates as
[`ls_embed()`](https://cttir.github.io/libscanR/dev/reference/ls_embed.md).
The ratio fit normalises the target distances to unit root mean square.
Restore the original units before comparing pairwise distances. An
arbitrary rotation or reflection then has no effect on the check.

``` r

n <- attr(delta, "Size")
start <- withr::with_seed(42, matrix(runif(2 * n, -0.5, 0.5), ncol = 2))
other <- smacof::mds(delta, type = "ratio", init = start,
                     itmax = 4000, eps = 1e-8)
other_dist <- stats::dist(other$conf) * sqrt(mean(delta^2))
max(abs(other_dist - stats::dist(metric)))
#> [1] 4.884981e-15
```

## Recover the design by key

The simulated source is the combination of run and level. Reusing the
level alone would merge the two runs. First check that every position
within a scan agrees about its source and pass. Match rows by sample ID
before selecting one label per unit.

``` r

design <- function(fit, info) {
  a <- fit$assignments
  stopifnot(!anyDuplicated(info$sample_id))
  i <- match(a$sample_id, info$sample_id)
  stopifnot(!anyNA(i))
  z <- info[i, c("series", "level", "pass")]
  stopifnot(!anyNA(z))
  key <- interaction(z$series, z$level, z$pass, drop = TRUE)
  stopifnot(all(vapply(split(key, a$unit_id),
                       function(g) length(unique(g)) == 1L, logical(1))))
  z[!duplicated(a$unit_id), ]
}
m <- design(d, x$sample_info)
source_id <- interaction(m$series, m$level, drop = TRUE)
table(source_id, m$pass)
#>               
#> source_id      1 2 3
#>   Run A.Blank  1 1 1
#>   Run B.Blank  1 1 1
#>   Run A.Check  1 1 1
#>   Run B.Check  1 1 1
#>   Run A.Strong 1 1 1
#>   Run B.Strong 1 1 1
f <- ls_scan_effects(d, source_id, m$pass)
print(as.data.frame(f$shares), digits = 3)
#>     effect  share rank pc1_fraction pc2_fraction
#> 1   source 0.9574    5        0.949       0.0296
#> 2     pass 0.0133    2        0.790       0.2096
#> 3 residual 0.0293   10        0.252       0.1777
stopifnot(abs(sum(f$shares$share) - 1) < 1e-10)
```

Each cell must contain one scan. When a cell is missing, choose a
scientifically defensible complete subset and refit discovery on that
subset, or use a model suited to an incomplete design. Filling the hole
with a group mean would manufacture information.

## Separate variation from repeatability

``` r

ls_plot_effects(f, "shares")
```

![About 96 percent of represented variation is between simulated
sources. Small circles show omission
sensitivity.](scan-effects_files/figure-html/shares-1.png)

``` r

head(f$omissions)
#> # A tibble: 6 × 5
#>   factor omitted      source    pass residual
#>   <chr>  <chr>         <dbl>   <dbl>    <dbl>
#> 1 source Run A.Blank   0.949 0.0209    0.0303
#> 2 source Run B.Blank   0.950 0.0201    0.0296
#> 3 source Run A.Check   0.967 0.00993   0.0233
#> 4 source Run B.Check   0.965 0.0109    0.0243
#> 5 source Run A.Strong  0.948 0.0162    0.0357
#> 6 source Run B.Strong  0.949 0.0159    0.0354
```

Analysis of variance simultaneous component analysis (ASCA) separates
the centred matrix into source means, pass means and a remainder. In
this balanced design their squared norms add to the total. The fractions
refer to Euclidean variation in the represented spectra, even when
clustering used angular distances. The source term here includes run
differences. The remainder mixes interaction and measurement error
because there is one observation per cell. The dots show what happens
when an entire source or pass is left out. They are sensitivity checks,
not confidence limits.

``` r

ls_plot_effects(f, "scores")
```

![Source trajectories by pass and the leading loading for each effect on
the wavelength axis.](scan-effects_files/figure-html/effects-1.png)

``` r

ls_plot_effects(f, "loadings")
```

![Source trajectories by pass and the leading loading for each effect on
the wavelength axis.](scan-effects_files/figure-html/effects-2.png)

Read a large loading together with its effect’s share. A striking
loading can belong to an effect that accounts for little of the total.
The axes are fitted separately, and the arbitrary sign of a component
carries no chemical interpretation.

``` r

ls_plot_effects(f, "adjusted")
```

![Principal component scores before and after the common pass means are
removed.](scan-effects_files/figure-html/adjusted-1.png)

Pass centring removes shared variation by construction. If an exposure
always coincides with a pass, it can also disappear during adjustment.
Keep the original fit and compare both views. The procedure supplies no
additional independent replicates.

## Vary the background without choosing a winner

``` r

sensitivity <- function(method) {
  fit <- ls_discover(x, unit = "scan", mode = "shape", baseline = method)
  info <- design(fit, x$sample_info)
  g <- ls_scan_effects(fit, interaction(info$series, info$level), info$pass)
  data.frame(baseline = method, effect = g$shares$effect,
             percent = round(100 * g$shares$share, 2))
}
do.call(rbind, lapply(c("none", "median", "asls"), sensitivity))
#>   baseline   effect percent
#> 1     none   source   95.74
#> 2     none     pass    1.33
#> 3     none residual    2.93
#> 4   median   source   66.59
#> 5   median     pass    5.76
#> 6   median residual   27.65
#> 7     asls   source   65.06
#> 8     asls     pass    5.95
#> 9     asls residual   28.99
```

The optional background step runs on each scan mean before the shape
transformation. The running median uses a radius of 20 channels where
possible. Its effective width in nanometres changes with sampling
density. Asymmetric least squares (AsLS) accounts for uneven channel
spacing. Both procedures treat detector segments separately. If a band
is wider than the running window, the median may remove much of it.
Report all pre-specified settings and compare them with the input
traces.

## Return to the recorded channels

``` r

ls_plot_scan_pair(d, 1, 7)
```

![Input scan means for a blank and a strong source, first across the
detector and then around the fictional peak at 412
nm.](scan-effects_files/figure-html/pair-1.png)

``` r

ls_plot_scan_pair(d, 1, 7, center_nm = 412, half_width = 1)
```

![Input scan means for a blank and a strong source, first across the
detector and then around the fictional peak at 412
nm.](scan-effects_files/figure-html/pair-2.png)

The dashed segment estimates the background from the two flanks. Here
the flanks themselves are on the shoulder of a broad feature. A signed
local contrast can therefore be much smaller than the height above the
distant background. Inspect neighbouring lines before interpreting the
number.

``` r

panel <- data.frame(element = c("Feature A", "Feature B", "Neighbour", "Outside"),
                    wavelength_nm = c(412, 414, 414.075, 420))
p <- ls_probe_elements(x, d, panel, half_width = 1, tolerance_nm = 0.05)
as.data.frame(p$lines[c("element", "status", "overlap", "flank_overlap",
                         "ambiguous")])
#>     element        status overlap flank_overlap ambiguous
#> 1 Feature A            ok   FALSE         FALSE     FALSE
#> 2 Feature B            ok   FALSE          TRUE      TRUE
#> 3 Neighbour            ok   FALSE          TRUE      TRUE
#> 4   Outside outside_range   FALSE         FALSE     FALSE
```

The third centre lies in a flank used by the second feature. A missing
window outside the detector is unknown. A near-zero contrast in a
supported window is a different observation. Probe values refer to the
input intensities, even when discovery used background correction. Line
identity, specificity and concentration require independent evidence.

## Explore the same scans in Shiny

Launch the explorer with
[`ls_run_app()`](https://cttir.github.io/libscanR/dev/reference/ls_run_app.md)
and use the simulated scans. In **Discovery**, work at scan level and
compare PCA and MDS. Inspect a pair of scans from the map, then
configure the effects panel with `level`, series and `pass`. Change the
background to repeat the comparison. The explorer invalidates results
tied to an earlier discovery fit.

For the other projection engines see [full-spectrum
discovery](https://cttir.github.io/libscanR/dev/articles/discover-then-probe.md).
For linked distances, profiles and signed contrasts see the [heatmap
guide](https://cttir.github.io/libscanR/dev/articles/complex-heatmaps.md).
