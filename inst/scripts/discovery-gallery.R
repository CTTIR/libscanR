# Run from the package root with the current package installed.
library(libscanR)
x <- ls_simulate_scans(seed = 42)
d <- ls_discover(x, unit = "scan")
lines <- data.frame(element = c("Demo A", "Demo B", "Off peak"),
                    wavelength_nm = c(412, 414, 413))
p <- ls_probe_elements(x, d, lines)
views <- list(groups = ls_plot_discovery(d), ranking = ls_plot_discovery(d, "regions"),
              contrasts = ls_plot_elements(p))
for (nm in names(views)) {
  ggplot2::ggsave(file.path("man/figures", paste0("discovery-", nm, ".png")),
                  views[[nm]], width = 7.6, height = 4.1, dpi = 135, bg = "white")
}

# The six-view gallery additionally requires all four optional engines.
engines <- c("Rtsne", "uwot", "songR", "sorenR")
if (all(vapply(engines, requireNamespace, logical(1), quietly = TRUE))) {
  positions <- ls_discover(x, unit = "spectrum")
  methods <- c("pca", "mds", "tsne", "umap", "song", "soren")
  views <- ls_embed(positions, methods = methods, seed = 42)
  ggplot2::ggsave("man/figures/discovery-maps.png",
    ls_plot_embedding(views, ncol = 2), width = 8, height = 12,
    dpi = 135, bg = "white")
} else {
  message("Install all four optional engines to rebuild the map comparison.")
}
