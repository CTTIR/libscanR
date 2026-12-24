# Normalise Spectra

Normalises intensity values. Methods:

- `"total"` — divide each shot by total intensity

- `"max"` — divide by per-shot maximum

- `"snv"` — Standard Normal Variate: `(x - mean) / sd`

- `"internal_std"` — divide by the maximum in a reference window within
  one wavelength segment. A reference centre outside the axis or in a
  gap is an error.

- `"area"` — divide by the absolute value of the total signed
  trapezoidal area. Steps greater than five times the median channel
  spacing contribute no area. Earlier versions included trapezoids over
  such gaps.

## Usage

``` r
ls_normalize(x, method = "total", ref_wavelength = NULL, ref_window = 1)
```

## Arguments

- x:

  A
  [`ls_spectrum()`](https://cttir.github.io/libscanR/dev/reference/ls_spectrum.md)
  or
  [`ls_dataset()`](https://cttir.github.io/libscanR/dev/reference/ls_dataset.md)
  object.

- method:

  Character. Normalisation method. Default `"total"`.

- ref_wavelength:

  Numeric. Required for `method = "internal_std"`.

- ref_window:

  Numeric. Window width (nm) around `ref_wavelength`. Default 1.

## Value

Same class as input with normalised intensities. Divisors must be
positive and finite to prevent sign inversion. A constant SNV shot
becomes zero. Previous removed baselines are retained in
`metadata$baseline_history` and cleared from `baseline`, because
per-shot scaling changes their units.

## Examples

``` r
spec <- ls_simulate_spectrum(line_data = ls_demo_peaks(), seed = 1)
spec_n <- ls_normalize(spec, method = "total")
sum(spec_n$intensity[1, ])  # ~1
#> [1] 1
```
