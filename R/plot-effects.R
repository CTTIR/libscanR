#' Inspect variation by source and acquisition pass
#'
#' @param x A result from [ls_scan_effects()].
#' @param view Choose the fraction of total variation by effect, PC scores in
#'   scan order, first component loadings by wavelength, or the progression
#'   across passes before and after removing the pass means. Pass order follows
#'   supplied factor levels or first occurrence for ordinary vectors.
#' @return A ggplot. Component axes are fitted separately for every displayed
#'   matrix. A zero component is drawn at zero. Omission dots on the shares
#'   chart are sensitivity checks, not confidence limits.
#' @examples
#' x <- ls_simulate_scans()
#' d <- ls_discover(x, unit = "scan")
#' first <- !duplicated(d$assignments$unit_id)
#' i <- match(d$assignments$sample_id[first], x$sample_info$sample_id)
#' m <- x$sample_info[i, ]
#' f <- ls_scan_effects(d, interaction(m$series, m$level), m$pass)
#' ls_plot_effects(f, "shares")
#' ls_plot_effects(f, "loadings")
#' @export
ls_plot_effects <- function(x, view = c("shares", "scores", "loadings", "adjusted")) {
  view <- match.arg(view)
  keys <- c("source", "pass", "residual")
  titles <- c("Source", "Pass", "Residual")
  palette <- c("#00736D", "#3266A0", "#AF521F")
  pieces <- c("design", "scores", "loadings", "shares", "comparison", "omissions")
  if (!is.list(x) || !all(vapply(x[pieces], is.data.frame, logical(1))) ||
      !identical(x$shares$effect, keys) || length(x$shares$share) != 3L ||
      any(!is.finite(x$shares$share)) || nrow(x$design) < 4L ||
      nrow(x$scores) != 3L * nrow(x$design) || nrow(x$comparison) != 2L * nrow(x$design)) {
    cli::cli_abort("Supply a result from {.fn ls_scan_effects}.")
  }
  sub <- sprintf("%d scans   /   %d sources   /   %d passes   /   %s",
                 nrow(x$design), nlevels(x$design$source), nlevels(x$design$pass), x$mode)
  base <- theme_libs(11) + ggplot2::theme(
    legend.position = "bottom", panel.grid.minor = ggplot2::element_blank(),
    plot.caption = ggplot2::element_text(hjust = 0, colour = "#476477"),
    plot.title = ggplot2::element_text(colour = "#13364B", face = "bold"))
  if (view == "shares") {
    z <- x$shares
    z$term <- factor(z$effect, levels = rev(keys), labels = rev(titles))
    o <- x$omissions
    points <- data.frame(
      term = rep(z$term, each = nrow(o)),
      value = as.vector(as.matrix(o[keys])))
    points <- points[is.finite(points$value), , drop = FALSE]
    note <- "Residual combines interaction and measurement error."
    if (nrow(points)) note <- paste("Dots omit one source or pass at a time.", note, sep = "\n")
    return(ggplot2::ggplot(z, ggplot2::aes(x = 100 * .data$share, y = .data$term)) +
      ggplot2::geom_col(ggplot2::aes(fill = .data$term), width = 0.55) +
      ggplot2::scale_fill_manual(values = rev(palette), guide = "none") +
      ggplot2::geom_point(data = points, ggplot2::aes(x = 100 * .data$value),
                          size = 2.5, colour = "#18334A", fill = "#FFFFFF",
                          shape = 21, alpha = 0.8) +
      ggplot2::geom_text(ggplot2::aes(label = sprintf("%.1f%%", 100 * .data$share)),
                         x = 113, hjust = 1, fontface = "bold", colour = "#13364B") +
      ggplot2::scale_x_continuous(breaks = seq(0, 100, 20), limits = c(0, 115),
                                   expand = ggplot2::expansion(add = c(2, 0))) +
      ggplot2::labs(title = "Variation across repeated scans", subtitle = sub,
                    x = "Share of centred sum of squares (%)", y = NULL, caption = note) + base)
  }
  if (view == "adjusted") {
    z <- x$comparison
    z$stage <- factor(z$stage, levels = unique(z$stage))
    return(ggplot2::ggplot(z, ggplot2::aes(.data$pass, .data$PC1, group = .data$source,
                                            colour = .data$source)) +
      ggplot2::geom_hline(yintercept = 0, colour = "#BECFD7") +
      ggplot2::geom_line(linewidth = 0.7) + ggplot2::geom_point(size = 2.5) +
      .libs_discrete_colour(nlevels(z$source), name = "Source") +
      ggplot2::facet_wrap(~stage, scales = "free_y") +
      ggplot2::labs(title = "Trajectories across passes", subtitle = sub,
        x = "Pass", y = "PC1 score",
        caption = paste("Independent axes and scales. Mean pass differences vanish by construction.",
                        "Acquisition order can still affect the remaining structure.", sep = "\n")) + base)
  }
  if (view == "scores") {
    z <- x$scores
    z$term <- factor(z$effect, levels = keys, labels = titles)
    return(ggplot2::ggplot(z, ggplot2::aes(x = .data$unit_id)) +
      ggplot2::geom_hline(yintercept = 0, colour = "#BECFD7") +
      ggplot2::geom_point(ggplot2::aes(y = .data$PC1, colour = "PC1"), size = 2.4) +
      ggplot2::geom_point(ggplot2::aes(y = .data$PC2, colour = "PC2"), size = 2.4, shape = 4) +
      ggplot2::scale_colour_manual(values = palette[1:2], name = NULL) +
      ggplot2::facet_wrap(~term, scales = "free_y", ncol = 1) +
      ggplot2::labs(title = "Effect scores in scan order", subtitle = sub,
        x = "Scan index", y = "Score", caption = "Components are fitted separately for each effect.") +
      base)
  }
  z <- x$loadings
  z$segment <- rep(.axis_segment(z$wavelength_nm[z$effect == "source"]), 3L)
  z$term <- factor(z$effect, levels = keys, labels = titles)
  ggplot2::ggplot(z, ggplot2::aes(.data$wavelength_nm, .data$PC1, group = .data$segment,
                                 colour = .data$term)) +
    ggplot2::geom_hline(yintercept = 0, colour = "#BECFD7") +
    ggplot2::geom_line(linewidth = 0.55) +
    ggplot2::scale_colour_manual(values = palette, guide = "none") +
    ggplot2::facet_wrap(~term, scales = "free_y", ncol = 1) +
    ggplot2::labs(title = "First component of each effect", subtitle = sub,
      x = "Wavelength (nm)", y = "Loading",
      caption = "Signs orient the components. Loading amplitudes are not line intensities.") + base
}
