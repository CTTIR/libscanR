# Plot a LIBS Spectrum

Plot a LIBS Spectrum

## Usage

``` r
# S3 method for class 'libs_spectrum'
plot(x, y, ...)
```

## Arguments

- x:

  A `libs_spectrum` object.

- y:

  Ignored.

- ...:

  Arguments passed to
  [`ls_plot_spectrum()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_spectrum.md).

## Value

A `ggplot` object.

## Examples

``` r
spec <- ls_simulate_spectrum(line_data = ls_demo_peaks(), seed = 1)
p <- plot(spec)
```
