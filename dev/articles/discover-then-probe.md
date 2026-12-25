# Discover spectral differences before testing candidate lines

Which scans differ? Where do their spectra differ? Only then ask whether
a particular line could explain the separation. This example borrows two
ideas from hyperspectral imaging. Compare directions in the full
spectral space, then map the result back to the original observations. A
sequence of LIBS positions can be explored this way even without spatial
coordinates.

## 1. Set aside the sample key

Our two simulated runs contain repeated passes, varying gain, baseline
drift and a narrow interference. Keep the acquisition structure and
exclude the leading reading in each scan. Hold back the material and
pass labels until the spectral analysis is complete.

``` r

library(libscanR)
x <- ls_simulate_scans(seed = 42)
key <- x$sample_info
x$sample_info <- key[c("sample_id", "series", "scan", "position", "included")]
with(x$sample_info, table(series, included))
#>        included
#> series  FALSE TRUE
#>   Run A     9  108
#>   Run B     9  108
```

The dataset retains every reading. We use **18 scan means** as the units
for exploration. Each is the arithmetic mean of 12 included positions,
computed before normalisation. Each multi-shot spectrum would first
contribute its own shot mean. Positions and repeat scans from one source
do not establish independent replication.

## 2. Explore the complete wavelength grid

``` r

fit <- ls_discover(x, unit = "scan", mode = "shape", k = 2:5)
ls_plot_discovery(fit, "scores")
```

![Three clusters projected onto two principal
components.](discover-then-probe_files/figure-html/scores-1.png)

Subtract each scan’s median and scale its vector to length one. This
removes constant offsets and positive multiplicative gain. Wavelength
drift, sloping backgrounds and interference can still dominate. Very
weak spectra can become noise directions. A constant spectrum has no
direction and causes a diagnostic error.

Average linkage uses angular distances across **all** channels. The two
centred principal components above only display the result. Inspect the
fraction of variance on each axis before interpreting overlap.

``` r

knitr::kable(fit$diagnostics, digits = 3)
```

|   k | silhouette | smallest |
|----:|-----------:|---------:|
|   2 |      0.664 |        6 |
|   3 |      0.681 |        6 |
|   4 |      0.520 |        3 |
|   5 |      0.374 |        2 |

``` r

ls_plot_discovery(fit, "silhouette")
```

![Mean silhouette of the four candidate
partitions.](discover-then-probe_files/figure-html/separation-1.png)

The three-group split has the highest mean silhouette here. The
two-group split is close. Silhouette compares within-group distances
with the nearest other group’s mean distance. Singletons receive zero.
Always inspect small groups, negative values and nearby alternatives.
The search has no one-group null model and can partition pure noise.

``` r

ls_plot_discovery(fit, "regions")
```

![Ranked contributions at 412 and 414 nm followed by weaker
channels.](discover-then-probe_files/figure-html/ranks-1.png)

``` r

knitr::kable(head(fit$regions, 4), digits = 4)
```

| rank | wavelength_nm | importance | variance_share |   eta2 |
|-----:|--------------:|-----------:|---------------:|-------:|
|    1 |       412.000 |     0.1131 |         0.1142 | 0.9902 |
|    2 |       414.000 |     0.0308 |         0.0313 | 0.9853 |
|    3 |       415.825 |     0.0044 |         0.0045 | 0.9781 |
|    4 |       410.175 |     0.0033 |         0.0037 | 0.9056 |

For each channel, `importance` is its between-group sum of squares
divided by the total centred sum of squares over the whole transformed
matrix. Summing `fit$channels$importance` gives the fraction explained
by the partition. The within-channel fraction `eta2` can be large even
for weak channels. The ranking selects separated local maxima with a
default minimum spacing of 0.3 nm. The display shows at most twelve
maxima. These features were selected using the same data as the
grouping.

``` r

ls_plot_discovery(fit, "spectra")
```

![Group mean shapes over the recorded interval show two prominent
features.](discover-then-probe_files/figure-html/centres-1.png)

## 3. Check how the representation changes the answer

Use the identical observations and grid with Euclidean distance on
untransformed input. This keeps brightness and offsets. For preprocessed
input, `raw` means the values supplied to this function.

``` r

raw <- ls_discover(x, unit = "scan", mode = "raw")
ls_plot_discovery(raw)
```

![The raw intensity comparison splits the same scans into more
groups.](discover-then-probe_files/figure-html/raw-1.png)

