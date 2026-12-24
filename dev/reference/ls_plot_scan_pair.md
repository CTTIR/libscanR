# Compare two input spectra or scan means behind a discovery

Follow two unit IDs back to the intensities supplied to
[`ls_discover()`](https://cttir.github.io/libscanR/dev/reference/ls_discover.md).
A discovery-only baseline or shape transformation never enters the
intensities here. This allows direct comparison with
[`ls_probe_elements()`](https://cttir.github.io/libscanR/dev/reference/ls_probe_elements.md).
Earlier preprocessing applied to the dataset itself is retained.

## Usage

``` r
ls_plot_scan_pair(
  discovery,
  a,
  b,
  center_nm = NULL,
  half_width = 1L,
  max_gap_nm = NULL
)
```

## Arguments

- discovery:

  An unchanged result from
  [`ls_discover()`](https://cttir.github.io/libscanR/dev/reference/ls_discover.md).

- a, b:

  Distinct integer unit IDs from `discovery$scores$unit_id`.

- center_nm:

  Optional positive target on the recorded axis in nm. With `NULL`
  display the full range. For a line use its observed centre on the
  instrument grid. Ties use the lower wavelength.

- half_width:

  Nonnegative integer signal half-width in channels. Use the same
  setting as for
  [`ls_probe_elements()`](https://cttir.github.io/libscanR/dev/reference/ls_probe_elements.md).

- max_gap_nm:

  Largest allowed spacing in a window or drawn line. Defaults to five
  times the median step.

## Value

A ggplot. Plot data include unit IDs, input intensities, detector
segments and, for local comparisons, flank estimates and signed
contrasts. Local dashed lines connect the flank means. The signed
contrast is the mean in the highlighted channels minus the estimated
baseline. It can be negative even at the higher signal.

## Examples

``` r
d <- ls_discover(ls_simulate_scans(), unit = "scan")
ls_plot_scan_pair(d, 1, 4)

ls_plot_scan_pair(d, 1, 4, center_nm = 412)
```
