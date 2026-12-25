# From the package root after installation. Only fictional scans are used.
library(libscanR)
x <- ls_simulate_scans(42)
d <- ls_discover(x, unit = "scan", mode = "shape")
u <- d$assignments[!duplicated(d$assignments$unit_id), ]
m <- x$sample_info[match(u$sample_id, x$sample_info$sample_id), ]
f <- ls_scan_effects(d, interaction(m$series, m$level), m$pass)
e <- ls_embed(d, methods = c("pca", "mds"), seed = 42)
save_view <- function(name, plot, height) {
  ggplot2::ggsave(file.path("man/figures", paste0("effects-", name, ".png")),
                  plot, width = 9.6, height = height, dpi = 135, bg = "white")
}
save_view("pca-mds", ls_plot_embedding(e, ncol = 2), 5.3)
save_view("shepard", ls_plot_shepard(d, e), 4.5)
save_view("shares", ls_plot_effects(f), 3.8)
save_view("pair", ls_plot_scan_pair(d, 1, 7, 412), 4.8)
