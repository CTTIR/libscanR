# libscanR ![libscanR logo](reference/figures/logo-with-name.png)

Zenodo DOI reserved for the release: `10.5281/zenodo.21889942` (not yet
published).

Vendor-agnostic analysis and visualisation of **Laser-Induced Breakdown
Spectroscopy (LIBS)** data in R, with a focus on biomedical tissue
research. This is experimental research software. Synthetic examples and
heuristic tissue labels do not establish clinical performance.

## Features

- **Import**: Generic CSV/TSV/TXT, SciAps Z-series, Applied Spectra
  J200/Aurora, ESAWIN ASCII (.spa) and auto-detection.
- **Preprocessing**: SNIP/ALS baseline correction, five normalisation
  modes, Savitzky-Golay / Gaussian / moving-average / median smoothing,
  shot averaging with outlier removal, wavelength cropping, gate delay
  optimisation.
- **Peak analysis**: SNR+prominence peak detection; identification
  against a user-supplied local atomic reference. No NIST compilation is
  bundled. Missing transition rates and ambiguous candidates remain
  explicit; wavelength scores are not probabilities.
- **Calibration**: Univariate, internal-standard and PLS prediction with
  retained wavelength and processing contracts. The two-stage
  Saha-Boltzmann calculation requires explicit atomic data, partition
  functions, density and instrument response; it estimates relative
  elemental number fractions under stated assumptions.
- **Chemometrics**: PCA, PLS-DA, k-means / hierarchical clustering, SVM
  / Random-Forest classifiers.
- **Tissue analysis**: Exploratory rule-based tissue labels using
  elemental ratios; discriminating-line analysis with FDR correction.
- **Spatial mapping**: Single-element and multi-element 2-D maps from
  raster-scan datasets.
