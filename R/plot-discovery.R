#' View a label-free full-spectrum partition
#'
#' @param discovery A result of [ls_discover()].
#' @param type PCA display, ranked wavelengths, cluster mean spectra or
#'   candidate silhouette widths.
#' @return A ggplot. Colours identify the same fitted groups within a run.
#'   The spectra panel uses the representation selected in [ls_discover()].
#' @examples
#' d <- ls_discover(ls_simulate_scans(), unit = "scan")
#' ls_plot_discovery(d, "regions")
#' @export
ls_plot_discovery <- function(discovery, type = c("scores", "regions", "spectra", "silhouette")) {
  type <- match.arg(type)
  d <- discovery
  if (!is.list(d) || !is.data.frame(d$scores) || !is.data.frame(d$regions) ||
      !is.data.frame(d$diagnostics) || !is.matrix(d$centres)) {
    cli::cli_abort("Supply a result from {.fn ls_discover}.")
  }
  .check_discovery_state(d)
  subtitle <- sprintf("%d units  /  %s  /  %d groups", nrow(d$scores), d$mode, d$k)
  if (d$baseline != "none") subtitle <- paste(subtitle, d$baseline, sep = " / ")
  base <- theme_libs(11) + ggplot2::theme(legend.position = "bottom",
    plot.title = ggplot2::element_text(colour = "#13364B", face = "bold"))
  if (type == "scores") {
    labels <- sprintf("PC%d (%.1f%%)", 1:2, 100 * d$variance_explained)
    return(ggplot2::ggplot(d$scores, ggplot2::aes(.data$PC1, .data$PC2, colour = .data$cluster)) +
      ggplot2::geom_point(size = 2.6, alpha = 0.8) +
      .libs_discrete_colour(d$k, name = "Group") +
      ggplot2::labs(title = "Full-spectrum groups", subtitle = subtitle,
                    x = labels[1], y = labels[2]) + base)
  }
  if (type == "silhouette") {
    return(ggplot2::ggplot(d$diagnostics, ggplot2::aes(.data$k, .data$silhouette)) +
      ggplot2::geom_hline(yintercept = 0, colour = "#9CAFB8") +
      ggplot2::geom_col(ggplot2::aes(fill = .data$k == d$k), width = 0.65) +
      ggplot2::scale_fill_manual(values = c("FALSE" = "#9DBBCC", "TRUE" = "#006C66"), guide = "none") +
      ggplot2::scale_x_continuous(breaks = d$diagnostics$k) +
      ggplot2::labs(title = "Partition separation", subtitle = subtitle,
        x = "Number of groups", y = "Mean silhouette") + base)
  }
  if (type == "regions") {
    z <- utils::head(d$regions, 12L)
    if (!nrow(z)) cli::cli_abort("No separating wavelengths to display.")
    z$label <- factor(z$rank, levels = rev(z$rank),
                      labels = rev(paste0(z$rank, "   /   ", format(z$wavelength_nm, digits = 9))))
    return(ggplot2::ggplot(z, ggplot2::aes(100 * .data$importance, .data$label)) +
      ggplot2::geom_col(width = 0.68, fill = "#00736D") +
      ggplot2::labs(title = "Channels separating the groups", subtitle = subtitle,
        x = "Share of total spectral variation (%)", y = "Rank  /  nm") + base)
  }
  w <- d$channels$wavelength_nm
  z <- data.frame(w = rep(w, d$k), value = as.vector(t(d$centres)),
                  cluster = factor(rep(seq_len(d$k), each = length(w))),
                  segment = rep(.axis_segment(w), d$k))
  ggplot2::ggplot(z, ggplot2::aes(.data$w, .data$value, colour = .data$cluster,
                                 group = interaction(.data$cluster, .data$segment))) +
    ggplot2::geom_line(linewidth = 0.6) +
    .libs_discrete_colour(d$k, name = "Group") +
    ggplot2::labs(title = "Cluster mean spectra", subtitle = subtitle,
      x = "Wavelength (nm)", y = if (d$mode == "shape") "Normalised intensity" else "Intensity") + base
}
