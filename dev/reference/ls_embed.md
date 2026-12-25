# Compare unsupervised views of a full-spectrum discovery

Display the same observations with PCA, metric multidimensional scaling
(MDS), t-SNE, UMAP, SONG and SOREN. The original groups supply plot
colours only. These views never change the selected partition or the
channels passed to
[`ls_probe_elements()`](https://cttir.github.io/libscanR/dev/reference/ls_probe_elements.md).

## Usage

``` r
ls_embed(
  discovery,
  methods = c("pca", "tsne", "umap", "song", "soren"),
  seed = 42L,
  neighbors = NULL,
  mds_max_iter = 4000L,
  mds_tol = 1e-08
)
```

## Arguments

- discovery:

  A current result from
  [`ls_discover()`](https://cttir.github.io/libscanR/dev/reference/ls_discover.md).

- methods:

  A nonempty vector of distinct names from `"pca"`, `"tsne"`, `"umap"`,
  `"song"`, `"soren"` and `"mds"`. The default runs the first five for
  backwards compatibility. PCA and MDS use base R. Other views require
  Rtsne, uwot, songR and sorenR respectively. An unavailable requested
  engine raises an error.

- seed:

  Nonnegative integer seed, reset separately for each method.

- neighbors:

  Number of neighbours to compare when evaluating each view. Defaults to
  the smaller of five and one third of the unit count rounded down. This
  does not control any fitting algorithm.

- mds_max_iter:

  Positive integer limit on SMACOF updates for MDS.

- mds_tol:

  Positive tolerance for the decrease in squared stress relative to the
  sum of squared target distances.

## Value

A list with `scores` (one row per unit and method), `diagnostics`
(overlap of local neighbourhoods, global rank correlation of distances,
trustworthiness, continuity, MDS fit diagnostics, number of unique
coordinates, engine, version and settings), `seed`, `mode` and `unit`.
Coordinate units and orientations vary across methods.

## Details

Metric MDS uses the discovery distances directly, including angular
distances in shape mode. A single random start is followed by iterative
stress majorisation (SMACOF) with equal weights on all distinct pairs.
Fitted coordinates are returned in the original distance units. The
reported `stress` is the root sum of squared residuals divided by the
root sum of squared target distances. Smaller values indicate closer
agreement. Check `iterations` and `converged` before using a solution.
These three fields are missing for the other methods. A converged
solution may be a local minimum. Compare several seeds.

PCA reuses the first two scores. The remaining four methods use all
numerically resolved principal axes with one global rescaling. This
preserves relative Euclidean distances for raw input and chord distances
for unit vectors. Chords and angles have the same ordering. SOREN
receives an additional orthogonal rotation with zero padding to equalise
column variances, so its internal standardisation acts as a single
multiplier. It fits all units without a calibration split and transforms
every observation. SONG uses its native prototype map with optional
dispersion disabled. Several units can share exactly the same position.

For each unit the k nearest neighbours are compared with those in the
original full-spectrum distances, excluding self. Ties at each cutoff
divide the remaining weight equally. The dot product of the two weight
vectors divided by k gives expected overlap under independent tie
breaking. `neighborhood_recall` averages this over units. `distance_rho`
is Spearman correlation over all distinct pairs, or `NA` for constant
distances. `trustworthiness` penalises neighbours introduced by the map
according to their original ranks. `continuity` penalises lost
neighbours according to their projected ranks. Both scores range from
zero to one and use expected rank penalties under independent tie
breaking. Both are `NA` when k is at least half the unit count. Ties can
reduce the scores even for unchanged distances. See also
[`ls_plot_shepard()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_shepard.md).

These measures do not establish group validity. All engines except PCA
and metric MDS require at least six units. Full distance comparisons
require quadratic memory.

## Examples

``` r
d <- ls_discover(ls_simulate_scans(), unit = "scan")
e <- ls_embed(d, methods = c("pca", "mds"), seed = 42)
e$diagnostics
#> # A tibble: 2 × 14
#>   method neighbors neighborhood_recall distance_rho unique_positions     n
#>   <chr>      <int>               <dbl>        <dbl>            <int> <int>
#> 1 pca            5                   1        0.978               18    18
#> 2 mds            5                   1        0.992               18    18
#> # ℹ 8 more variables: engine <chr>, version <chr>, settings <chr>,
#> #   trustworthiness <dbl>, continuity <dbl>, stress <dbl>, iterations <int>,
#> #   converged <lgl>
ls_plot_embedding(e)
```
