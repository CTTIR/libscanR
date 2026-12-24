# Source this file and call scan_gallery("figures") with an installed libscanR.
# Set interactive = TRUE to add a portable Plotly surface (requires Pandoc).
scan_gallery <- function(directory, interactive = FALSE, seed = 42) {
  if (!dir.exists(directory)) dir.create(directory, recursive = TRUE)
  stopifnot(dir.exists(directory))
  d <- libscanR::ls_simulate_scans(seed)
  m <- d$sample_info
  k <- m$included & m$series == "Run A"
  a <- c(411.50, 411.75, 411.90, 412.10, 412.25, 412.50)
  v <- libscanR::ls_scan_bands(d, list("412 nm" = a, "414 nm" = a + 2), max_gap_nm = .025)
  fit <- libscanR::ls_fit_profile(d, m$sample_id[k & m$level == "Strong"],
    m$sample_id[k & m$level == "Blank"], c(412, 414), half_width = 10)
  pca <- libscanR::ls_pca(d[m$included], n_components = 3, scale = FALSE)
  held <- m$series == "Run B" & m$included
  scores <- cbind(m[held, ], libscanR::ls_score_profile(d[held], fit)[-1])
  colours <- c(Blank = "#576D82", Check = "#00766F", Strong = "#AD480F")
  transfer <- ggplot2::ggplot(scores, ggplot2::aes(position, net, colour = level)) +
    ggplot2::geom_hline(yintercept = c(0, 35, 100), colour = "#A7B3BB", linetype = 2) +
    ggplot2::geom_line(linewidth = .7) + ggplot2::geom_point(size = 2) +
    ggplot2::scale_x_continuous(breaks = c(1, 4, 8, 12)) +
    ggplot2::facet_wrap(~pass, labeller = ggplot2::label_both) +
    ggplot2::scale_colour_manual(values = colours) +
    ggplot2::labs(x = "Position", y = "Net profile score", colour = "Material",
                  caption = "Dashed lines mark nominal levels. Only Run A contributed to the template.") +
    libscanR::theme_libs() + ggplot2::theme(legend.position = "bottom")
  views <- list(
    traces = libscanR::ls_plot_scan_spectra(d, "level"),
    map = libscanR::ls_plot_scans(v),
    variation = libscanR::ls_plot_scan_trends(v),
    template = libscanR::ls_plot_profile(fit),
    transfer = transfer,
    scores = libscanR::ls_plot_pca(pca, color_by = "series", ellipses = FALSE),
    loadings = libscanR::ls_plot_loadings(pca, pc = 1, n_top = 0),
    variance = libscanR::ls_plot_scree(pca)
  )
  titles <- c("Two peaks on a rising continuum", "Run B picks up interference near 414 nm",
              "Position spread and scan medians", "The two windows of the fitted template",
              "The same material gives a different response on each pass",
              "Both simulated runs contain the same materials",
              "Which channels drive the first component?", "Variance across three components")
  for (i in seq_along(views)) {
    name <- names(views)[i]
    plot <- views[[i]] +
      ggplot2::labs(title = titles[i], tag = sprintf("LIBS   /   SIMULATED SCANS     %02d", i)) +
      ggplot2::theme(
        plot.tag = ggplot2::element_text(size = 10, hjust = 0, face = "bold", colour = "#007368",
                                         margin = ggplot2::margin(b = 7)),
        plot.tag.position = "top",
        plot.title = ggplot2::element_text(size = 16, face = "bold", colour = "#102E46",
                                           margin = ggplot2::margin(b = 9)),
        plot.title.position = "plot", plot.caption = ggplot2::element_text(colour = "#375468", size = 10),
        strip.background = ggplot2::element_rect(fill = "#E6F1F4", colour = NA),
        strip.text = ggplot2::element_text(colour = "#173C51", face = "bold", size = 11),
        plot.margin = ggplot2::margin(14, 22, 14, 12))
    ggplot2::ggsave(file.path(directory, paste0("scan-", name, ".png")), plot = plot,
      width = 9, height = c(5.7, 5.4, 5.4, 4.3, 4.7, 4.5, 4.5, 4.5)[i], dpi = 155, bg = "white")
  }
  if (interactive) {
    if (!requireNamespace("plotly", quietly = TRUE) || !requireNamespace("htmlwidgets", quietly = TRUE))
      stop("Install plotly and htmlwidgets to save the interactive surface.")
    z <- subset(v, series == "Run B" & included & band == "414 nm")
    surface <- plotly::plot_ly(x = 1:12, y = 1:9, z = matrix(z$contrast, 9, byrow = TRUE),
      type = "surface", colorscale = "Viridis", colorbar = list(title = "Contrast"),
      hovertemplate = "Scan %{y}<br>Position %{x}<br>Contrast %{z:.2f}<extra></extra>")
    surface <- plotly::layout(surface,
      title = list(text = "Simulated Run B  /  414 nm", font = list(size = 17)),
      margin = list(t = 70, r = 30, b = 40, l = 30),
      scene = list(aspectmode = "manual", aspectratio = list(x = 1.35, y = 1, z = 0.75),
                   camera = list(eye = list(x = 1.4, y = -1.6, z = 1.2)),
                   xaxis = list(title = "Position"), yaxis = list(title = "Scan"),
                   zaxis = list(title = "Signed contrast")))
    stage <- tempfile("surface-")
    dir.create(stage)
    on.exit(unlink(stage, recursive = TRUE), add = TRUE)
    file <- file.path(stage, "scan-surface.html")
    htmlwidgets::saveWidget(surface, file,
                            selfcontained = TRUE, title = "Simulated scans at 414 nm")
    if (!file.copy(file, directory, overwrite = TRUE)) stop("Unable to save gallery surface.")
  }
  invisible(views)
}
