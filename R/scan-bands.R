#' Compute, summarise and display scan contrasts
#'
#' Each band is the mean of the recorded channels inside its inclusive
#' wavelength limits. Subtract the average of the two flank means, giving
#' each flank equal weight even if the windows contain different numbers of
#' channels. This is a signed contrast in the original intensity units.
#' There is no interpolation, wavelength weighting, line identification or
#' clipping. Check instrument gaps and alignment before defining windows.
#'
#' @param x A [ls_read_scans()] dataset with one shot per file.
#' @param bands Named list of numeric vectors. Each has six increasing
#'   endpoints in nm giving the left background, signal and right background
#'   intervals in that order. Equal limits within a pair select one channel.
#' @param max_gap_nm Optional positive maximum permitted step in nm between
#'   successive recorded wavelengths from the first left-flank channel to
#'   the last right-flank channel, including the spaces between windows.
#'   Choose it from the instrument grid. With the default `NULL` only
#'   coverage of each window and the overall recorded range are checked.
#' @param values A table returned by `ls_scan_bands()`, optionally filtered.
#' @return `ls_scan_bands()` returns one row per acquisition and band,
#'   including the means, channel counts, background and signed `contrast`.
#'   `ls_scan_summary()` reports the number, mean, standard deviation, median
#'   and interquartile range of included positions in each scan and band.
#'   These describe technical variation. `ls_plot_scans()` returns a ggplot
#'   with excluded positions in grey and a common scale across panels.
#' @examples
#' files <- replicate(3, tempfile(fileext = ".spa"))
#' for (i in seq_along(files)) {
#'   writeLines(c("Wavelength 1-0", "400 -1", paste(401, i), "402 1"), files[i])
#' }
#' x <- ls_read_scans(files, 0:2, exclude = 0)
#' y <- ls_scan_bands(x, list(peak = c(400, 400, 401, 401, 402, 402)))
#' ls_scan_summary(y)
#' ls_plot_scans(y)
#' unlink(files)
#' @export
ls_scan_bands <- function(x, bands, max_gap_nm = NULL) {
  .validate_dataset(x)
  if (!is.null(max_gap_nm)) {
    .check_number(max_gap_nm, "max_gap_nm", min = 0)
    if (max_gap_nm == 0) cli::cli_abort("{.arg max_gap_nm} must be positive.")
  }
  keys <- c("sample_id", "series", "scan", "position", "included")
  if (!all(keys %in% names(x$sample_info)) ||
      any(vapply(x$spectra, function(s) s$n_shots != 1L, logical(1)))) {
    cli::cli_abort("Supply single-shot scan data from {.fn ls_read_scans}.")
  }
  if (!is.list(bands) || is.data.frame(bands) || !length(bands) ||
      is.null(names(bands)) || anyNA(names(bands)) ||
      any(!nzchar(trimws(names(bands)))) || anyDuplicated(names(bands))) {
    cli::cli_abort("Supply a list of uniquely named bands.")
  }
  parts <- lapply(names(bands), function(label) {
    limits <- bands[[label]]
    if (!is.numeric(limits) || is.complex(limits) || !is.null(dim(limits)) ||
        length(limits) != 6L || any(!is.finite(limits)) ||
        is.unsorted(limits) || any(diff(limits)[c(2, 4)] <= 0)) {
      cli::cli_abort("Band {.val {label}} needs six ordered limits with disjoint windows.")
    }
    channels <- lapply(c(1L, 3L, 5L), function(i) {
      which(x$wavelength >= limits[i] & x$wavelength <= limits[i + 1L])
    })
    if (any(lengths(channels) == 0L)) {
      cli::cli_abort("An interval for {.val {label}} contains no channels.")
    }
    if (limits[1] < min(x$wavelength) || limits[6] > max(x$wavelength)) {
      cli::cli_abort("Band {.val {label}} extends outside the recorded range.")
    }
    if (!is.null(max_gap_nm)) {
      span <- seq.int(min(channels[[1]]), max(channels[[3]]))
      wl <- x$wavelength[span]
      # Allow round-off when subtracting two nearby wavelengths.
      slack <- 8 * .Machine$double.eps * max(wl)
      if (any(diff(wl) > max_gap_nm + slack)) {
        cli::cli_abort("Band {.val {label}} crosses a wavelength gap larger than {.arg max_gap_nm}.")
      }
    }
    level <- lapply(channels, function(ix) unname(rowMeans(x$intensity_matrix[, ix, drop = FALSE])))
    background <- level[[1]] / 2 + level[[3]] / 2
    tibble::add_column(x$sample_info[, keys], band = label,
      n_left = length(channels[[1]]), n_signal = length(channels[[2]]),
      n_right = length(channels[[3]]), left = level[[1]], signal = level[[2]],
      right = level[[3]], background = background, contrast = level[[2]] - background)
  })
  out <- do.call(rbind, parts)
  .check_scan_table(out)
  out
}

