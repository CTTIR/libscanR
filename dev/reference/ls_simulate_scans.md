# Simulate two series of repeated scans with known signal levels

In each series three materials are scanned three times at positions 0 to
12. Position 0 is retained as an excluded leading reading. Two fictional
peaks share a pass-dependent gain. Run B has a different baseline and a
narrow interference near the second peak. A few readings have a flat
lower tail in the first background window. Negative values are retained.
These synthetic traces illustrate measurement effects without assuming
any particular detector, element or concentration scale.

## Usage

``` r
ls_simulate_scans(seed = 42)
```

## Arguments

- seed:

  Integer random seed. Use `NULL` to advance the current RNG.

## Value

A
[`ls_dataset()`](https://cttir.github.io/libscanR/dev/reference/ls_dataset.md)
of 234 single shots on a 410 to 416 nm grid. In `sample_info`, `truth`
is the nominal first peak amplitude before gain and noise, `pass` is the
visit within material, and `floor_added` and `interference_added` mark
the deliberately perturbed acquisitions.

## Examples

``` r
demo <- ls_simulate_scans()
with(demo$sample_info, table(series, level, included))
#> , , included = FALSE
#> 
#>        level
#> series  Blank Check Strong
#>   Run A     3     3      3
#>   Run B     3     3      3
#> 
#> , , included = TRUE
#> 
#>        level
#> series  Blank Check Strong
#>   Run A    36    36     36
#>   Run B    36    36     36
#> 
```
