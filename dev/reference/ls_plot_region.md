# Plot a Spectral Region in Detail

Zooms into a specified wavelength range and annotates peaks when a user
reference is configured. With default `elements = NULL` and no
reference, the spectrum remains visible and a subtitle reports
unavailable annotations. Explicitly requesting element labels requires a
configured reference. Line breaks use the median spacing of the cropped
axis, as in
[`ls_plot_spectrum()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_spectrum.md).

## Usage

``` r
ls_plot_region(x, min_nm, max_nm, elements = NULL, snr_threshold = 5)
```

## Arguments

- x:

  A
  [`ls_spectrum()`](https://cttir.github.io/libscanR/dev/reference/ls_spectrum.md)
  or
  [`ls_dataset()`](https://cttir.github.io/libscanR/dev/reference/ls_dataset.md)
  object.

- min_nm:

  Numeric. Minimum wavelength (nm).

- max_nm:

  Numeric. Maximum wavelength (nm).

- elements:

  Optional character vector. Element symbols to annotate. Default `NULL`
  (auto-detect top peaks).

- snr_threshold:

  Numeric. SNR threshold for peak detection. Default 5.

## Value

A ggplot2 object.

## Examples

``` r
spec <- ls_simulate_spectrum(line_data = ls_demo_peaks(), seed = 1)
ls_plot_region(spec, 380, 410)
```