.check_scan_table <- function(values) {
  key <- c("series", "scan", "position", "band")
  cols <- c(key, "included", "contrast")
  label <- function(z) (is.character(z) || is.factor(z)) &&
    all(nzchar(trimws(as.character(z))))
  whole <- function(z) is.numeric(z) && all(is.finite(z)) && all(z == trunc(z))
  if (!is.data.frame(values) || !nrow(values) || anyDuplicated(names(values)) ||
      !all(cols %in% names(values)) ||
      any(vapply(values[cols], function(z) !is.null(dim(z)), logical(1))) ||
      anyNA(values[cols]) || !label(values$series) || !label(values$band) ||
      !is.logical(values$included) || !is.numeric(values$contrast) ||
      any(!is.finite(values$contrast)) || !whole(values$scan) ||
      any(values$scan < 1) || !whole(values$position) || anyDuplicated(values[key])) {
    cli::cli_abort("Expected one finite contrast per series, scan, position and band.")
  }
  location <- key[1:3]
  fields <- c(location, "included")
  if ("sample_id" %in% names(values)) {
    if (!is.null(dim(values$sample_id)) || anyNA(values$sample_id) ||
        !label(values$sample_id)) {
      cli::cli_abort("Each acquisition needs a non-empty sample ID.")
    }
    fields <- c(fields, "sample_id")
  }
  acquisitions <- unique(values[fields])
  if (anyDuplicated(acquisitions[location]) ||
      ("sample_id" %in% fields && anyDuplicated(acquisitions$sample_id))) {
    cli::cli_abort("Acquisition IDs, positions and inclusion flags must agree across bands.")
  }
}

#' @rdname ls_scan_bands
#' @export
ls_scan_summary <- function(values) {
  .check_scan_table(values)
  groups <- split(values, lapply(values[c("series", "scan", "band")], function(z) {
    match(z, unique(z))
  }), drop = TRUE)
  out <- lapply(groups, function(g) {
    y <- g$contrast[g$included]
    tibble::tibble(series = g$series[1], scan = g$scan[1], band = g$band[1],
      n = length(y), excluded = nrow(g) - length(y),
      mean = if (length(y)) mean(y) else NA_real_, sd = stats::sd(y),
      median = stats::median(y), iqr = stats::IQR(y))
  })
  do.call(rbind, unname(out))
}

#' @rdname ls_scan_bands
#' @export
ls_plot_scans <- function(values) {
  .check_scan_table(values)
  values$contrast[!values$included] <- NA_real_
  ggplot2::ggplot(values, ggplot2::aes(x = factor(.data$position),
                                      y = factor(.data$scan), fill = .data$contrast)) +
    ggplot2::geom_tile(colour = "white", linewidth = 0.2) +
    ggplot2::facet_grid(series ~ band, scales = "free_y", space = "free_y") +
    ggplot2::scale_y_discrete(limits = rev) +
    ggplot2::scale_fill_gradient2(low = "#3B5790", mid = "#FBF9F1", high = "#AC3919",
                                  midpoint = 0, na.value = "#BEC4CB") +
    ggplot2::labs(x = "Position", y = "Scan", fill = "Contrast",
                  caption = if (any(!values$included)) "Grey marks excluded positions.") +
    theme_libs() + ggplot2::theme(panel.grid = ggplot2::element_blank())
}
