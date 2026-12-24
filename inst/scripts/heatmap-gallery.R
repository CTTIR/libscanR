# Run in the package root with libscanR, ComplexHeatmap and circlize installed.
library(libscanR)
x <- ls_simulate_scans()
key <- x$sample_info[c("sample_id", "series", "level", "pass")]
key$pass <- factor(key$pass)
d <- ls_discover(x, unit = "scan")
targets <- data.frame(element = c("Demo A", "Demo B", "Off peak"),
                      wavelength_nm = c(412, 414, 413))
p <- ls_probe_elements(x, d, targets)
h <- ls_heatmap_data(d, p, key, n_regions = 8)
acq <- ls_heatmap_data(d, p, key, order = "acquisition")
save_view <- function(data, view, file) {
  grDevices::png(file.path("man/figures", paste0("heatmap-", file, ".png")),
                 width = 1420, height = 960, res = 132, bg = "white")
  on.exit(grDevices::dev.off())
  built <- ComplexHeatmap::draw(ls_plot_heatmap(data, view))
  stopifnot(identical(ComplexHeatmap::column_order(built), data$metadata$unit_id))
}
save_view(h, "combined", "combined")
save_view(h, "distance", "distance")
save_view(acq, "overview", "overview")
