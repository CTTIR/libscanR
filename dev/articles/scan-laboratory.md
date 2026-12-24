# A scan laboratory with known signals and hidden interference

A strong band can survive background subtraction and still tell the
wrong story. Here we can check, because we know what went into every
synthetic spectrum. We will follow a weak material through two runs,
find a local interference, and test whether a profile learned in one run
transfers to the other. All peaks, amplitudes and material labels are
fictional.

``` r

library(libscanR)
library(ggplot2)
knitr::opts_chunk$set(fig.width = 7.2, fig.height = 3.8, dpi = 125,
                      out.width = "100%", collapse = TRUE, comment = "#>")
x <- ls_simulate_scans(seed = 42)
m <- x$sample_info
palette3 <- c(Blank = "#576D82", Check = "#00766F", Strong = "#AD480F")
```

## Keep the design with the readings

Each run visits three materials in order. Within each material, three
successive scans revisit twelve positions. Position zero is a leading
reading. We retain it in the raw data so the order remains auditable. A
sample ID identifies a single acquisition. It would be a mistake to
count 216 included readings as 216 independent specimens.

``` r

stopifnot(!anyDuplicated(m$sample_id),
          !anyDuplicated(m[c("series", "scan", "position")]),
          identical(m$included, m$position != 0))
with(m, table(series, level, included))
#> , , included = FALSE
#> 
#>        level
#> series  Blank Check Strong
#>   Run A     3     3      3
#>   Run B     3     3      3
#> 
#> , , included = TRUE
#> 
#>        level
#> series  Blank Check Strong
#>   Run A    36    36     36
#>   Run B    36    36     36
channels <- ls_tidy_spectra(x, c(411.50, 412.50))
stopifnot(nrow(channels) == nrow(m) * 41)
head(channels, 3)
#> # A tibble: 3 × 4
#>   sample_id  shot wavelength_nm intensity
#>   <chr>     <int>         <dbl>     <dbl>
#> 1 demo_001      1          412.   -1.58  
#> 2 demo_001      1          412.   -1.06  
#> 3 demo_001      1          412.   -0.0453
```

For an instrument export, prepare the acquisition manifest before
importing files. The article *From individual spectra to scan maps*
builds a small ESAWIN example. Assign a material to each scan using the
design log. A filename sort can conceal gaps or a reset of the
instrument clock.

``` r

ls_plot_scan_spectra(x, group = "level") +
  labs(title = "The continuum rises across both peaks")
```

![Three panels show a rising continuum, a peak at 412 nm and a smaller
peak at 414 nm. The blank contains background
variation.](scan-laboratory_files/figure-html/traces-1.png)

The shaded bands contain the middle half of all included observations at
each wavelength. The pooled plot hides the difference between runs. In
particular, the median can hide interference limited to three positions.

## Test the background window

For this simulation we know that the step is 0.025 nm. We allow for
floating-point rounding and ask the band calculation to reject a step
larger than that. Real limits depend on the instrument. A missing
interval should lead to a review of the window and the grid.

``` r

q <- ls_scan_qc(x, c(411.50, 411.75))
stopifnot(identical(q$sample_id, m$sample_id))
flat <- q$fraction_at_min == 1
table(inserted = m$floor_added, flagged = flat)
#>         flagged
#> inserted FALSE TRUE
#>    FALSE   225    0
#>    TRUE      0    9
sum(ls_scan_qc(x)$negative)
#> [1] 7489
```

Here the flag is unusually easy to verify. We deliberately set every
channel in that flank to its minimum on nine acquisitions. An equal
minimum can also result from rounding. We keep all nine in the primary
analysis and compare the results below.

``` r

ggplot(subset(q, included & series == "Run B"),
       aes(position, factor(scan), fill = fraction_at_min)) +
  geom_tile(colour = "white", linewidth = .4) +
  scale_fill_viridis_c(limits = c(0, 1), option = "C") +
  scale_y_discrete(limits = rev) + scale_x_continuous(breaks = 1:12) +
  labs(title = "Run B  /  Channels at the flank minimum",
       y = "Scan", x = "Position", fill = "Fraction") +
  theme_libs(11) + theme(panel.grid = element_blank())
```

![The flat lower tail is confined to positions five to seven in the
first pass of each material in Run
B.](scan-laboratory_files/figure-html/flank-1.png)

## Follow both peaks through every pass

Set the boundaries before comparing the runs. Each row has three
inclusive pairs of limits in nm, from the left flank to the signal and
then the right flank. The mean of the two flank means gets subtracted
from the signal mean. This gives both flanks equal weight.