- **Visualisation**: Publication-ready ggplot2 plots; custom
  [`theme_libs()`](https://cttir.github.io/libscanR/dev/reference/theme_libs.md)
  and wavelength colour scale.
- **Shiny app**: Eight-tab interactive explorer
  ([`ls_run_app()`](https://cttir.github.io/libscanR/dev/reference/ls_run_app.md)).
- **Reproducible examples**:
  [`ls_example_data()`](https://cttir.github.io/libscanR/dev/reference/ls_example_data.md)
  provides synthetic tissue, calibration, and spatial datasets — no
  instrument data required.

## Installation

Use R 4.1 or newer. Install the source from GitHub, or use
`install_local(".")` from a checkout. Atomic-reference data are optional
and downloaded separately; the teaching examples below do not need them.

``` r

install.packages("remotes", repos = "https://cloud.r-project.org")
remotes::install_github("CTTIR/libscanR", upgrade = "never")

# Explorer and the optional PLS, SVM, forest and density-clustering methods:
install.packages(c("bslib", "plotly", "DT", "shinyWidgets", "pls", "e1071", "ranger", "dbscan"),
                 repos = "https://cloud.r-project.org")
```

The core requires R and the dependencies in `DESCRIPTION`. Compiling
dependencies from source may require the usual R build tools for your
platform. Browse the [vignettes for the development
version](https://cttir.github.io/libscanR/dev/articles/index.html). For
local copies install `knitr` and `rmarkdown`, then use
`remotes::install_local(".", build_vignettes = TRUE, upgrade = "never")`.
The complete-spectrum ZIP download also needs a ZIP utility on `PATH` or
configured with `R_ZIPCMD`, including on Windows. The other CSV exports
do not require it.

A CRAN release and the previously recorded Zenodo identifier were not
confirmed during the maintenance audit on 3 November 2026. No new CRAN
or archival release is claimed here.

## Discover spectral differences first

Start with the complete recorded grid. Compare spectral shape with
absolute intensity, inspect the strongest separating wavelengths and
check the scan order. Bring in candidate lines only after fitting. These
two examples are fictional peaks in the simulation. The third window
lies between them.

``` r

library(libscanR)
x <- ls_simulate_scans()
fit <- ls_discover(x, unit = "scan")
ls_plot_discovery(fit, "scores")
ls_plot_discovery(fit, "regions")

lines <- data.frame(element = c("Demo A", "Demo B", "Off peak"),
                    wavelength_nm = c(412, 414, 413))
probe <- ls_probe_elements(x, fit, lines)
ls_plot_elements(probe)
```

![Three groups of simulated scan means in the PCA
display](reference/figures/discovery-groups.png)![Contribution of each
leading channel to the
separation](reference/figures/discovery-ranking.png)![Signed contrasts
in the two simulated peaks and an off-peak
window](reference/figures/discovery-contrasts.png)

Open
[`vignette("discover-then-probe", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/discover-then-probe.md)
or try **Import → Explore repeated scans → Discovery** in
[`ls_run_app()`](https://cttir.github.io/libscanR/dev/reference/ls_run_app.md).
[Regenerate the
figures](https://github.com/CTTIR/libscanR/blob/main/inst/scripts/discovery-gallery.R).
Groups can reflect drift or background. Proximity to a reference
wavelength alone cannot identify an element.

### Compare PCA and metric MDS

Use the same 18 simulated scan means in both panels. PCA shows the two
directions of greatest variance. Metric multidimensional scaling (MDS)
fits the pairwise spectral angles in two dimensions. Both panels keep
the groups from the full spectra. Compare neighbours within each panel,
since the axes can rotate or reflect and the plots use separate scales.

``` r

library(libscanR)
x <- ls_simulate_scans(42)
d <- ls_discover(x, unit = "scan", mode = "shape")
e <- ls_embed(d, methods = c("pca", "mds"), seed = 42)
ls_plot_embedding(e, ncol = 2)
e$diagnostics[c("method", "distance_rho", "stress", "converged")]
```

![PCA and metric MDS of the same 18 simulated scan means, coloured by
full-spectrum group](reference/figures/effects-pca-mds.png)

PCA and metric MDS of the same 18 simulated scan means, coloured by
full-spectrum group

Both views run without optional engines. In Shiny, choose **Scan mean**,
run **Discover clusters**, select only **PCA** and **Metric MDS**, then
click **Compare projections**. The [scan
vignette](https://cttir.github.io/libscanR/dev/articles/scan-effects.html#check-the-map-against-all-distances)
checks the fit against the original distances.

### Compare individual positions across projections

Switch to the 216 retained positions to see variation within scans. The
first row pairs PCA with metric MDS. The next rows show t-SNE, UMAP,
SONG and SOREN. Colours follow the groups fitted to the individual
positions. Rings mark observations at shared coordinates.

``` r

# Optional engines for the complete comparison
install.packages(c("Rtsne", "uwot"))
remotes::install_github("CTTIR/songR", upgrade = "never")
remotes::install_github("CTTIR/sorenR", upgrade = "never")

positions <- ls_discover(x, unit = "spectrum")
methods <- c("pca", "mds", "tsne", "umap", "song", "soren")
views <- ls_embed(positions, methods = methods, seed = 42)
ls_plot_embedding(views, ncol = 2)
views$diagnostics
```

![Six full-spectrum views of the same 216 simulated
observations](reference/figures/discovery-maps.png)

Six full-spectrum views of the same 216 simulated observations

Compare neighbourhood overlap with the rank correlation of all pairwise
distances. Changing the projection seed or method keeps the original
groups and any probed lines in place.

### Check distances and repeated measurements

Return to the 18 scan means. Use a Shepard diagram to compare the
projected and original distances for each of the 153 pairs. For a
balanced series, separate differences between sources from changes
across passes. The built-in metric fit uses SMACOF. It requires no
additional package. The [implementation
comparison](https://cttir.github.io/libscanR/dev/articles/scan-effects.html#compare-mds-implementations-in-r)
includes classical MDS in
[`stats::cmdscale()`](https://rdrr.io/r/stats/cmdscale.html) and a
matched-start check with
[smacof](https://CRAN.R-project.org/package=smacof).

``` r

# Reuse the scan-level fit and projections above
ls_plot_shepard(d, e)
u <- d$assignments[!duplicated(d$assignments$unit_id), ]
m <- x$sample_info[match(u$sample_id, x$sample_info$sample_id), ]
f <- ls_scan_effects(d, interaction(m$series, m$level), m$pass)
ls_plot_effects(f, "shares")
ls_plot_scan_pair(d, 1, 7, center_nm = 412)
```

![Pairwise distances in the two simulated
projections](reference/figures/effects-shepard.png)![Source, pass and
residual variation in the simulated
scans](reference/figures/effects-shares.png)![Two input scans and their
local flanks around a fictional
peak](reference/figures/effects-pair.png)

The [worked
example](https://cttir.github.io/libscanR/dev/articles/scan-effects.html)
checks the source keys, three background settings and sensitivity to
omitting complete passes. [Recreate the
figures](https://github.com/CTTIR/libscanR/blob/main/inst/scripts/effects-gallery.R)
using simulated data.

### Inspect an annotated heatmap

Install the optional graphics dependencies with
`BiocManager::install(c("ComplexHeatmap", "circlize"))`. Carry the
original spectral tree into the display, then add sample annotations by
acquisition ID. The combined view aligns ranked channels and candidate
line contrasts.

``` r

key <- x$sample_info[c("sample_id", "series", "level", "pass")]
key$pass <- factor(key$pass)
heat <- ls_heatmap_data(fit, probe, key, n_regions = 8)
ComplexHeatmap::draw(ls_plot_heatmap(heat))
```

![Simulated spectra and local contrasts in matching
columns](reference/figures/heatmap-combined.png)

Simulated spectra and local contrasts in matching columns

Use `view = "distance"` for pairwise distances or `view = "overview"`
for the entire grid. Spectral rows use z-scores for display. Inspect
`heat$elements` for signed values. The [gallery
script](https://github.com/CTTIR/libscanR/blob/main/inst/scripts/heatmap-gallery.R)
and
[`vignette("complex-heatmaps", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/complex-heatmaps.md)
reproduce the examples.

## Repeated scans

[`vignette("repeated-scans", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/repeated-scans.md)
shows how to read an ordered file list, flag reference positions, tidy
the channels, calculate signed band contrasts and plot technical
variation.

### Scan laboratory

Open the simulated scan laboratory with
[`vignette("scan-laboratory", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/scan-laboratory.md).
The two runs contain the same three fictional materials. Only the second
has extra interference at positions 8 to 10 near 414 nm. Grey tiles
retain the leading positions excluded from the summaries.

![Signed contrasts in the two simulated runs for peaks at 412 and 414
nm.](reference/figures/scan-map.png)

Signed contrasts in the two simulated runs for peaks at 412 and 414 nm.

``` r

library(libscanR)
d <- ls_simulate_scans()
ls_plot_scan_spectra(d, "level")
m <- d$sample_info
k <- m$included & m$series == "Run A"
fit <- ls_fit_profile(d, m$sample_id[k & m$level == "Strong"],
                      m$sample_id[k & m$level == "Blank"],
                      c(412, 414), half_width = 10)
ls_plot_profile(fit)
test <- ls_score_profile(d[m$included & m$series == "Run B"], fit)
ls_run_app(data = d)
```

![Two local reference profiles after subtracting a straight line in each
window.](reference/figures/scan-template.png)

Two local reference profiles after subtracting a straight line in each
window.

The check material has a nominal amplitude of 35 on the fitted scale.
Pooling the visits hides the change in response across passes. The
variation here is technical. A score gives no chemical identification.

![Held-out net amplitudes decrease across three visits to the same
material.](reference/figures/scan-transfer.png)

Held-out net amplitudes decrease across three visits to the same
material.

To regenerate all eight figures, run
`source(system.file("scripts", "scan-gallery.R", package = "libscanR"))`
and call `scan_gallery("figures")`. With Plotly, htmlwidgets and Pandoc
available, `scan_gallery("figures", interactive = TRUE)` adds a
rotatable surface. In Shiny, choose **Explore repeated scans** under
**Import** and switch between the 412 and 414 nm windows under
**Scans**.

## Quick start

``` r

library(libscanR)

# Generate an explicitly fictional teaching spectrum
spec <- ls_simulate_spectrum(
  line_data = ls_demo_peaks(),
  elements = c(Ca = 5000, Na = 1000, Fe = 200),
  seed = 1
)

# Preprocess: baseline, smooth, normalise
spec_proc <- spec |>
  ls_baseline(method = "snip") |>
  ls_smooth(method = "moving_avg", window = 5) |>
  ls_normalize(method = "total")

# Detect and plot peaks without an atomic reference
peaks <- ls_find_peaks(spec_proc)
ls_plot_spectrum(spec_proc, show_peaks = TRUE)

# Export all shots and metadata for a later import
folder <- tempfile("libs-example-")
ls_export_spectra(ls_dataset(list(spec)), folder)
restored <- ls_read_dir(folder)

# Launch the interactive app (requires the optional explorer packages above)
ls_run_app(data = ls_example_data("tissue"))
```

## Optional atomic-reference setup

Basic import, preprocessing, calibration with an explicit numerical
line, chemometrics, mapping, the synthetic Saha example and teaching
datasets work without an atomic reference. Atomic identification,
element overlays and the default
[`ls_simulate_spectrum()`](https://cttir.github.io/libscanR/dev/reference/ls_simulate_spectrum.md)
require one. There is no automatic download or fallback to fictional
atomic values.

1.  Open the [NIST ASD Lines
    Form](https://physics.nist.gov/PhysRefData/ASD/lines_form.html) and
    review the provider’s terms. Enter the spectra needed for your
    experiment, for example **Ca I; Ca II**. Select **nm**, your
    wavelength range, **CSV** output, **eV** energies, **Aki in s^-1**,
    **Vacuum (all wavelengths)**, observed and Ritz wavelengths, **g**
    values and bibliographic references. Use **All** lines. Request at
    least two spectra so the CSV contains `element` and `sp_num`. Save
    the downloaded CSV and its actual query URL locally. Do not
    open/save it through a spreadsheet application before conversion.

2.  Save your CSV as `local-data/nist-download.csv`. Replace the date
    and URL with the actual retrieval date and NIST query URL. Git and
    source package builds ignore `local-data/`.

    ``` r

    library(libscanR)
    receipt <- ls_import_nist(
      input = "local-data/nist-download.csv",
      output = "local-data/atomic-lines.csv",
      retrieved_date = "YYYY-MM-DD",
      source_url = "PASTE_THE_ACTUAL_NIST_QUERY_URL"
    )
    receipt$rows
    ```

    The importer preserves all supplied rows, prefers Ritz wavelengths,
    retains source references and missing values, flags estimated upper
    energies, and writes a `.provenance.json` file with input/output
    SHA-256 hashes. It refuses unsupported units, ambiguous numeric
    fields, mixed wavelength media and existing output files. It does
    not download data or infer persistent-line designations. An air-only
    file keeps its medium and has no invented vacuum counterpart. Keep
    the original download with its receipt.

3.  Configure the resulting file in R. An explicit `path` overrides the
    option, which overrides `LIBSCANR_ELEMENT_DB`:

    ``` r

    options(libscanR.element_db = normalizePath("local-data/atomic-lines.csv"))
    reference <- ls_element_db(elements = "Ca")
    # Or use Sys.setenv(LIBSCANR_ELEMENT_DB = "/absolute/path/atomic-lines.csv")
    # Or inspect one file without changing the session:
    ls_element_db(path = "local-data/atomic-lines.csv", range_nm = NULL)
    id <- ls_identify_peaks(peaks, elements = "Ca")
    ```

The reader also accepts an RDS data frame with the documented schema; it
retains extra provenance fields. The helper does not certify reference
accuracy, licensing, LTE assumptions or instrument response. Do not mix
air and vacuum measurement axes. Statistical tissue discrimination
remains available without a reference, with
`annotation_status = "reference_unavailable"`; invalid configured files
raise an error. See the [NIST output
documentation](https://physics.nist.gov/PhysRefData/ASD/Html/lineshelp.html)
for units and atomic-data qualifications.

## Scientific inputs and migration

The old bundled atomic table is removed. User reference files must
explicitly state source and air/vacuum convention; missing rates are not
invented. Configure them using the steps above. Existing simulations
that relied on the old table must either configure a real reference or
explicitly select the fictional teaching input.
[`ls_example_data()`](https://cttir.github.io/libscanR/dev/reference/ls_example_data.md)
always uses fictional peaks with invented strengths; its
tissue/component labels are teaching labels, not biological ground
truth. Simulated spectra retain the source type and teaching peak table
in metadata.

Old calibration and classifier objects that lack an explicit feature
contract must be refitted. Tissue output now uses `score`, `score_type`
and `status` in place of the ambiguous `confidence` column; PLS-DA
predictions use `score` instead of a probability label. Keep the
training wavelength axis and processing sequence for new samples,
including any internal-standard line. Align mismatched axes
deliberately; the reader and dataset constructor do not silently relabel
channels.

For a complete, fictional two-stage LTE calculation:

``` r

source(system.file("examples", "saha-boltzmann-synthetic.R", package = "libscanR"))
result <- do.call(ls_saha_boltzmann, saha_synthetic_example())
result  # X = 0.7, Y = 0.3; temperature = 10000 K
attr(result, "assumptions")
```

These fractions cover only the supplied elements. The method does not
verify LTE, optical thinness, spectral resolution or matrix-independent
ablation. Use measured instrument response and independently justified
physical inputs for research data. Old results from the incomplete
Saha-Boltzmann implementation must be recalculated.

## Workflow vignettes

- [`vignette("scan-effects", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/scan-effects.md)
- [`vignette("complex-heatmaps", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/complex-heatmaps.md)
- [`vignette("discover-then-probe", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/discover-then-probe.md)
- [`vignette("scan-laboratory", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/scan-laboratory.md)
- [`vignette("repeated-scans", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/repeated-scans.md)
- [`vignette("getting-started", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/getting-started.md)
- [`vignette("preprocessing-workflow", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/preprocessing-workflow.md)
- [`vignette("calibration-quantification", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/calibration-quantification.md)
- [`vignette("tissue-classification", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/tissue-classification.md)
- [`vignette("spatial-mapping", package = "libscanR")`](https://cttir.github.io/libscanR/dev/articles/spatial-mapping.md)

## Citation

``` r

citation("libscanR")
```

## Licence

Software: MIT © R. Heller. No NIST reference compilation, selected
source rows or legacy atomic table is distributed in this source tree or
package. References downloaded by users retain their providers’ terms;
the software licence grants no rights in those files. See
`inst/NOTICE-NIST.md`.

## Use of LLM tools

Where applicable, LLM tools were used for narrowly defined,
non-authorial tasks: copyediting, prose refinement, Markdown/LaTeX
formatting, boilerplate scaffolding (such as CI configurations and build
scripts), and code refactoring. Tools included [Chat
AI](https://kisski.gwdg.de/leistungen/2-02-llm-service/), the KISSKI
(GWDG) service, and self-hosted **Mistral Small (24B, Apache-2.0)**
served through a local **vLLM architecture** on an Ubuntu Linux
workstation with Intel processors and NVIDIA GPUs. Self-hosted use also
includes models that were further trained (fine-tuned) or weight-edited
in-house for specific tasks. All self-hosted models ran locally, with no
data sent to third parties.

All scientific claims, methodological choices, analyses, interpretations
and conclusions remain the authors’ own. Where applicable, LLM-generated
material must be reviewed and revised before inclusion, and references
must be verified against their DOI, arXiv ID or ISBN.

Local software setup: vLLM with Python/PyTorch, plus R and RStudio.

## Branding

Editable R sources and regeneration instructions are in
[tools/branding](https://github.com/CTTIR/libscanR/tree/main/tools/branding).
