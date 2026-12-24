# Read a LIBS heatmap from full spectra to candidate lines

When a stripe appears across several wavelengths, ask which scans
contributed to it. Could those scans share a measurement pass or a run?
We will keep one spectral tree throughout, open the sample key only
after fitting and compare the result with acquisition order. Every
signal in this example is simulated.

The data tables work with the core package. To render the figures,
install the optional graphics packages before rebuilding the vignette.

``` r

install.packages("BiocManager")
BiocManager::install(c("ComplexHeatmap", "circlize"))
```

## 1. Fit once before opening the key

``` r

library(libscanR)
x <- ls_simulate_scans(seed = 42)
key <- x$sample_info[c("sample_id", "series", "level", "pass")]
key$pass <- factor(key$pass)
x$sample_info <- x$sample_info[c("sample_id", "series", "scan",
                                 "position", "included")]
d <- ls_discover(x, unit = "scan", mode = "shape")
plain <- ls_heatmap_data(d)
head(plain$metadata)
#> # A tibble: 6 × 5
#>   sample_id unit_id     n cluster silhouette
#>   <chr>       <int> <int> <fct>        <dbl>
#> 1 scan_10        10    12 1            0.688
#> 2 scan_11        11    12 1            0.689
#> 3 scan_12        12    12 1            0.705
#> 4 scan_2          2    12 1            0.703
#> 5 scan_1          1    12 1            0.696
#> 6 scan_3          3    12 1            0.717
```

