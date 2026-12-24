#' Read a single ESAWIN ASCII spectrum
#'
#' Reads the two-column text variant with a `Wavelength` header and a
#' hyphenated channel identifier. Binary SPA files are unsupported. The axis
#' must be strictly increasing. Values retain their sign and original units.
#'
#' @param path Path to a single text export.
#' @param verbose Report the channel count.
#' @return A [ls_spectrum()] with the source file and channel code.
#' @examples
#' f <- tempfile(fileext = ".spa")
#' writeLines(c("Wavelength 1-0-1-1", "400 -1", "401 5"), f)
#' ls_read_esawin(f)
#' unlink(f)
#' @export
ls_read_esawin <- function(path, verbose = TRUE) {
  .check_input_file(path)
  .check_flag(verbose, "verbose")
  bytes <- readBin(path, "raw", n = file.size(path))
  if (any(bytes == as.raw(0))) {
    cli::cli_abort("Binary SPA data are unsupported in {.file {path}}.")
  }
  rows <- strsplit(rawToChar(bytes), "\n", fixed = TRUE)[[1]]
  if (length(rows) < 3L ||
      !grepl("^Wavelength[[:blank:]]+[0-9]+(-[0-9]+)+[[:space:]]*$",
             rows[1], useBytes = TRUE)) {
    cli::cli_abort("Expected an ESAWIN ASCII header and data in {.file {path}}.")
  }
  fields <- strsplit(trimws(rows[-1L]), "[[:blank:]]+", perl = TRUE)
  if (any(lengths(fields) != 2L)) {
    cli::cli_abort("Expected exactly two columns in {.file {path}}.")
  }
  xy <- matrix(suppressWarnings(as.numeric(unlist(fields, use.names = FALSE))),
               nrow = 2L)
  if (any(!is.finite(xy)) || is.unsorted(xy[1, ], strictly = TRUE)) {
    cli::cli_abort("Expected finite values and increasing wavelengths in {.file {path}}.")
  }
  meta <- list(sample_id = tools::file_path_sans_ext(basename(path)),
               source_file = path, format = "ESAWIN ASCII",
               channel_code = sub("^Wavelength[[:blank:]]+", "", trimws(rows[1])))
  spec <- ls_spectrum(xy[1, ], xy[2, ], metadata = meta)
  if (verbose) cli::cli_inform("Read {spec$n_channels} ESAWIN channels.")
  spec
}

#' Import repeated scans in acquisition order
#'
#' Supply one single-shot file per position, in verified acquisition order
#' within each series. The first file in each series starts scan 1. Scan
#' numbers restart for each series. No ordering is inferred from filenames.
#' An incomplete scan is an error. Verify the file manifest independently,
#' as counts alone cannot detect a missing file replaced by an extra file.
#'
#' @param files Character vector of distinct paths accepted by [ls_read_auto()].
#' @param positions Distinct integer labels in the order visited in one scan.
#' @param series One character label or one per file.
#' @param exclude Position labels to retain with `included = FALSE`.
#' @return A [ls_dataset()] with one row per file in `sample_info`. Sample IDs
#'   identify acquisitions, not independent samples. They combine the series
#'   label and the file stem. The original source ID remains in `source_id`.
#' @examples
#' f <- replicate(2, tempfile(fileext = ".spa"))
#' for (p in f) writeLines(c("Wavelength 1-0", "400 -2", "401 5"), p)
#' ds <- ls_read_scans(f, positions = 0:1, exclude = 0)
#' ds$sample_info
#' unlink(f)
#' @export
ls_read_scans <- function(files, positions, series = "run", exclude = integer()) {
  if (!is.character(files) || !length(files) || !is.null(dim(files)) ||
      anyNA(files) || any(!nzchar(files)) || any(dir.exists(files)) ||
      anyDuplicated(normalizePath(files, mustWork = TRUE))) {
    cli::cli_abort("Provide distinct file paths in acquisition order.")
  }
  n <- length(files)
  if (!is.character(series) || !is.null(dim(series)) ||
      !length(series) %in% c(1L, n) || anyNA(series) || any(!nzchar(trimws(series)))) {
    cli::cli_abort("Provide one series label or one per file.")
  }
  series <- unname(rep_len(series, n))
  valid <- function(v) is.numeric(v) && !is.complex(v) && is.null(dim(v)) &&
    all(is.finite(v)) && all(v == trunc(v)) && !anyDuplicated(v)
  if (!length(positions) || !valid(positions) || !valid(exclude) ||
      !all(exclude %in% positions) || all(positions %in% exclude)) {
    cli::cli_abort("Use distinct integer positions and exclude only a proper subset.")
  }
  width <- length(positions)
  if (any(table(series) %% width != 0)) {
    cli::cli_abort("Incomplete scan. Check the files and positions for each series.")
  }
  order_in_series <- stats::ave(seq_len(n), series, FUN = seq_along) - 1L
  position <- positions[order_in_series %% width + 1L]
  stems <- tools::file_path_sans_ext(basename(files))
  ids <- paste(series, stems, sep = "__")
  if (anyDuplicated(ids)) cli::cli_abort("Use unique file stems within each series.")
  specs <- lapply(files, ls_read_auto, verbose = FALSE)
  if (any(vapply(specs, function(s) s$n_shots != 1L, logical(1)))) {
    cli::cli_abort("Expected one shot per file.")
  }
  source_ids <- vapply(specs, function(s) {
    .sample_id(s$metadata[["sample_id"]], allow_missing = FALSE)
  }, character(1), USE.NAMES = FALSE)
  info <- tibble::tibble(
    sample_id = ids, source_id = source_ids,
    file = basename(files), series = series,
    scan = order_in_series %/% width + 1L, position = position,
    included = !position %in% exclude
  )
  for (i in seq_along(specs)) {
    specs[[i]]$metadata$sample_id <- ids[i]
  }
  ls_dataset(specs, info)
}

#' Tidy spectral channels without averaging shots
#'
#' @param x A [ls_dataset()].
#' @param range_nm Optional inclusive pair of lower and upper wavelengths.
#' @return A tibble keyed by `sample_id`, `shot` and `wavelength_nm`, with
#'   `intensity` in the input units. Join to `x$sample_info` by `sample_id`.
#' @examples
#' x <- ls_dataset(list(ls_spectrum(400:403, c(0, 3, 5, -1))))
#' ls_tidy_spectra(x, c(401, 403))
#' @export
ls_tidy_spectra <- function(x, range_nm = NULL) {
  .validate_dataset(x)
  wl <- x$wavelength
  keep <- rep(TRUE, length(wl))
  if (!is.null(range_nm)) {
    if (!is.numeric(range_nm) || is.complex(range_nm) || !is.null(dim(range_nm)) ||
        length(range_nm) != 2L || any(!is.finite(range_nm)) || diff(range_nm) < 0) {
      cli::cli_abort("Provide an ordered pair of finite wavelength limits.")
    }
    keep <- wl >= range_nm[1] & wl <= range_nm[2]
    if (!any(keep)) cli::cli_abort("No channels within the selected range.")
  }
  shots <- vapply(x$spectra, function(s) s$n_shots, integer(1))
  values <- lapply(x$spectra, function(s) as.vector(t(s$intensity[, keep, drop = FALSE])))
  tibble::tibble(
    sample_id = rep(x$sample_info$sample_id, times = shots * sum(keep)),
    shot = rep(sequence(shots), each = sum(keep)),
    wavelength_nm = rep(wl[keep], sum(shots)),
    intensity = unlist(values, use.names = FALSE)
  )
}
