# Build an annotated ComplexHeatmap from spectral discovery

Build an annotated ComplexHeatmap from spectral discovery

## Usage

``` r
ls_plot_heatmap(
  x,
  view = c("combined", "regions", "elements", "distance", "overview"),
  show_names = NULL,
  clip = 2.5,
  labels = NULL
)
```

## Arguments

- x:

  Data prepared by
  [`ls_heatmap_data()`](https://cttir.github.io/libscanR/dev/reference/ls_heatmap_data.md).

- view:

  Choose the ranked regions with any supported element lines below them,
  only the ranked channels, only candidate line contrasts, pairwise
  full-spectrum distances, or a gap-aware overview of all bins.

- show_names:

  Show column IDs. The default displays at most 40 units.

- clip:

  Positive symmetric limit for the row z-score colour scale. This
  affects display only. Distances retain their original units.

- labels:

  Optional named character vector of display labels keyed by unit IDs
  from `x$metadata$sample_id`. Applied on both axes for distances.

## Value

An undrawn `Heatmap` or `HeatmapList`. Use
[`ComplexHeatmap::draw()`](https://rdrr.io/pkg/ComplexHeatmap/man/draw-dispatch.html)
to display it on a graphics device. Requires ComplexHeatmap and
circlize.

## Details

Each spectral row is centred and divided by its sample standard
deviation. Constant rows have zero display values. Warm colours indicate
values above that row's mean. They cannot establish the sign of a local
contrast. Region bars show each channel's share of total spectral
variation explained by the partition. Brackets give the nearest matched
rank from the full discovery result, even if the upper panel is
shortened. An asterisk marks ambiguous line assignments. Line numbers
are recorded channel wavelengths in nm. Unsupported targets remain in
`x$lines` and are absent from the plot.

The original full-spectrum tree controls column order in clustered
views. Acquisition order omits the tree. Distances use the same order on
both axes. The overview keeps detector blocks separate. Bin widths in nm
may differ and the plot does not interpolate over gaps.

## Examples

``` r
x <- ls_simulate_scans()
d <- ls_discover(x, unit = "scan")
h <- ls_heatmap_data(d, annotations = x$sample_info[c("sample_id", "series")])
ComplexHeatmap::draw(ls_plot_heatmap(h, "regions"))
```
