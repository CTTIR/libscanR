#' Inspect signed channel values and repeated scan variation
#'
#' Keep position-level observations visible before averaging. A high count
#' of equal minima may arise from rounding, truncation or a genuine flat
#' signal. This diagnostic never changes values or inclusion flags.
#'
#' @param x A single-shot dataset with scan metadata as in [ls_read_scans()].
#' @param range_nm Two inclusive limits for the displayed or inspected region.
#'   The default uses all channels.
#' @param group A sample information column for grouping included spectra.
#' @param max_gap_nm Maximum step for joining adjacent channels with a line.
#'   By default, five times the median positive step of the complete grid.
#'   Check this heuristic for instruments with variable resolution.
#' @param values A table from [ls_scan_bands()].
#' @return `ls_scan_qc()` returns a row per acquisition, including excluded
#'   ones, reporting channel count, signed range, mean, count of negative
#'   values and count and fraction of channels at the exact minimum.
#'   `ls_plot_scan_spectra()` plots medians and the central half of the
#'   included readings by group. `ls_plot_scan_trends()` shows all included
#'   positions, medians and interquartile ranges for each scan and band.
#'   Plots are ggplot objects. Both spreads describe technical variation.
#' @examples
#' d <- ls_simulate_scans()
#' head(ls_scan_qc(d, c(411.50, 411.75)))
#' ls_plot_scan_spectra(d, "level")
#' bands <- list(A = c(411.5, 411.75, 411.9, 412.1, 412.25, 412.5))
#' ls_plot_scan_trends(ls_scan_bands(d, bands))
#' @export
ls_scan_qc <- function(x, range_nm = NULL) {
  ix <- .scan_region(x, range_nm)
  y <- x$intensity_matrix[, ix, drop = FALSE]
  lo <- apply(y, 1, min)
  counts <- rowSums(y == lo)
  keys <- c("sample_id", "series", "scan", "position", "included")
  tibble::add_column(x$sample_info[keys], channels = ncol(y),
    minimum = unname(lo), maximum = unname(apply(y, 1, max)),
    mean = unname(rowMeans(y)), negative = unname(rowSums(y < 0)),
    at_min = unname(counts), fraction_at_min = unname(counts / ncol(y)))
}

.scan_region <- function(x, range_nm) {
  .validate_dataset(x)
  m <- x$sample_info
  if (any(vapply(x$spectra, function(s) s$n_shots != 1L, logical(1)))) {
    cli::cli_abort("Supply single-shot scan data from {.fn ls_read_scans}.")
  }
  m$contrast <- 0
  m$band <- "region"
  .check_scan_table(m)
  w <- x$wavelength
  if (is.null(range_nm)) return(seq_along(w))
  .check_numeric_vector(range_nm, "range_nm", 2L)
  if (length(range_nm) != 2L || diff(range_nm) < 0 ||
      range_nm[1] < min(w) || range_nm[2] > max(w)) {
    cli::cli_abort("Specify ordered limits inside the recorded range.")
  }
  ix <- which(w >= range_nm[1] & w <= range_nm[2])
  if (!length(ix)) cli::cli_abort("No recorded channels in this region.")
  ix
}

#' @rdname ls_scan_qc
#' @export
ls_plot_scan_spectra <- function(x, group = "series", range_nm = NULL, max_gap_nm = NULL) {
  ix <- .scan_region(x, range_nm)
  if (!is.character(group) || length(group) != 1L || is.na(group) ||
      !group %in% names(x$sample_info)) {
    cli::cli_abort("Select one existing sample information column.")
  }
  label <- x$sample_info[[group]]
  ok <- x$sample_info$included
  if (!any(ok) || !is.atomic(label) || !is.null(dim(label)) ||
      anyNA(label[ok]) || any(!nzchar(trimws(as.character(label[ok]))))) {
    cli::cli_abort("Included spectra need non-missing group labels.")
  }
  if (is.null(max_gap_nm)) max_gap_nm <- 5 * stats::median(diff(x$wavelength))
  .check_number(max_gap_nm, "max_gap_nm", min = .Machine$double.eps)
  w <- x$wavelength[ix]
  run <- cumsum(c(TRUE, diff(w) > max_gap_nm + 8 * .Machine$double.eps * max(w)))
  blocks <- split(which(ok), factor(label[ok], levels = unique(label[ok])))
  df <- do.call(rbind, lapply(seq_along(blocks), function(i) {
    y <- x$intensity_matrix[blocks[[i]], ix, drop = FALSE]
    q <- vapply(seq_along(ix), function(j)
      stats::quantile(y[, j], c(.25, .5, .75), names = FALSE), numeric(3))
    data.frame(w = w, lower = q[1, ], mid = q[2, ], upper = q[3, ],
               label = names(blocks)[i], run = run)
  }))
  df$label <- factor(df$label, levels = names(blocks))
  df$segment <- interaction(df$label, df$run, drop = TRUE)
  solo <- !duplicated(df$segment) & !duplicated(df$segment, fromLast = TRUE)
  ggplot2::ggplot(df, ggplot2::aes(x = .data$w, y = .data$mid, group = .data$segment)) +
    ggplot2::geom_ribbon(data = df[!solo, ], ggplot2::aes(ymin = .data$lower, ymax = .data$upper),
                         fill = "#84C7BF", alpha = 0.62) +
    ggplot2::geom_line(data = df[!solo, ], colour = "#104B69", linewidth = 0.65) +
    ggplot2::geom_pointrange(data = df[solo, ], ggplot2::aes(ymin = .data$lower, ymax = .data$upper),
                             colour = "#104B69") +
    ggplot2::facet_wrap(~label, ncol = 1) +
    ggplot2::labs(x = "Wavelength (nm)", y = "Intensity", caption =
      "Median and interquartile range across included readings.") +
    theme_libs(11)
}

#' @rdname ls_scan_qc
#' @export
ls_plot_scan_trends <- function(values) {
  .check_scan_table(values)
  d <- values[values$included, ]
  if (!nrow(d)) cli::cli_abort("No positions are included.")
  ggplot2::ggplot(d, ggplot2::aes(.data$scan, .data$contrast)) +
    ggplot2::geom_hline(yintercept = 0, linetype = 2, colour = "#9AA9B6") +
    ggplot2::geom_point(colour = "#286681", size = 1.6, alpha = 0.38,
                        position = ggplot2::position_jitter(width = 0.18, height = 0, seed = 1L)) +
    ggplot2::stat_summary(ggplot2::aes(group = .data$scan), fun = stats::median,
      fun.min = function(y) stats::quantile(y, 0.25), fun.max = function(y) stats::quantile(y, 0.75),
      geom = "pointrange", colour = "#9D3A14", linewidth = 0.8, shape = 18) +
    ggplot2::facet_grid(series ~ band) +
    ggplot2::scale_x_continuous(breaks = if (length(unique(d$scan)) <= 12) sort(unique(d$scan))
      else function(z) unique(round(pretty(z)))) +
    ggplot2::labs(x = "Scan", y = "Signed contrast",
      caption = "Blue points show included positions. Diamonds and bars show medians and interquartile ranges.") +
    theme_libs(11)
}
