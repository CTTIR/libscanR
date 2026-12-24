# Plot a LIBS Dataset

Plot a LIBS Dataset

## Usage

``` r
# S3 method for class 'libs_dataset'
plot(x, y, ...)
```

## Arguments

- x:

  A `libs_dataset` object.

- y:

  Ignored.

- ...:

  Passed to
  [`ls_plot_overlay()`](https://cttir.github.io/libscanR/dev/reference/ls_plot_overlay.md).

## Value

A `ggplot` object.

## Examples

``` r
ds <- ls_example_data("calibration")
p <- plot(ds[1:3])
```
