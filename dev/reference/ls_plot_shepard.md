# Inspect distortions of full-spectrum distances in projection maps

A Shepard diagram compares the distance between two units in the
discovery with their separation on the map. Each axis is divided by its
own maximum. Points on the diagonal indicate proportional distances. A
collapsed map is shown at zero. Interpreting apparent clusters requires
checking both small and large distances. Axis rescaling cannot measure
absolute MDS stress, which is given in the embedding diagnostics.

## Usage

``` r
ls_plot_shepard(discovery, embedding, ncol = 2L, max_pairs = NULL)
```

## Arguments

- discovery:

  An unchanged result from
  [`ls_discover()`](https://cttir.github.io/libscanR/dev/reference/ls_discover.md).

- embedding:

  The corresponding result from
  [`ls_embed()`](https://cttir.github.io/libscanR/dev/reference/ls_embed.md).

- ncol:

  Number of panels per row.

- max_pairs:

  Optional positive integer limit on displayed pairs per panel. If
  needed, use equally spaced indices in the original distance vector.
  The same indices are used for every method. Normalisation and
  diagnostics use all pairs. The default `NULL` displays every pair.

## Value

A ggplot. Its data contain one row per displayed pair and method,
including the original unit indices `i` and `j` in discovery score
order.

## Examples

``` r
d <- ls_discover(ls_simulate_scans(), unit = "scan")
e <- ls_embed(d, c("pca", "mds"))
ls_plot_shepard(d, e)
```