``` r

first <- c(411.50, 411.75, 411.90, 412.10, 412.25, 412.50)
bands <- list("412 nm" = first, "414 nm" = first + 2)
v <- ls_scan_bands(x, bands, max_gap_nm = 0.025)
unique(v[c("band", "n_left", "n_signal", "n_right")])
#> # A tibble: 2 × 4
#>   band   n_left n_signal n_right
#>   <chr>   <int>    <int>   <int>
#> 1 412 nm     11        9      11
#> 2 414 nm     11        9      11
s <- ls_scan_summary(v)
stopifnot(nrow(s) == 36, all(s$n == 12), all(s$excluded == 1))
```

``` r

ls_plot_scans(v) + labs(title = "A second feature appears in Run B")
```

![Four signed maps with grey leading readings. Run B has higher
contrasts near 414 nm at positions eight through ten, including on the
blank.](scan-laboratory_files/figure-html/maps-1.png)

Read across scans 1 to 3, the blank. Positions 8 to 10 in Run B have
extra contrast only around 414 nm. The common colour scale makes the
smaller second peak comparable between runs. The grey column documents
the exclusion. Its intensity has no bearing on the scale.

``` r

ls_plot_scan_trends(v) + labs(title = "The response fades on successive passes")
```

![Blue points trace variation among positions. The three successive
visits at the higher two levels have decreasing
medians.](scan-laboratory_files/figure-html/trends-1.png)

To assess the flat flank, first align the QC result by ID. Dropping
flagged rows changes the number and spatial composition of the readings
in each affected scan. Compare like scans, keeping both denominators.

``` r

sensitivity <- v
sensitivity$included <- v$included & !flat[match(v$sample_id, q$sample_id)]
alternate <- ls_scan_summary(sensitivity)
delta <- merge(s, alternate, by = c("series", "scan", "band"),
               suffixes = c("_all", "_filtered"))
affected <- subset(delta, n_all != n_filtered & band == "412 nm")
with(affected, data.frame(scan, n_all, n_filtered,
                          change = round(mean_filtered - mean_all, 2)))
#>   scan n_all n_filtered change
#> 1    1    12          9  -0.23
#> 2    4    12          9  -0.25
#> 3    7    12          9  -0.45
```

## Freeze the template before scoring Run B

Use only the strong material and blank from Run A. Fit a separate
straight line across each 21-channel region and remove it from each
reading. Taking the difference of the mean residuals yields a template.
These regions span 0.5 nm each. The two sets of channels remain
separate, even when their residuals are joined for the projection.

``` r

train <- m$series == "Run A" & m$included
ref <- m$sample_id[train & m$level == "Strong"]
blank <- m$sample_id[train & m$level == "Blank"]
fit <- ls_fit_profile(x, ref, blank, c(412, 414),
                      half_width = 10, max_gap_nm = 0.025)
ls_plot_profile(fit) + labs(title = "What the template retains")
```

![Two residual peaks centred at 412 and 414 nm share the same vertical
scale. Negative side lobes follow from the local baseline
removal.](scan-laboratory_files/figure-html/template-1.png)

For a residual vector X and template T the raw score is
`100 * sum(X * T) / sum(T^2)`. The net score subtracts the mean blank
score from Run A. By construction the mean fitting scores after centring
are 0 and 100. Only the new run tests transfer. The cosine asks a
different question about the similarity of shapes, irrespective of
amplitude.

``` r

test <- m$series == "Run B" & m$included
b <- ls_score_profile(x[test], fit)
stopifnot(identical(b$sample_id, m$sample_id[test]),
          !any(b$sample_id %in% c(ref, blank)))
b <- cbind(m[test, ], b[-1])
b$expected <- 100 * b$truth / 40
means <- aggregate(cbind(expected, net) ~ level, b, mean)
means$net <- round(means$net, 2)
means
#>    level expected   net
#> 1  Blank        0  1.09
#> 2  Check       35 36.08
#> 3 Strong      100 99.47
```

``` r

ggplot(b, aes(position, net, colour = level)) +
  geom_hline(yintercept = c(0, 35, 100), colour = "#A7B3BB", linetype = 2) +
  geom_line(linewidth = .55) + geom_point(size = 1.65) +
  scale_x_continuous(breaks = c(1, 4, 8, 12)) +
  facet_wrap(~pass, labeller = label_both) +
  scale_colour_manual(values = palette3) +
  labs(title = "Run B  /  Transfer differs by pass", x = "Position",
       y = "Net profile score", colour = "Material",
       caption = "Dashed lines show nominal amplitudes on the reference scale.") +
  theme_libs(11) + theme(legend.position = "bottom")
```

![Each pass is shown separately. The first visit is above the pooled
target, and the final one is below
it.](scan-laboratory_files/figure-html/transfer-1.png)

The nominal check level is 14 out of 40, or 35 points. The held-out mean
is 36.1. That agreement obscures the large pass effect. The simulated
gain drops from 1.20 to 0.84 and varies along the scan.

