# Inspect variation by source and acquisition pass

Inspect variation by source and acquisition pass

## Usage

``` r
ls_plot_effects(x, view = c("shares", "scores", "loadings", "adjusted"))
```

## Arguments

- x:

  A result from
  [`ls_scan_effects()`](https://cttir.github.io/libscanR/dev/reference/ls_scan_effects.md).

- view:

  Choose the fraction of total variation by effect, PC scores in scan
  order, first component loadings by wavelength, or the progression
  across passes before and after removing the pass means. Pass order
  follows supplied factor levels or first occurrence for ordinary
  vectors.

## Value

A ggplot. Component axes are fitted separately for every displayed
matrix. A zero component is drawn at zero. Omission dots on the shares
chart are sensitivity checks, not confidence limits.

## Examples

``` r
x <- ls_simulate_scans()
d <- ls_discover(x, unit = "scan")
first <- !duplicated(d$assignments$unit_id)
i <- match(d$assignments$sample_id[first], x$sample_info$sample_id)
m <- x$sample_info[i, ]
f <- ls_scan_effects(d, interaction(m$series, m$level), m$pass)
ls_plot_effects(f, "shares")

ls_plot_effects(f, "loadings")
```
