# PLS-DA Classification

Partial Least Squares Discriminant Analysis for class prediction.

## Usage

``` r
ls_plsda(
  dataset,
  grouping,
  n_components = 5,
  validation = "CV",
  validation_blocks = NULL
)
```

## Arguments

- dataset:

  A
  [`ls_dataset()`](https://cttir.github.io/libscanR/dev/reference/ls_dataset.md)
  object.

- grouping:

  Character. Column name in `sample_info` with class labels.

- n_components:

  Integer. Number of PLS latent variables. Default 5.

- validation:

  Character. `"CV"` (10-fold), `"LOO"`, or `"none"`. Default `"CV"`.
  Accuracy and predictions use held-out predictions for CV/LOO and
  fitted predictions only for `"none"`. Components are capped at the
  centred feature rank and training-sample bound of every fold. Every
  training fold must contain all classes.

- validation_blocks:

  Optional name of a column in `sample_info` for `validation = "CV"`.
  Leave one entire block out per fold, for example all repeated
  measurements from a specimen. Each block needs a distinct identifier
  across the dataset. With `NULL` the default uses sample-level folds,
  which may separate measurements from the same specimen. Accuracy
  weights each prediction equally. Unequal block sizes therefore give
  larger blocks more influence. Use independent data to assess
  generalisation.

## Value

An S3 object of class `libs_plsda` with elements `model`, `predictions`
(tibble with predicted/observed class), `confusion_matrix`, `accuracy`,
`class_labels`, `n_components`, `sample_info`, `feature_contract`, and
`evaluation_basis` (`"cross_validation"`, `"leave_one_block_out"`,
`"leave_one_out"`, or `"training"`). The fitted object retains the
`validation_blocks` column name if supplied. For CV,
`model$validation$segments` records the row indices held out per fold.

## Examples

``` r
ds <- ls_example_data("tissue")
# \donttest{
if (requireNamespace("pls", quietly = TRUE)) {
  plsda <- ls_plsda(ds, "tissue", n_components = 3, validation = "none")
  plsda$accuracy
}
#> [1] 0.58
# }
```
