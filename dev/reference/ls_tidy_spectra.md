# Tidy spectral channels without averaging shots

Tidy spectral channels without averaging shots

## Usage

``` r
ls_tidy_spectra(x, range_nm = NULL)
```

## Arguments

- x:

  A
  [`ls_dataset()`](https://cttir.github.io/libscanR/dev/reference/ls_dataset.md).

- range_nm:

  Optional inclusive pair of lower and upper wavelengths.

## Value

A tibble keyed by `sample_id`, `shot` and `wavelength_nm`, with
`intensity` in the input units. Join to `x$sample_info` by `sample_id`.

## Examples

``` r
x <- ls_dataset(list(ls_spectrum(400:403, c(0, 3, 5, -1))))
ls_tidy_spectra(x, c(401, 403))
#> # A tibble: 3 × 4
#>   sample_id  shot wavelength_nm intensity
#>   <chr>     <int>         <dbl>     <dbl>
#> 1 sample_1      1           401         3
#> 2 sample_1      1           402         5
#> 3 sample_1      1           403        -1
```
