# Baseline Correction

Removes continuum/baseline drift from LIBS spectra. Supported methods:
`"snip"` (Statistics-sensitive Non-linear Iterative Peak-clipping,
Morhac/Ryan), `"als"` (Asymmetric Least Squares smoothing, Eilers &
Boelens), `"rolling_ball"` (morphological), `"linear"` (two-endpoint
interpolation), or `"polynomial"` (low-order polynomial fit of
baseline-only regions).

## Usage

``` r
ls_baseline(
  x,
  method = "snip",
  iterations = 100,
  order = 3,
  lambda = 1e+05,
  p = 0.01,
  radius = 50,
  ...
)
```

## Arguments

- x:

  A
  [`ls_spectrum()`](https://cttir.github.io/libscanR/dev/reference/ls_spectrum.md)
  or
  [`ls_dataset()`](https://cttir.github.io/libscanR/dev/reference/ls_dataset.md)
  object.

- method:

  Character. One of `"snip"`, `"als"`, `"rolling_ball"`, `"linear"`,
  `"polynomial"`, `"median"` or `"asls"`. Default `"snip"`. The legacy
  `"als"` uses equally spaced channel indices. For `"asls"` differences
  are divided by the recorded wavelength steps, scaled to a median step
  of one per segment. The running median uses a symmetric window with
  reflected endpoints.

- iterations:

  Integer. Iterations for iterative methods (SNIP, ALS). Default 100.

- order:

  Integer. Polynomial order for `"polynomial"`. Default 3.

- lambda:

  Numeric. Smoothness parameter for ALS. Default `1e5`.

- p:

  Numeric. Asymmetry parameter for ALS (0 \< p \< 1). Default 0.01.

- radius:

  Integer. Rolling-ball or running median radius in channels. Default
  50.

- ...:

  Reserved for future use.

## Value

Same class as input with baseline-corrected intensities. `baseline`
stores the mean estimated baseline across shots.

## Details

Steps greater than five times the median channel spacing start a new
segment. Baselines are estimated independently in each segment. This
heuristic cannot detect every missing channel. Inspect the axis first.
SNIP shifts a segment with negative intensities to a minimum of zero and
reverses the shift after clipping. Earlier versions reflected negative
values using their absolute magnitudes. The linear baseline joins median
wavelength and intensity pairs in symmetric endpoint windows of 2
percent (at least one channel). The polynomial fit centres and scales
wavelengths. Refit models after reprocessing.

## Examples

``` r
spec <- ls_simulate_spectrum(line_data = ls_demo_peaks(), seed = 1)
corr <- ls_baseline(spec, method = "snip")
is.null(corr$baseline)
#> [1] FALSE
```