``` r

table(shape = fit$scores$cluster, intensity = raw$scores$cluster)
#>      intensity
#> shape 1 2 3 4 5
#>     1 3 3 0 0 0
#>     2 0 3 0 3 0
#>     3 0 0 3 0 3
```

This simulation gives five groups in raw mode. Group numbers are local
to each fit. The cross-tabulation compares memberships without assuming
that numbers correspond. To examine local variation, fit individual
positions separately and trace each one back to its scan.

``` r

positions <- ls_discover(x, unit = "spectrum")
stopifnot(identical(positions$assignments$sample_id, fit$assignments$sample_id))
table(scan_group = fit$assignments$cluster,
      position_group = positions$assignments$cluster)
#>           position_group
#> scan_group  1  2
#>          1 72  0
#>          2  0 72
#>          3  0 72
```

Full distances require quadratic memory in the number of units. For
large maps, decide on a meaningful unit or a documented sampling design
first. Avoid interpreting membership counts as independent sample sizes.

## 4. Compare full-spectrum views before opening the key

The first row shows PCA and metric multidimensional scaling (MDS) side
by side. PCA uses the first two principal axes of the discovery fit.
Metric MDS fits the spectral angles between all pairs of scan means.
Both views use the same scans and run without optional packages. To see
just this pair, use `ls_plot_embedding(ls_embed(fit, c("pca", "mds")))`.

The website shows all six views for both scan means and individual
positions. The second row pairs t-SNE with UMAP and the third pairs SONG
with SOREN. These four methods use all resolved principal axes. When
building locally, the example includes each available engine.

``` r

engines <- c(tsne = "Rtsne", umap = "uwot", song = "songR", soren = "sorenR")
available <- vapply(engines, requireNamespace, logical(1), quietly = TRUE)
methods <- c("pca", "mds", names(engines)[available])
map_height <- 1.3 + 3.4 * ceiling(length(methods) / 2)
```

``` r

maps <- ls_embed(fit, methods = methods, seed = 42)
ls_plot_embedding(maps, ncol = 2)
```

![PCA and metric MDS of 18 simulated scan means in the first row.
Optional projections keep the same
groups.](discover-then-probe_files/figure-html/projections-1.png)

Read one panel at a time. Colour follows the **original partition**
through every view. Position, orientation and absolute scale can change.
The numerator in the strip counts distinct coordinates. A ring marks
observations that share a position, as can happen with SONG prototypes.
Return to `maps$scores` for the identifiers at a shared coordinate.
Apparent islands alone do not support additional sample classes.

``` r

quality <- maps$diagnostics
knitr::kable(quality[c("method", "neighbors", "neighborhood_recall",
                       "distance_rho", "unique_positions")], digits = 3,
             col.names = c("View", "k", "Local overlap", "Distance rho", "Positions"))
```

| View  |   k | Local overlap | Distance rho | Positions |
|:------|----:|--------------:|-------------:|----------:|
| pca   |   5 |           1.0 |        0.978 |        18 |
| mds   |   5 |           1.0 |        0.992 |        18 |
| tsne  |   5 |           1.0 |        0.507 |        18 |
| umap  |   5 |           1.0 |        0.769 |        18 |
| song  |   5 |           0.9 |        0.727 |        15 |
| soren |   5 |           1.0 |        0.984 |        18 |

``` r

knitr::kable(quality[c("engine", "version", "settings")])
```

| engine   | version    | settings                                           |
|:---------|:-----------|:---------------------------------------------------|
| stats    | 4.6.2      | Centred PC1 and PC2                                |
| libscanR | 0.2.0.9000 | Metric SMACOF, max iterations 4000 tolerance 1e-08 |
| Rtsne    | 0.17       | Exact, perplexity 5                                |
| uwot     | 0.2.5      | Exact neighbours 6 including self, min_dist 0.1    |
| songR    | 1.0.0      | Native, k 3, prototype cap 18                      |
| sorenR   | 0.2.0      | Balanced axes, neighbours 5 prototypes 18          |

``` r

quality[quality$method == "mds", c("stress", "iterations", "converged")]
#> # A tibble: 1 × 3
#>   stress iterations converged
#>    <dbl>      <int> <lgl>    
#> 1 0.0456        251 TRUE
```

- **Local overlap** asks how many of a unit’s original neighbours remain
  among its k closest points in the projection. Equal distances at the
  cut-off share the remaining weight. A tie between several observations
  can reduce expected overlap even when two layouts agree.
