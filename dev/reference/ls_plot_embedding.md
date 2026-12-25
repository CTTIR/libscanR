# Plot comparable two-dimensional views of the same observations

Each panel uses a single scale for both axes. Coordinates are centred
and scaled to the display area independently for each method. The
original values are available in `embedding$scores`. Labels report the
number of distinct positions. Rings indicate coincident observations,
which can include members of different groups. No jitter is applied.

## Usage

``` r
ls_plot_embedding(embedding, ncol = 2L)
```

## Arguments

- embedding:

  A result from
  [`ls_embed()`](https://cttir.github.io/libscanR/dev/reference/ls_embed.md).

- ncol:

  Number of panels per row.

## Value

A ggplot with group colours inherited from full-spectrum discovery.

## Examples

``` r
d <- ls_discover(ls_simulate_scans(), unit = "scan")
e <- ls_embed(d, methods = c("pca", "mds"), seed = 42)
ls_plot_embedding(e, ncol = 2)
```
