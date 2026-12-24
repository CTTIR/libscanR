# Read All Spectra from a Directory

Batch-imports spectrum files from a directory into a `libs_dataset`.

## Usage

``` r
ls_read_dir(
  dir,
  pattern = "\\.(csv|tsv|txt|asc|spa)$",
  recursive = FALSE,
  sample_info = NULL,
  ...
)
```

## Arguments

- dir:

  Character. Directory path.

- pattern:

  Character. File pattern (regex). By default CSV, TSV, TXT, ASC and SPA
  extensions are matched regardless of case. Custom patterns are
  case-sensitive.

- recursive:

  Logical. Recurse into subdirectories. Default `FALSE`.

- sample_info:

  data.frame/tibble. Optional sample metadata table. Must have a
  `sample_id` column matching all of the filenames without extension.
  Default `NULL`.

- ...:

  With no arguments or just `verbose`, files are dispatched via
  [`ls_read_auto()`](https://cttir.github.io/libscanR/dev/reference/ls_read_auto.md).
  Extra column or format arguments select
  [`ls_read_spectrum()`](https://cttir.github.io/libscanR/dev/reference/ls_read_spectrum.md)
  for tabular files. ESAWIN accepts only `verbose`.

## Value

A `libs_dataset` object.

## Examples

``` r
dir <- tempfile()
dir.create(dir)
for (i in 1:3) {
  wl <- seq(200, 900, length.out = 100)
  int <- exp(-((wl - 393)^2) / 2) + stats::rnorm(100, 0, 0.01)
  utils::write.csv(data.frame(w = wl, i = int),
                   file.path(dir, paste0("s", i, ".csv")),
                   row.names = FALSE)
}
ds <- ls_read_dir(dir, verbose = FALSE)
unlink(dir, recursive = TRUE)
```
