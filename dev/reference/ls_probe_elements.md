# Compare candidate reference lines across discovered clusters

Probe a preselected list of lines after
[`ls_discover()`](https://cttir.github.io/libscanR/dev/reference/ls_discover.md).
No shifts are fitted. A usable target is evaluated even if no ranked
discovery region is nearby. Neither a nearby region nor a positive
contrast identifies an element. The same acquisitions contributed to
discovery and to these descriptive comparisons, so differences are not
independent validation.

## Usage

``` r
ls_probe_elements(
  x,
  discovery,
  lines,
  elements = NULL,
  half_width = 1L,
  max_gap_nm = NULL,
  tolerance_nm = 0.15
)

ls_plot_elements(probe)
```

## Arguments

- x:

  The
  [`ls_dataset()`](https://cttir.github.io/libscanR/dev/reference/ls_dataset.md)
  used for discovery.

- discovery:

  A matching result from
  [`ls_discover()`](https://cttir.github.io/libscanR/dev/reference/ls_discover.md).

- lines:

  A nonempty reference table, for example from
  [`ls_element_db()`](https://cttir.github.io/libscanR/dev/reference/ls_element_db.md).
  Supply `element` and positive `wavelength_nm`. Optional `observed_nm`
  specifies independently mapped instrument wavelengths. Missing values
  use the nominal wavelength. Optional `ionization` gives positive
  integer stages. Ensure that reference medium and instrument
  coordinates agree. No air-to-vacuum conversion is applied.

- elements:

  Optional character vector of target labels present in `lines`. Other
  supplied lines still count when checking ambiguity.

- half_width:

  Nonnegative integer signal half-width in channels.

- max_gap_nm:

  Largest allowed spacing anywhere across both flanks and the signal. By
  default five times the median grid step.

- tolerance_nm:

  Nonnegative maximum distance in nm from a target to its recorded
  channel and, separately, to a discovery region.

- probe:

  A result from `ls_probe_elements()`.

## Value

A list with the following components.

- `lines` reports one row per selected target. `line_id` is the input
  row number. `observed_nm` is the effective target. `channel_error_nm`
  is recorded minus target wavelength. Channel ties choose the lower
  wavelength. `region_rank` and `region_distance_nm` describe the
  nearest ranked region even when distant. Region ties choose the higher
  rank. `region_hit` requires `status == "ok"` and at least one region
  within tolerance. `adjacent` marks another supplied target within
  tolerance. `flank_overlap` flags a supplied target centre on a
  background channel, even if its own full window is unavailable.
  `ambiguous` includes this flag and also flags a channel tie,
  overlapping signal windows, multiple nearby regions, or a region near
  multiple supplied targets.

- `values` gives each supported line's signed contrast in each included
  acquisition. Unsupported lines appear only in `lines` with a reason.

- `summary` gives counts, medians, quartiles and interquartile ranges
  per line and cluster. Each acquisition counts once regardless of
  clustering unit. Repeated acquisitions need not be independent.

- `discovery_key` is a fingerprint of the fitted data and representation
  for alignment checks in
  [`ls_heatmap_data()`](https://cttir.github.io/libscanR/dev/reference/ls_heatmap_data.md).

- `probe_key` links the reference lines, settings, values and summaries.
  Row reordering is allowed. Refit after editing a reference or setting.

- `settings` records the width, gap threshold and tolerance used.

`ls_plot_elements()` returns a ggplot showing medians and quartiles.

## Details

For the nearest recorded channel j and half-width h, the signal spans
offsets -h to h. The two flanks use offsets 2h+1 through 3h+1 on either
side. Thus h = 1 averages channels -1, 0, 1 and uses flanks -4, -3 and
3, 4, skipping offsets -2 and 2. Connect the two flank means by a
straight line at their actual mean wavelengths. Subtract its value at
the mean signal wavelength from the signal mean. This gives a signed
contrast in input intensity units even on an irregular grid. Multiple
shots within one acquisition are averaged first.

## Examples

``` r
x <- ls_simulate_scans()
groups <- ls_discover(x)
targets <- data.frame(element = c("Fictional A", "Fictional B"),
                      wavelength_nm = c(412, 414))
probe <- ls_probe_elements(x, groups, targets)
probe$lines
#> # A tibble: 2 × 20
#>   line_id element     ionization wavelength_nm observed_nm channel channel_nm
#>     <int> <chr>            <dbl>         <dbl>       <dbl>   <int>      <dbl>
#> 1       1 Fictional A         NA           412         412      81        412
#> 2       2 Fictional B         NA           414         414     161        414
#> # ℹ 13 more variables: channel_error_nm <dbl>, channel_tie <lgl>, status <chr>,
#> #   adjacent <lgl>, overlap <lgl>, flank_overlap <lgl>, region_rank <int>,
#> #   region_nm <dbl>, region_distance_nm <dbl>, n_regions <int>,
#> #   region_hit <lgl>, shared_region <lgl>, ambiguous <lgl>
ls_plot_elements(probe)
```
