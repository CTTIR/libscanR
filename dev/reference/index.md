# Package index

## Package

- [`libscanR`](https://cttir.github.io/libscanR/dev/reference/libscanR-package.md)
  [`libscanR-package`](https://cttir.github.io/libscanR/dev/reference/libscanR-package.md)
  : libscanR: Analysis and Visualisation of LIBS Spectra

## Import & Export

- [`ls_read_spectrum()`](https://cttir.github.io/libscanR/dev/reference/ls_read_spectrum.md)
  : Read a LIBS Spectrum from File
- [`ls_read_dir()`](https://cttir.github.io/libscanR/dev/reference/ls_read_dir.md)
  : Read All Spectra from a Directory
- [`ls_read_csv()`](https://cttir.github.io/libscanR/dev/reference/ls_read_csv.md)
  : Read a LIBS Spectrum from CSV (Convenience Wrapper)
- [`ls_read_sciaps()`](https://cttir.github.io/libscanR/dev/reference/ls_read_sciaps.md)
  : Read SciAps LIBS Data
- [`ls_read_aurora()`](https://cttir.github.io/libscanR/dev/reference/ls_read_aurora.md)
  : Read Applied Spectra / Aurora Data
- [`ls_read_auto()`](https://cttir.github.io/libscanR/dev/reference/ls_read_auto.md)
  : Auto-Detect and Read LIBS Data
- [`ls_read_esawin()`](https://cttir.github.io/libscanR/dev/reference/ls_read_esawin.md)
  : Read a single ESAWIN ASCII spectrum
- [`ls_read_scans()`](https://cttir.github.io/libscanR/dev/reference/ls_read_scans.md)
  : Import repeated scans in acquisition order
- [`ls_tidy_spectra()`](https://cttir.github.io/libscanR/dev/reference/ls_tidy_spectra.md)
  : Tidy spectral channels without averaging shots
- [`ls_scan_bands()`](https://cttir.github.io/libscanR/dev/reference/ls_scan_bands.md)
  [`ls_scan_summary()`](https://cttir.github.io/libscanR/dev/reference/ls_scan_bands.md)
  [`ls_plot_scans()`](https://cttir.github.io/libscanR/dev/reference/ls_scan_bands.md)
  : Compute, summarise and display scan contrasts
- [`ls_scan_qc()`](https://cttir.github.io/libscanR/dev/reference/ls_scan_qc.md)
  [`ls_plot_scan_spectra()`](https://cttir.github.io/libscanR/dev/reference/ls_scan_qc.md)
  [`ls_plot_scan_trends()`](https://cttir.github.io/libscanR/dev/reference/ls_scan_qc.md)
  : Inspect signed channel values and repeated scan variation
- [`ls_fit_profile()`](https://cttir.github.io/libscanR/dev/reference/ls_fit_profile.md)
  [`ls_score_profile()`](https://cttir.github.io/libscanR/dev/reference/ls_fit_profile.md)
  [`ls_plot_profile()`](https://cttir.github.io/libscanR/dev/reference/ls_fit_profile.md)
  : Fit and reuse a local spectral reference profile
- [`ls_write_csv()`](https://cttir.github.io/libscanR/dev/reference/ls_write_csv.md)
  : Write a LIBS Spectrum to CSV
- [`ls_export_spectra()`](https://cttir.github.io/libscanR/dev/reference/ls_export_spectra.md)
  : Export a LIBS Dataset to a Directory

## Data Structures

- [`ls_spectrum()`](https://cttir.github.io/libscanR/dev/reference/ls_spectrum.md)
  : Create a LIBS Spectrum Object
- [`ls_dataset()`](https://cttir.github.io/libscanR/dev/reference/ls_dataset.md)
  : Create a LIBS Dataset
- [`ls_calibration()`](https://cttir.github.io/libscanR/dev/reference/ls_calibration.md)
  : Create a LIBS Calibration Model
- [`is_libs_spectrum()`](https://cttir.github.io/libscanR/dev/reference/is_libs_spectrum.md)
  : Test whether an object is a libs_spectrum
- [`is_libs_dataset()`](https://cttir.github.io/libscanR/dev/reference/is_libs_dataset.md)
  : Test whether an object is a libs_dataset
- [`is_libs_calibration()`](https://cttir.github.io/libscanR/dev/reference/is_libs_calibration.md)
  : Test whether an object is a libs_calibration

## Preprocessing

- [`ls_baseline()`](https://cttir.github.io/libscanR/dev/reference/ls_baseline.md)
  : Baseline Correction
- [`ls_normalize()`](https://cttir.github.io/libscanR/dev/reference/ls_normalize.md)
  : Normalise Spectra
- [`ls_smooth()`](https://cttir.github.io/libscanR/dev/reference/ls_smooth.md)
  : Smooth Spectra
- [`ls_crop()`](https://cttir.github.io/libscanR/dev/reference/ls_crop.md)
  : Crop Spectral Range
- [`ls_average_shots()`](https://cttir.github.io/libscanR/dev/reference/ls_average_shots.md)
  : Average Replicate Shots
- [`ls_gate_optimize()`](https://cttir.github.io/libscanR/dev/reference/ls_gate_optimize.md)
  : Gate Delay Optimisation

## Full spectra and candidate elements

- [`ls_discover()`](https://cttir.github.io/libscanR/dev/reference/ls_discover.md)
  : Discover differences across complete spectra before choosing
  elements
- [`ls_plot_discovery()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_discovery.md)
  : View a label-free full-spectrum partition
- [`ls_embed()`](https://cttir.github.io/libscanR/dev/reference/ls_embed.md)
  : Compare unsupervised views of a full-spectrum discovery
- [`ls_plot_embedding()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_embedding.md)
  : Plot comparable two-dimensional views of the same observations
- [`ls_plot_shepard()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_shepard.md)
  : Inspect distortions of full-spectrum distances in projection maps
- [`ls_plot_scan_pair()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_scan_pair.md)
  : Compare two input spectra or scan means behind a discovery
- [`ls_scan_effects()`](https://cttir.github.io/libscanR/dev/reference/ls_scan_effects.md)
  : Decompose balanced repeated scans by source and pass
- [`ls_plot_effects()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_effects.md)
  : Inspect variation by source and acquisition pass
- [`ls_heatmap_data()`](https://cttir.github.io/libscanR/dev/reference/ls_heatmap_data.md)
  : Align heatmap panels to one full-spectrum partition
- [`ls_plot_heatmap()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_heatmap.md)
  : Build an annotated ComplexHeatmap from spectral discovery
- [`ls_probe_elements()`](https://cttir.github.io/libscanR/dev/reference/ls_probe_elements.md)
  [`ls_plot_elements()`](https://cttir.github.io/libscanR/dev/reference/ls_probe_elements.md)
  : Compare candidate reference lines across discovered clusters

## Peak Analysis

- [`ls_find_peaks()`](https://cttir.github.io/libscanR/dev/reference/ls_find_peaks.md)
  : Find Emission Peaks
- [`ls_identify_peaks()`](https://cttir.github.io/libscanR/dev/reference/ls_identify_peaks.md)
  : Identify Peaks Against the NIST Line Database
- [`ls_peak_area()`](https://cttir.github.io/libscanR/dev/reference/ls_peak_area.md)
  : Calculate Peak Area
- [`ls_import_nist()`](https://cttir.github.io/libscanR/dev/reference/ls_import_nist.md)
  : Convert a Local NIST ASD Line Export
- [`ls_element_db()`](https://cttir.github.io/libscanR/dev/reference/ls_element_db.md)
  : Read a User-Supplied Atomic Line Reference

## Calibration & Quantification

- [`ls_calibrate()`](https://cttir.github.io/libscanR/dev/reference/ls_calibrate.md)
  : Build Calibration Curve
- [`ls_saha_boltzmann()`](https://cttir.github.io/libscanR/dev/reference/ls_saha_boltzmann.md)
  : Relative Elemental Amounts under a Two-Stage LTE Model
- [`ls_quantify()`](https://cttir.github.io/libscanR/dev/reference/ls_quantify.md)
  : Quantify Element Concentration
- [`ls_lod()`](https://cttir.github.io/libscanR/dev/reference/ls_lod.md)
  : Limit of Detection (3-sigma)
- [`ls_loq()`](https://cttir.github.io/libscanR/dev/reference/ls_loq.md)
  : Limit of Quantification (10-sigma)

## Chemometrics

- [`ls_pca()`](https://cttir.github.io/libscanR/dev/reference/ls_pca.md)
  : Principal Component Analysis of LIBS Spectra
- [`ls_plsda()`](https://cttir.github.io/libscanR/dev/reference/ls_plsda.md)
  : PLS-DA Classification
- [`ls_cluster()`](https://cttir.github.io/libscanR/dev/reference/ls_cluster.md)
  : Cluster LIBS Spectra
- [`ls_classify()`](https://cttir.github.io/libscanR/dev/reference/ls_classify.md)
  : Classify Unknown Spectra
- [`ls_train_classifier()`](https://cttir.github.io/libscanR/dev/reference/ls_train_classifier.md)
  : Train a Classifier

## Spatial Mapping

- [`ls_build_map()`](https://cttir.github.io/libscanR/dev/reference/ls_build_map.md)
  : Build a Spatial Elemental Map
- [`ls_map_elements()`](https://cttir.github.io/libscanR/dev/reference/ls_map_elements.md)
  : Build Maps for Multiple Elements

## Tissue Analysis

- [`ls_tissue_classify()`](https://cttir.github.io/libscanR/dev/reference/ls_tissue_classify.md)
  : Tissue Classification via LIBS
- [`ls_tissue_discriminate()`](https://cttir.github.io/libscanR/dev/reference/ls_tissue_discriminate.md)
  : Tissue Discrimination Analysis

## Visualisation

- [`ls_plot_spectrum()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_spectrum.md)
  : Plot a LIBS Spectrum
- [`ls_plot_overlay()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_overlay.md)
  : Overlay Multiple Spectra
- [`ls_plot_region()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_region.md)
  : Plot a Spectral Region in Detail
- [`ls_plot_calibration()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_calibration.md)
  : Plot a Calibration Curve
- [`ls_plot_residuals()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_residuals.md)
  : Plot Calibration Residuals
- [`ls_plot_map()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_map.md)
  : Plot an Elemental Map
- [`ls_plot_map_panel()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_map_panel.md)
  : Plot Multi-Element Map Panel
- [`ls_plot_element_map()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_element_map.md)
  : Plot an Element Map (alias)
- [`ls_plot_pca()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_pca.md)
  : Plot PCA Scores
- [`ls_plot_loadings()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_loadings.md)
  : Plot PCA Loadings
- [`ls_plot_scree()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_scree.md)
  : Plot PCA Variance (Scree Plot)
- [`ls_plot_plsda()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_plsda.md)
  : Plot PLS-DA Results
- [`theme_libs()`](https://cttir.github.io/libscanR/dev/reference/theme_libs.md)
  : LIBS Theme for ggplot2
- [`scale_color_wavelength()`](https://cttir.github.io/libscanR/dev/reference/scale_color_wavelength.md)
  : Wavelength-Based Colour Scale

## Shiny Application

- [`ls_run_app()`](https://cttir.github.io/libscanR/dev/reference/ls_run_app.md)
  : Launch the libscanR Shiny Application

## Example Data

- [`ls_simulate_scans()`](https://cttir.github.io/libscanR/dev/reference/ls_simulate_scans.md)
  : Simulate two series of repeated scans with known signal levels
- [`ls_simulate_spectrum()`](https://cttir.github.io/libscanR/dev/reference/ls_simulate_spectrum.md)
  : Simulate a LIBS Spectrum
- [`ls_example_data()`](https://cttir.github.io/libscanR/dev/reference/ls_example_data.md)
  : Generate Example LIBS Dataset
- [`ls_demo_peaks()`](https://cttir.github.io/libscanR/dev/reference/ls_demo_peaks.md)
  : Fictional Peaks for Software Demonstrations

## S3 Methods

- [`c(`*`<libs_spectrum>`*`)`](https://cttir.github.io/libscanR/dev/reference/c.libs_spectrum.md)
  : Combine Multiple LIBS Spectra by Stacking Shots
- [`dim(`*`<libs_dataset>`*`)`](https://cttir.github.io/libscanR/dev/reference/dim.libs_dataset.md)
  : Dimensions of a Dataset (spectra x channels)
- [`dim(`*`<libs_spectrum>`*`)`](https://cttir.github.io/libscanR/dev/reference/dim.libs_spectrum.md)
  : Dimensions of a LIBS Spectrum (shots x channels)
- [`length(`*`<libs_dataset>`*`)`](https://cttir.github.io/libscanR/dev/reference/length.libs_dataset.md)
  : Number of Spectra in a Dataset
- [`length(`*`<libs_spectrum>`*`)`](https://cttir.github.io/libscanR/dev/reference/length.libs_spectrum.md)
  : Number of Channels in a LIBS Spectrum
- [`plot(`*`<libs_dataset>`*`)`](https://cttir.github.io/libscanR/dev/reference/plot.libs_dataset.md)
  : Plot a LIBS Dataset
- [`plot(`*`<libs_spectrum>`*`)`](https://cttir.github.io/libscanR/dev/reference/plot.libs_spectrum.md)
  : Plot a LIBS Spectrum
- [`predict(`*`<libs_calibration>`*`)`](https://cttir.github.io/libscanR/dev/reference/predict.libs_calibration.md)
  : Predict Concentrations from a Calibration Model
- [`print(`*`<libs_calibration>`*`)`](https://cttir.github.io/libscanR/dev/reference/print.libs_calibration.md)
  : Print a LIBS Calibration
- [`print(`*`<libs_dataset>`*`)`](https://cttir.github.io/libscanR/dev/reference/print.libs_dataset.md)
  : Print a LIBS Dataset
- [`print(`*`<libs_spectrum>`*`)`](https://cttir.github.io/libscanR/dev/reference/print.libs_spectrum.md)
  : Print a LIBS Spectrum
- [`` `[`( ``*`<libs_dataset>`*`)`](https://cttir.github.io/libscanR/dev/reference/sub-.libs_dataset.md)
  : Subset a LIBS Dataset
- [`` `[`( ``*`<libs_spectrum>`*`)`](https://cttir.github.io/libscanR/dev/reference/sub-.libs_spectrum.md)
  : Subset a LIBS Spectrum by Wavelength
- [`summary(`*`<libs_calibration>`*`)`](https://cttir.github.io/libscanR/dev/reference/summary.libs_calibration.md)
  : Summary of a LIBS Calibration
- [`summary(`*`<libs_dataset>`*`)`](https://cttir.github.io/libscanR/dev/reference/summary.libs_dataset.md)
  : Summary of a LIBS Dataset
- [`summary(`*`<libs_spectrum>`*`)`](https://cttir.github.io/libscanR/dev/reference/summary.libs_spectrum.md)
  : Summary of a LIBS Spectrum
