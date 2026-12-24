# Read a single ESAWIN ASCII spectrum

Reads the two-column text variant with a `Wavelength` header and a
hyphenated channel identifier. Binary SPA files are unsupported. The
axis must be strictly increasing. Values retain their sign and original
units.

## Usage

``` r
ls_read_esawin(path, verbose = TRUE)
```

## Arguments

- path:

  Path to a single text export.

- verbose:

  Report the channel count.

## Value

A
[`ls_spectrum()`](https://cttir.github.io/libscanR/dev/reference/ls_spectrum.md)
with the source file and channel code.

## Examples

``` r
f <- tempfile(fileext = ".spa")
writeLines(c("Wavelength 1-0-1-1", "400 -1", "401 5"), f)
ls_read_esawin(f)
#> Read 2 ESAWIN channels.
#> <libs_spectrum>
#> • Range: 400-401 nm (2 channels)
#> • Shots: 1
#> • Sample: "file19635b64445"
#> • Baseline corrected: FALSE
unlink(f)
```