Each column represents a scan mean of twelve included readings. The
first reading at position zero remains excluded. Median subtraction and
L2 normalisation act on each mean before computing spectral angles.
Average linkage uses all channels. The same groups can also be inspected
with
[`ls_embed()`](https://cttir.github.io/libscanR/dev/reference/ls_embed.md)
in the projection tutorial.

``` r

ComplexHeatmap::draw(ls_plot_heatmap(plain, "distance"))
```

![A symmetric matrix of spectral angles in the fitted tree order. The
diagonal is zero.](complex-heatmaps_files/figure-html/pairwise-1.png)

The distance panel is symmetric. Each square compares two complete
scans. Light cells indicate similar shapes, dark cells larger angles in
radians. For `mode = "raw"` the panel shows Euclidean distances in input
intensity units. The silhouette track indicates whether a scan is close
to its assigned group compared with the next closest group. Inspect
small groups and low or negative silhouettes before interpreting a block
of colour.

## 2. Compare the tree with acquisition order

Join the annotations by acquisition ID. The key can contain excluded
readings and can be in any row order. A value that varies within a scan
cannot serve as a single scan label. For position-specific annotations,
repeat discovery with `unit = "spectrum"`.

``` r

acquired <- ls_heatmap_data(d, annotations = key, order = "acquisition")
ComplexHeatmap::draw(ls_plot_heatmap(acquired, "overview"))
```

![The overview in acquisition order shows a repeating level pattern
across the two runs.](complex-heatmaps_files/figure-html/overview-1.png)

Read down the overview for one scan and across it for one spectral band.
Bins contain neighbouring channels, with a separate bin boundary at each
grid jump larger than five times the median step. A wide wavelength gap
is left unfilled. No interpolation is applied. The overview averages
channels and can obscure narrow peaks. The discovery fit always uses the
original grid. Inspect `bins` for the inclusive channel limits and
widths.

``` r

annotated <- ls_heatmap_data(d, annotations = key[nrow(key):1, ])
stopifnot(identical(plain$regions, annotated$regions),
          identical(plain$distance, annotated$distance))
head(annotated$bins, 4)
#>   first last lower_nm upper_nm segment
#> 1     1    2  410.000  410.025       1
#> 2     3    4  410.050  410.075       1
#> 3     5    5  410.100  410.100       1
#> 4     6    7  410.125  410.150       1
```

## 3. Locate the strongest channels

``` r

ComplexHeatmap::draw(ls_plot_heatmap(annotated, "regions"))
```

![Ranked simulated channels with a dendrogram, group, silhouette, run,
level and pass.](complex-heatmaps_files/figure-html/regions-1.png)

The first two ranked wavelengths are near 412 and 414 nm. Bars measure
each channel’s contribution to the separation as a percentage of *total*
centred variation across the complete spectrum. Colours tell a different
story. Each row is centred at its mean and scaled by its sample standard
deviation. A weak channel can have colours as saturated as a strong one.
Constant rows appear at zero. The default ramp saturates at ±2.5
standard deviations. The numeric matrices always retain the original
values for their representation.

## 4. Add candidate lines under the same tree

``` r

targets <- data.frame(
  element = c("Demo A", "Demo B", "Off peak", "Beyond grid"),
  wavelength_nm = c(412, 414, 413, 420)
)
p <- ls_probe_elements(x, d, targets)
h <- ls_heatmap_data(d, p, annotations = key, n_regions = 8)
stopifnot(identical(h$metadata, annotated$metadata),
          identical(h$regions, annotated$regions[1:8, ]))
knitr::kable(h$lines[c("element", "status", "region_hit", "ambiguous")])
```

| element     | status        | region_hit | ambiguous |
|:------------|:--------------|:-----------|:----------|
| Demo A      | ok            | TRUE       | FALSE     |
| Demo B      | ok            | TRUE       | FALSE     |
| Off peak    | ok            | FALSE      | FALSE     |
| Beyond grid | outside_range | FALSE      | FALSE     |

``` r

ComplexHeatmap::draw(ls_plot_heatmap(h, "combined"))
```

![Ranked channels and three supported candidate windows share an
identical column
order.](complex-heatmaps_files/figure-html/combined-1.png)

Square brackets give the matched discovery rank within the tolerance. An
asterisk flags ambiguity. The off-peak window remains visible and the
unsupported target stays in the line table. Each candidate contrast
starts from the input intensities. It subtracts a local, linearly
interpolated background, then averages over included positions in the
scan. A blue cell is below the row mean and may still have a positive
contrast. Compare the signed values directly.

``` r

round(h$elements[, 1:4, drop = FALSE], 2)
#>   scan_10 scan_11 scan_12 scan_2
#> 1    0.08    0.02    0.04  -0.05
#> 2   -1.65   -1.46   -1.42  -0.18
#> 3   -0.23    0.03   -0.20   0.07
knitr::kable(h$metadata[1:4, c("sample_id", "series", "pass", "level")])
```

| sample_id | series | pass | level |
|:----------|:-------|:-----|:------|
| scan_10   | Run B  | 1    | Blank |
| scan_11   | Run B  | 2    | Blank |
| scan_12   | Run B  | 3    | Blank |
| scan_2    | Run A  | 2    | Blank |

Scan IDs in `metadata` name the aggregation units. The optional display
labels are keyed to those IDs. They never change the tree or the data.
Here we return to acquisition order and label each scan by run and scan
number. The deliberately quiet window illustrates how scaling can
emphasise noise.

``` r

ordered <- ls_heatmap_data(d, p, key, order = "acquisition")
labels <- setNames(paste(ordered$metadata$series, ordered$metadata$unit_id),
                   ordered$metadata$sample_id)
ComplexHeatmap::draw(ls_plot_heatmap(ordered, "elements", labels = labels))
```

![Line contrasts in acquisition order with the scan ID and run on the
horizontal axis.](complex-heatmaps_files/figure-html/lines-1.png)

## 5. Save or explore

The Shiny **Discovery** tab offers **Draw heatmap** after **Discover
clusters**. Use **Add sample annotations** to reveal available labels.
After **Probe selected lines**, supported targets enable combined and
line-only views. The PDF download reflects the selected view and order.

``` r

pdf("spectral-comparison.pdf", width = 12, height = 8)
ComplexHeatmap::draw(ls_plot_heatmap(h))
dev.off()
write.csv(h$elements, "signed-contrasts.csv")
write.csv(h$metadata, "column-key.csv", row.names = FALSE)
```

The same observations determine both the partition and the channel
ranking. Real data require matched controls and independent replication.
A visual match to a reference wavelength alone cannot identify an
element.
