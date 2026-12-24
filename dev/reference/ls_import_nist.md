# Convert a Local NIST ASD Line Export

Converts a user-downloaded UTF-8 CSV into a reference for
[`ls_element_db()`](https://cttir.github.io/libscanR/dev/reference/ls_element_db.md).
The original file is left intact. No data are downloaded or bundled.
Request element and spectrum number, observed or Ritz wavelengths in nm
with a single medium, transition probabilities in inverse seconds,
energies in eV and upper statistical weights. See the README for the
download settings.

## Usage

``` r
ls_import_nist(
  input,
  output,
  retrieved_date,
  source_url,
  source_label = "NIST Atomic Spectra Database; https://doi.org/10.18434/T4W30F"
)
```

## Arguments

- input:

  Local path to the original NIST ASD CSV.

- output:

  New local CSV path in an existing directory. Both this path and the
  adjacent file ending in `.provenance.json` must be unused.

- retrieved_date:

  Actual download date as a `Date` or `"YYYY-MM-DD"`.

- source_url:

  Actual HTTP or HTTPS query URL, retained only for provenance.

- source_label:

  Nonempty source attribution.

## Value

Invisibly, a list matching the JSON receipt, including `rows`,
`input_sha256` and `output_sha256` for the exact file bytes.

## Details

A supplied Ritz wavelength takes precedence over an observed one.
Missing optional values stay missing, bracketed upper energies are
marked as estimated and no persistence or vacuum wavelength is inferred.
The reference keeps source record numbers, the supplied attribution and
any bibliographic codes. Check licensing, line assignments and the
measurement medium before use.

## Examples

``` r
# Fictional values for checking the file format.
input <- tempfile(fileext = ".csv")
output <- tempfile(fileext = ".csv")
writeLines(c("element,sp_num,ritz_wl_vac(nm),Aki(s^-1),Ei(eV),Ek(eV),g_k",
             "X,1,500.25,2e8,0,[3],4"), input)
receipt <- ls_import_nist(input, output, "2026-01-01",
                          "https://example.invalid/fixture", "Fictional example")
ls_element_db(path = output)
#> # A tibble: 1 × 20
#>   element ionization wavelength_nm   aki ei_ev ek_ev persistent
#>   <chr>        <int>         <dbl> <int> <int> <int> <lgl>     
#> 1 X                1          500.     2     0     3 FALSE     
#> # ℹ 13 more variables: wavelength_medium <chr>, wavelength_kind <chr>,
#> #   wavelength_vacuum_nm <dbl>, A_s <int>, g_upper <int>,
#> #   energy_upper_ev <int>, energy_upper_estimated <lgl>, source <chr>,
#> #   source_row <int>, transition_reference <chr>, line_reference <chr>,
#> #   accuracy_code <chr>, transition_type <chr>
unlink(c(input, output, paste0(output, ".provenance.json")))
```
