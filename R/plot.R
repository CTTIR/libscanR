# Spectrum plotting
# -----------------------------------------------------------------------------

#' Plot a LIBS Spectrum
#'
#' The line breaks where adjacent wavelengths differ by more than five
#' median channel spacings. This heuristic may miss short gaps.
#'
#' @param x A [ls_spectrum()] object.
#' @param show_peaks Logical. Annotate detected peaks. Default `FALSE`.
#' @param show_elements Character vector of element symbols to highlight
#'   as dashed vertical lines from the configured reference. All matching rows
#'   in the displayed range are used; no persistent-line status is inferred.
#'   Default `NULL`.
#' @param normalize Logical. Divide intensity by its positive maximum before plotting.
#'   Default `FALSE`.
#' @param snr_threshold Numeric. SNR threshold for peak annotation when
#'   `show_peaks = TRUE`. Default 5.
#' @param ... Additional arguments (currently unused).
#'
#' @return A ggplot2 object.
#'
#' @examples
#' spec <- ls_simulate_spectrum(line_data = ls_demo_peaks(), seed = 1)
#' ls_plot_spectrum(spec)
#' # Element overlays require a configured reference; see ls_element_db().
#' @export
ls_plot_spectrum <- function(x, show_peaks = FALSE, show_elements = NULL,
                             normalize = FALSE, snr_threshold = 5, ...) {
  .validate_spectrum(x)
  .check_flag(normalize, "normalize")
  .check_flag(show_peaks, "show_peaks")
  inten <- .mean_intensity(x)
  divisor <- if (normalize && max(inten) > 0) max(inten) else 1
  inten <- inten / divisor

  df <- data.frame(wavelength_nm = x$wavelength, intensity = inten,
                   segment = .axis_segment(x$wavelength))

  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$wavelength_nm,
                                        y = .data$intensity)) +
    ggplot2::geom_line(ggplot2::aes(group = .data$segment), colour = "#2E86AB",
                       linewidth = 0.4) +
    ggplot2::labs(x = "Wavelength (nm)", y = "Intensity (a.u.)") +
    theme_libs()

  if (show_peaks) {
    pk <- ls_find_peaks(x, snr_threshold = snr_threshold)
    if (nrow(pk) > 0) {
      pk$intensity <- pk$intensity / divisor
      p <- p + ggplot2::geom_point(
        data = pk,
        ggplot2::aes(x = .data$wavelength_nm, y = .data$intensity),
        colour = "#A23B72", size = 1.5
      )
    }
  }

  if (length(show_elements) > 0L) {
    el <- ls_element_db(elements = show_elements,
                        range_nm = x$range_nm)
    if (nrow(el) > 0) {
      p <- p +
        ggplot2::geom_vline(data = el,
                            ggplot2::aes(xintercept = .data$wavelength_nm,
                                         colour = .data$element),
                            linetype = "dashed", alpha = 0.5) +
        .libs_discrete_colour(length(unique(el$element)), name = "Element")
    }
  }

  p
}

#' Overlay Multiple Spectra
#'
#' Plots multiple spectra on the same axes, optionally coloured by a grouping
#' variable. Each trace breaks at steps greater than five median channel
#' spacings, as in [ls_plot_spectrum()].
#'
#' @param dataset A [ls_dataset()] object.
#' @param color_by Character. Column in `sample_info` for colour mapping.
#'   Default `NULL`.
#' @param normalize Logical. Divide each spectrum by its positive maximum. Default `FALSE`.
#' @param alpha Numeric. Line alpha. Default 0.5.
#'
#' @return A ggplot2 object.
#'
#' @examples
#' ds <- ls_example_data("tissue")
#' # Three spectra from each of the five fictional tissue labels
#' keep <- unlist(lapply(split(seq_len(length(ds)), ds$sample_info$tissue),
#'                       utils::head, 3))
#' ls_plot_overlay(ds[keep], color_by = "tissue")
#' @export
ls_plot_overlay <- function(dataset, color_by = NULL, normalize = FALSE,
                            alpha = 0.5) {
  .validate_dataset(dataset)
  .check_flag(normalize, "normalize")
  .check_number(alpha, "alpha", min = 0, max = 1)
  wl <- dataset$wavelength
  segment <- .axis_segment(wl)
  rows <- lapply(seq_along(dataset$spectra), function(i) {
    s <- dataset$spectra[[i]]
    inten <- .mean_intensity(s)
    if (normalize && max(inten) > 0) inten <- inten / max(inten)
    sid <- dataset$sample_info$sample_id[i]
    data.frame(
      wavelength_nm = wl,
      intensity = inten,
      sample_id = sid,
      trace = segment + (i - 1L) * max(segment),
      stringsAsFactors = FALSE
    )
  })
  df <- do.call(rbind, rows)

  if (!is.null(color_by)) {
    if (!color_by %in% names(dataset$sample_info)) {
      cli::cli_abort("{.arg color_by} column {.val {color_by}} not found.")
    }
    lookup <- stats::setNames(
      as.character(dataset$sample_info[[color_by]]),
      dataset$sample_info$sample_id
    )
    df$group <- lookup[df$sample_id]
    p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$wavelength_nm,
                                          y = .data$intensity,
                                          group = .data$trace,
                                          colour = .data$group)) +
      ggplot2::geom_line(alpha = alpha, linewidth = 0.3) +
      ggplot2::labs(x = "Wavelength (nm)", y = "Intensity (a.u.)",
                    colour = color_by) +
      .libs_discrete_colour(length(unique(stats::na.omit(df$group))),
                            na.value = "grey50") +
      theme_libs()
  } else {
    p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$wavelength_nm,
                                          y = .data$intensity,
                                          group = .data$trace)) +
      ggplot2::geom_line(alpha = alpha, linewidth = 0.3,
                         colour = "#2E86AB") +
      ggplot2::labs(x = "Wavelength (nm)", y = "Intensity (a.u.)") +
      theme_libs()
  }
  p
}

