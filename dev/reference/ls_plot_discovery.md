# View a label-free full-spectrum partition

View a label-free full-spectrum partition

## Usage

``` r
ls_plot_discovery(
  discovery,
  type = c("scores", "regions", "spectra", "silhouette")
)
```

## Arguments

- discovery:

  A result of
  [`ls_discover()`](https://cttir.github.io/libscanR/dev/reference/ls_discover.md).

- type:

  PCA display, ranked wavelengths, cluster mean spectra or candidate
  silhouette widths.

## Value

A ggplot. Colours identify the same fitted groups within a run. The
spectra panel uses the representation selected in
[`ls_discover()`](https://cttir.github.io/libscanR/dev/reference/ls_discover.md).

## Examples

``` r
d <- ls_discover(ls_simulate_scans(), unit = "scan")
ls_plot_discovery(d, "regions")
```