``` r

ggplot(subset(b, level != "Blank"),
       aes(net, cosine, shape = interference_added, colour = level)) +
  geom_point(size = 2.3, alpha = .85) +
  scale_colour_manual(values = palette3) +
  labs(title = "An amplitude can survive a shape mismatch",
       x = "Net profile score", y = "Cosine similarity",
       shape = "Interference added", colour = "Material") +
  theme_libs(11) + theme(legend.position = "bottom")
```

![Check readings with interference have lower cosine similarity even
when their amplitudes overlap other
readings.](scan-laboratory_files/figure-html/shape-1.png)

The interference adds a narrow peak at 414.075 nm. It alters the weak
material’s shape more strongly than the strong material’s shape. A high
cosine alone would be a poor rule for accepting a near-zero signal. We
excluded blanks from this plot only.

## Challenge the result with a different window

Refit on the same IDs and score exactly the same held-out acquisitions.
The difference for the affected positions shows how much the result
depends on the second peak. The known interference label is for
evaluation only. Selecting windows on the test outcome would compromise
that test.

``` r

single <- ls_fit_profile(x, ref, blank, 412, half_width = 10)
b$change <- b$net - ls_score_profile(x[test], single)$net
aggregate(change ~ level + interference_added, b, mean)
#>    level interference_added      change
#> 1  Blank              FALSE -0.02547571
#> 2  Check              FALSE -0.09817255
#> 3 Strong              FALSE  0.00286824
#> 4  Blank               TRUE  5.68901276
#> 5  Check               TRUE  6.08678986
#> 6 Strong               TRUE  6.05544175
```

## Audit a whole-spectrum model

PCA uses all recorded channels, including the moving background. Colour
the same scores by run and inspect the loadings. A direction shared by
most channels can encode brightness or an offset.

``` r

d <- x[m$included]
pca <- ls_pca(d, n_components = 3, scale = FALSE)
ls_plot_pca(pca, color_by = "series", ellipses = FALSE) +
  labs(title = "The run is visible in the raw spectra")
```

![The raw PCA separates the two runs along the first components, even
though each contains the same
materials.](scan-laboratory_files/figure-html/pca-1.png)

``` r

ls_plot_loadings(pca, pc = 1, n_top = 0)
```

![The first loading extends into regions between the two artificial
peaks.](scan-laboratory_files/figure-html/loading-1.png)

If the optional `pls` package is installed, hold out one whole run at a
time. All passes and positions of that run stay together. This avoids
testing on neighbouring positions from the same run used in fitting. The
classes describe fictional materials. The score counts predictions per
reading. Only two runs are available to assess transport. Both runs also
use the same material order, while the background increases with scan
number. Holding out a run cannot separate this order effect from
material.

``` r

if (requireNamespace("pls", quietly = TRUE)) {
  cv <- ls_plsda(d, "level", n_components = 2, validation_blocks = "series")
  stopifnot(sum(cv$confusion_matrix) == d$n_spectra)
  print(ls_plot_plsda(cv, type = "confusion"))
}
```

![The confusion matrix counts predictions from two held-out runs, with
substantial errors despite visible
peaks.](scan-laboratory_files/figure-html/blocks-1.png)

A model can struggle on new backgrounds even when a local profile gives
a useful amplitude. These examples answer different questions. Neither
performance measure supplies a detection limit or a validation against
independent reference assays.

## Explore and export

Launch the app locally. Under **Scans**, switch to **Run B**, select
**414 nm** and inspect the hover values at positions 8 to 10. Switch
back to **412 nm**. The download keeps the flagged positions and all six
window limits. The script below also regenerates the gallery as PNG
files. Its optional interactive surface connects the simulated positions
of Run B. The space between visits has no physical depth. Compare it
with the signed map for exact position comparisons.

``` r

ls_run_app(data = x)
gallery <- system.file("scripts", "scan-gallery.R", package = "libscanR")
source(gallery)
scan_gallery("scan-figures", interactive = TRUE)
```

Keep the design table, contrasts and fitted template together. A future
scoring run must use the same wavelengths and processing history. Record
instrument settings separately, since identical channel labels cannot
guarantee equivalent detector response.

``` r

folder <- tempfile("scan-example-")
dir.create(folder)
write.csv(m, file.path(folder, "design.csv"), row.names = FALSE)
write.csv(v, file.path(folder, "contrasts.csv"), row.names = FALSE)
saveRDS(list(bands = bands, max_gap_nm = 0.025, seed = 42, rng = RNGkind(),
             session = sessionInfo()), file.path(folder, "settings.rds"))
saveRDS(fit, file.path(folder, "template.rds"))
stopifnot(identical(ls_score_profile(x[test], readRDS(file.path(folder,
  "template.rds")))$net, b$net))
unlink(folder, recursive = TRUE)
```