#' Plot a Spectral Region in Detail
#'
#' Zooms into a specified wavelength range and annotates peaks when a user
#' reference is configured. With default `elements = NULL` and no reference,
#' the spectrum remains visible and a subtitle reports unavailable annotations.
#' Explicitly requesting element labels requires a configured reference.
#' Line breaks use the median spacing of the cropped axis, as in
#' [ls_plot_spectrum()].
#'
#' @param x A [ls_spectrum()] or [ls_dataset()] object.
#' @param min_nm Numeric. Minimum wavelength (nm).
#' @param max_nm Numeric. Maximum wavelength (nm).
#' @param elements Optional character vector. Element symbols to annotate.
#'   Default `NULL` (auto-detect top peaks).
#' @param snr_threshold Numeric. SNR threshold for peak detection. Default 5.
#'
#' @return A ggplot2 object.
#'
#' @examples
#' spec <- ls_simulate_spectrum(line_data = ls_demo_peaks(), seed = 1)
#' ls_plot_region(spec, 380, 410)
#' @export
ls_plot_region <- function(x, min_nm, max_nm, elements = NULL,
                           snr_threshold = 5) {
  if (inherits(x, "libs_dataset")) {
    cropped <- ls_crop(x, min_nm, max_nm)
    return(ls_plot_overlay(cropped))
  }
  .validate_spectrum(x)
  cropped <- ls_crop(x, min_nm, max_nm)

  pk <- ls_find_peaks(cropped, snr_threshold = snr_threshold)
  annotations_unavailable <- FALSE
  pk_id <- if (nrow(pk) > 0) {
    tryCatch(ls_identify_peaks(pk, elements = elements),
      libscan_reference_missing = function(e) {
        if (!is.null(elements)) rlang::cnd_signal(e)
        annotations_unavailable <<- TRUE
        pk
      })
  } else pk

  df <- data.frame(
    wavelength_nm = cropped$wavelength,
    segment = .axis_segment(cropped$wavelength),
    intensity = .mean_intensity(cropped)
  )
  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$wavelength_nm,
                                        y = .data$intensity)) +
    ggplot2::geom_line(ggplot2::aes(group = .data$segment), colour = "#2E86AB",
                       linewidth = 0.5) +
    ggplot2::labs(x = "Wavelength (nm)", y = "Intensity (a.u.)") +
    theme_libs()

  if (annotations_unavailable) {
    p <- p + ggplot2::labs(subtitle = "Atomic annotations unavailable: configure a user reference with ls_element_db().")
  }

  if (nrow(pk_id) > 0 && "element" %in% names(pk_id)) {
    pk_lab <- pk_id[!is.na(pk_id$element), ]
    if (nrow(pk_lab) > 0) {
      p <- p +
        ggplot2::geom_text(
          data = pk_lab,
          ggplot2::aes(x = .data$wavelength_nm,
                       y = .data$intensity,
                       label = paste0(.data$element,
                                      ifelse(.data$ionization == 2, " II", " I"))),
          vjust = -0.5, hjust = 0, size = 3, colour = "#A23B72"
        )
    }
  }
  p
}