- **Distance rho** compares the ordering of all pairwise distances using
  Spearman’s coefficient. A high local overlap can coexist with
  distorted distances between distant groups. Neither metric measures
  accuracy against the simulated levels.

Check convergence and stress before interpreting metric MDS. The
[repeated-scan
example](https://cttir.github.io/libscanR/dev/articles/scan-effects.md)
checks the fitted distances against all 153 original angles and compares
several starting points.

For the four optional methods, the shape inputs preserve chord
distances. The chord and spectral angle have identical neighbour
ordering. A common scale factor keeps the numeric range comparable
across spectra. SONG uses its native coordinates with optional
dispersion disabled. SOREN standardises its input columns internally.
Standardising individual principal component scores would give
low-variance directions the same weight as dominant directions. The
interface first pads the scores with zeros and rotates them with an
orthogonal Hadamard matrix. This leaves Euclidean distances unchanged
and makes the column variances equal. SOREN therefore applies one common
scale factor. All units enter its fit and transform. This demonstration
does not assess prediction or incremental updates.

### Compare repeat fits without aligning axes

Run again with a different seed. Correlating pairwise distances within
each method avoids arbitrary rotations or reflections of the panels.
Look for sensitivity before interpreting small subgroups. The seed
affects projection, while the original partition and candidate ranking
remain fixed.

``` r

repeat_maps <- ls_embed(fit, methods = methods, seed = 73)
pair_dist <- function(view, name) {
  take <- view$scores$method == name
  as.numeric(dist(view$scores[take, c("x", "y")]))
}
stability <- vapply(methods, function(m) {
  a <- pair_dist(maps, m)
  b <- pair_dist(repeat_maps, m)
  if (sd(a) == 0 || sd(b) == 0) return(NA_real_)
  cor(a, b, method = "spearman")
}, numeric(1))
round(stability, 3)
#>   pca   mds  tsne  umap  song soren 
#> 1.000 0.991 0.735 0.937 0.616 1.000
stopifnot(identical(maps$scores$cluster, repeat_maps$scores$cluster))
```

For the 216 included positions the same workflow reveals within-scan
variation. Every point below represents one acquisition. Changing the
unit can change the full-spectrum groups, so compare colours only within
a fit.

``` r

local_maps <- ls_embed(positions, methods = methods, seed = 42)
ls_plot_embedding(local_maps, ncol = 2)
```

![PCA and metric MDS of the same 216 simulated positions, followed by
any optional
projections.](discover-then-probe_files/figure-html/position-maps-1.png)

## 5. Open the sample key

``` r

one <- fit$assignments[!duplicated(fit$assignments$unit_id), ]
lookup <- key[match(one$sample_id, key$sample_id), ]
table(level = lookup$level, group = one$cluster)
#>         group
#> level    1 2 3
#>   Blank  6 0 0
#>   Check  0 6 0
#>   Strong 0 0 6
table(pass = lookup$pass, group = one$cluster)
#>     group
#> pass 1 2 3
#>    1 2 2 2
#>    2 2 2 2
#>    3 2 2 2
table(run = lookup$series, raw_group = raw$scores$cluster)
#>        raw_group
#> run     1 2 3 4 5
#>   Run A 3 3 3 0 0
#>   Run B 0 3 0 3 3

# Scrambling a held-out label cannot change this fit.
scrambled <- x
scrambled$sample_info$level <- rev(key$level)
again <- ls_discover(scrambled, unit = "scan")
stopifnot(identical(fit$assignments, again$assignments),
          identical(fit$regions, again$regions))
```

The three simulated levels separate in shape mode. In this example the
levels were acquired in a fixed order. Time and level are confounded. On
a new instrument, check dark measurements, carriers, series, acquisition
order and repeated passes before naming groups. Repeat the analysis on a
justified subset and report that selection separately.

## 6. Probe candidate lines with the partition fixed

The simulation has two fictional features at 412 and 414 nm. Add a quiet
window and a deliberately out-of-range target. None of these names
refers to a chemical element.

``` r

lines <- data.frame(
  element = c("Demo A", "Demo B", "Off peak", "Beyond grid"),
  wavelength_nm = c(412, 414, 413, 420)
)
p <- ls_probe_elements(x, fit, lines, half_width = 1, tolerance_nm = 0.05)
knitr::kable(p$lines[c("element", "status", "region_hit", "ambiguous")])
```

| element     | status        | region_hit | ambiguous |
|:------------|:--------------|:-----------|:----------|
| Demo A      | ok            | TRUE       | FALSE     |
| Demo B      | ok            | TRUE       | FALSE     |
| Off peak    | ok            | FALSE      | FALSE     |
| Beyond grid | outside_range | FALSE      | FALSE     |

A hit means a ranked maximum lies within tolerance of a supported
target. Every supported window receives a contrast, including quiet
windows. The closest ranked region can be distant. Read `region_hit`
before using its rank. An unsupported window has no contrast. Its value
is unknown.

``` r

ls_plot_elements(p)
```

![The two simulated peaks rise by group while the off-peak median stays
near zero.](discover-then-probe_files/figure-html/contrasts-1.png)

``` r

knitr::kable(p$summary[c("element", "cluster", "n", "median", "iqr")],
             digits = 2)
```

| element  | cluster |   n | median |  iqr |
|:---------|:--------|----:|-------:|-----:|
| Demo A   | 1       |  72 |   0.12 | 0.97 |
| Demo A   | 2       |  72 |   8.58 | 2.36 |
| Demo A   | 3       |  72 |  24.45 | 6.73 |
| Demo B   | 1       |  72 |  -0.09 | 1.59 |
| Demo B   | 2       |  72 |   3.63 | 1.76 |
| Demo B   | 3       |  72 |  10.05 | 3.61 |
| Off peak | 1       |  72 |   0.02 | 0.99 |
| Off peak | 2       |  72 |  -0.08 | 0.95 |
| Off peak | 3       |  72 |  -0.04 | 1.15 |

The calculation returns to the **input intensities** for each included
acquisition. At half-width one, average the centre and its two immediate
neighbours. Subtract the interpolated background from the two left and
two right channels at offsets three and four, using actual wavelengths.
Negative values remain visible. Points and bars summarise medians and
interquartile ranges across acquisitions. They are descriptive and
weight scans with more included positions more heavily. For a scan-level
summary, first aggregate the individual contrasts.

``` r

v <- p$values
v$unit <- fit$assignments$unit_id[match(v$sample_id, fit$assignments$sample_id)]
scan <- aggregate(contrast ~ unit + cluster + line_id, v, mean)
aggregate(contrast ~ cluster + line_id, scan, median)
#>   cluster line_id    contrast
#> 1       1       1  0.05808221
#> 2       2       1  8.34313330
#> 3       3       1 23.77927009
#> 4       1       2 -0.80343224
#> 5       2       2  3.08505865
#> 6       3       2  9.84211981
#> 7       1       3  0.05350002
#> 8       2       3  0.05723032
#> 9       3       3 -0.10951869
```

## 7. Challenge a match

Run B has an interfering feature near the second peak. Expand the
candidate list with a neighbouring line. Restrict the reported target
while retaining the neighbour for ambiguity checks.

``` r

near <- rbind(lines, data.frame(element = "Neighbour", wavelength_nm = 414.05))
check <- ls_probe_elements(x, fit, near, elements = "Demo B")
stopifnot(check$lines$ambiguous)
check$lines[c("element", "overlap", "ambiguous")]
#> # A tibble: 1 × 3
#>   element overlap ambiguous
#>   <chr>   <lgl>   <lgl>    
#> 1 Demo B  TRUE    TRUE
```

For real spectra, supply your own line table or a configured local
reference through
[`ls_element_db()`](https://cttir.github.io/libscanR/dev/reference/ls_element_db.md).
Record the wavelength medium, ionisation stage, line source and any
independently justified mapping to `observed_nm`. Keep competing lines
in the input table. A short list cannot flag unlisted interferences. Set
`max_gap_nm` from the grid and `tolerance_nm` from instrument knowledge.
Examine several independent lines, matched blanks and standards. A
wavelength match alone establishes neither identity nor concentration.
Independent data are needed for confirmation.

## In the explorer

Start
[`ls_run_app()`](https://cttir.github.io/libscanR/dev/reference/ls_run_app.md)
and choose **Explore repeated scans** under **Import**. In **Discovery**
choose **Scan mean** and **Discover clusters**. Compare the scores,
region ranking and candidate partitions. Choose the installed methods
and **Compare projections**. Use **Fictional scan lines** and **Probe
selected lines** for the second step. Changing a line setting preserves
the grouping. Changing the data or clustering settings requires a new
discovery run. The **Scans** tab helps locate the simulated interference
by position and pass.
