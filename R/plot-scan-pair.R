#' Compare two input spectra or scan means behind a discovery
#'
#' Follow two unit IDs back to the intensities supplied to [ls_discover()].
#' A discovery-only baseline or shape transformation never enters the
#' intensities here. This allows direct comparison with [ls_probe_elements()].
#' Earlier preprocessing applied to the dataset itself is retained.
#'
#' @param discovery An unchanged result from [ls_discover()].
#' @param a,b Distinct integer unit IDs from `discovery$scores$unit_id`.
#' @param center_nm Optional positive target on the recorded axis in nm.
#'   With `NULL` display the full range. For a line use its observed
#'   centre on the instrument grid. Ties use the lower wavelength.
#' @param half_width Nonnegative integer signal half-width in channels.
#'   Use the same setting as for [ls_probe_elements()].
#' @param max_gap_nm Largest allowed spacing in a window or drawn line.
#'   Defaults to five times the median step.
#' @return A ggplot. Plot data include unit IDs, input intensities,
#'   detector segments and, for local comparisons, flank estimates
#'   and signed contrasts. Local dashed lines connect the flank means.
#'   The signed contrast is the mean in the highlighted channels minus
#'   the estimated baseline. It can be negative even at the higher signal.
#' @examples
#' d <- ls_discover(ls_simulate_scans(), unit = "scan")
#' ls_plot_scan_pair(d, 1, 4)
#' ls_plot_scan_pair(d, 1, 4, center_nm = 412)
#' @export
ls_plot_scan_pair <- function(discovery, a, b, center_nm = NULL, half_width = 1L,
                              max_gap_nm = NULL) {
  d <- discovery
  .check_discovery_state(d)
  n <- nrow(d$scores)
  .check_number(a, "a", min = 1, max = n, integer = TRUE)
  .check_number(b, "b", min = 1, max = n, integer = TRUE)
  if (a == b) cli::cli_abort("Select two distinct units.")
  wl <- d$channels$wavelength_nm
  if (is.null(max_gap_nm)) max_gap_nm <- 5 * stats::median(diff(wl))
  .check_number(max_gap_nm, "max_gap_nm", min = .Machine$double.eps)
  .check_number(half_width, "half_width", min = 0, max = length(wl), integer = TRUE)
  segment <- cumsum(c(1L, diff(wl) > max_gap_nm + 8 * .Machine$double.eps * wl[-1]))
  ix <- seq_along(wl)
  local <- !is.null(center_nm)
  if (local) {
    .check_number(center_nm, "center_nm", min = .Machine$double.eps)
    info <- .probe_support(data.frame(observed_nm = center_nm), wl,
                           numeric(), half_width, max_gap_nm, Inf)
    if (info$status != "ok") {
      cli::cli_abort("Cannot draw the requested window ({info$status}).")
    }
    j <- info$channel
    radius <- 3 * half_width + 1
    ix <- which(segment == segment[j] & abs(ix - j) <= max(8, 2 * radius))
    centre <- abs(ix - j) <= half_width
    offset <- seq.int(2 * half_width + 1, radius)
    left <- ix %in% (j - offset)
    right <- ix %in% (j + offset)
    x1 <- mean(wl[ix[left]])
    x2 <- mean(wl[ix[right]])
  }
  measure <- function(id, key) {
    sel <- d$assignments$unit_id == id
    y <- colMeans(d$input$intensity[sel, ix, drop = FALSE])
    z <- data.frame(unit_id = id, sample_id = d$scores$sample_id[id], key = key,
                    wavelength_nm = wl[ix], intensity = y, segment = segment[ix])
    if (local) {
      y1 <- mean(y[left])
      y2 <- mean(y[right])
      z$baseline <- y1 + (y2 - y1) * (z$wavelength_nm - x1) / (x2 - x1)
      z$contrast <- mean(y[centre]) - mean(z$baseline[centre])
      z$channel <- ifelse(centre, "signal", ifelse(left | right, "flank", "other"))
      if (any(!is.finite(z$baseline)) || !is.finite(z$contrast[1])) {
        cli::cli_abort("Non-finite local contrast. Inspect the input scale.")
      }
    }
    z
  }
  z <- rbind(measure(a, "A"), measure(b, "B"))
  g <- ggplot2::ggplot(z, ggplot2::aes(.data$wavelength_nm, .data$intensity,
                      colour = .data$key, group = interaction(.data$key, .data$segment)))
  subtitle <- "Input intensity before discovery transformations"
  if (local) {
    delta <- z$contrast[c(1L, nrow(z))]
    subtitle <- sprintf("Channel %.6g nm   /   signed contrasts   A %.4g   B %.4g", wl[j],
                        delta[1], delta[2])
    flank <- data.frame(key = c("A", "B"), x = x1, end = x2,
      y = c(mean(z$intensity[z$key == "A" & rep(left, 2)]),
            mean(z$intensity[z$key == "B" & rep(left, 2)])),
      last = c(mean(z$intensity[z$key == "A" & rep(right, 2)]),
               mean(z$intensity[z$key == "B" & rep(right, 2)])))
    g <- g + ggplot2::annotate("rect", xmin = mean(wl[j - half_width - 0:1]),
      xmax = mean(wl[j + half_width + 0:1]), ymin = -Inf, ymax = Inf,
      fill = "#008279", alpha = .10) +
      ggplot2::geom_segment(data = flank, inherit.aes = FALSE,
        ggplot2::aes(x = .data$x, y = .data$y, xend = .data$end, yend = .data$last,
                     colour = .data$key), linetype = 2, linewidth = .65) +
      ggplot2::geom_point(size = 1.65)
  }
  g + ggplot2::geom_line(linewidth = .65) +
    ggplot2::scale_colour_manual(values = c(A = "#006E68", B = "#B44D12"),
      labels = paste(c("A", "B"), d$scores$sample_id[c(a, b)]), name = NULL) +
    ggplot2::labs(title = if (d$unit == "scan") "Scan means" else "Individual spectra",
                  subtitle = subtitle, x = "Wavelength (nm)", y = "Input intensity") +
    theme_libs(11) + ggplot2::theme(legend.position = "bottom")
}
