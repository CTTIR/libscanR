test_that("a local baseline uses detector segments and curved-grid differences", {
  w <- c(400, 400.05, 400.13, 400.19, 400.21, 400.28, 400.35)
  y <- c(3, -4, 0, 20, 7, 4, 3)
  s <- ls_spectrum(c(w, w + 20), c(y, y + 100))
  a <- ls_baseline(s, "median", radius = 2L)
  ext <- c(rev(y[1:2]), y, rev(y[6:7]))
  med <- vapply(1:7, function(i) median(ext[i:(i+4)]), numeric(1))
  expect_equal(a$baseline, c(med, med+100))
  ramp <- ls_spectrum(w, seq_along(w))
  expect_equal(ls_baseline(ramp, "median", radius = 2L)$baseline, c(2, 2:6, 6))
  # Independent, dense least-squares system for a single iteration.
  dx <- diff(w) / median(diff(w))
  D <- diff(diag(length(w))) / dx
  D <- 2 * diff(D) / (dx[-1] + dx[-length(dx)])
  target <- solve(diag(length(y)) + 2 * crossprod(D), y)
  b <- ls_baseline(s, "asls", lambda = 2, iterations = 1L)
  expect_equal(b$baseline, c(target, target + 100), tolerance = 1e-8)
  expect_false(isTRUE(all.equal(b$baseline, ls_baseline(s, "als", lambda=2, iterations=1)$baseline)))
})

test_that("post-aggregation background correction leaves signed line probes on input scale", {
  x <- ls_simulate_scans()
  lines <- data.frame(element = "X", wavelength_nm = 412)
  for (method in c("none", "median", "asls")) {
    d <- ls_discover(x, k = 2, unit = "scan", mode = "raw", baseline = method)
    means <- rowsum(x$intensity_matrix[x$sample_info$included, ], d$assignments$unit_id) / 12
    first <- ls_spectrum(x$wavelength, means[1, ])
    expected <- if (method == "none") means[1, ] else
      ls_baseline(first, method, iterations = 10L, radius = 20L)$intensity[1, ]
    expect_equal(unname(.discovery_matrix(d$input, "raw")[1, ]), unname(expected))
    p <- ls_probe_elements(x, d, lines)
    h <- ls_heatmap_data(d, p, order = "acquisition")
    expect_equal(h$baseline, method)
    g <- ls_plot_scan_pair(d, 1, 4, 412)
    expect_equal(g$data$contrast[c(1, nrow(g$data))], unname(h$elements[1, c(1, 4)]))
    expect_equal(sum(g$data$channel == "signal"), 6)
    expect_equal(sum(g$data$channel == "flank"), 8)
    expect_silent(ggplot2::ggplot_build(g))
    expect_silent(ggplot2::ggplot_build(ls_plot_scan_pair(d, 2, 1)))
    expect_equal(unname(ls_plot_scan_pair(d, 2, 1)$data$intensity),
                 c(unname(means[2, ]), unname(means[1, ])))
  }
})

test_that("stale distances, trees, matrices or channel tables cannot change a fit", {
  x <- ls_simulate_scans()
  d <- ls_discover(x, unit = "scan")
  expect_true(.check_discovery_state(unserialize(serialize(d, NULL))))
  a <- d
  a$tree$order <- rev(a$tree$order)
  expect_error(ls_heatmap_data(a), "unchanged")
  a <- d
  a$distances[1] <- a$distances[1] + 1
  expect_error(ls_embed(a, "pca"), "unchanged")
  a <- d
  a$channels$importance[2] <- NA
  expect_error(ls_plot_discovery(a), "unchanged")
  a <- d
  a$input$intensity[1, 3] <- 1e8
  expect_error(ls_plot_scan_pair(a, 1, 3), "unchanged")
  expect_error(ls_probe_elements(x, a, data.frame(element = "X", wavelength_nm = 412)), "unchanged")
  a <- d
  a$input$baseline <- "asls"
  expect_error(ls_heatmap_data(a), "unchanged")
})

test_that("unselected neighbouring lines can contaminate flanks", {
  w <- c(200:214, 231:242)
  x <- ls_dataset(lapply(1:5, function(i) ls_spectrum(w, i * w)))
  d <- ls_discover(x, mode = "raw")
  panel <- data.frame(element = c("A", "B"), wavelength_nm = c(207,210))
  p <- ls_probe_elements(x, d, panel, "A")
  expect_true(p$lines$flank_overlap)
  expect_true(p$lines$ambiguous)
  expect_false(p$lines$overlap)
  expect_false(ls_probe_elements(x, d, panel[1, ])$lines$flank_overlap)
  expect_error(ls_plot_scan_pair(d, 1, 1), "distinct")
  expect_error(ls_plot_scan_pair(d, 1, 2, 213), "gap")
  expect_error(ls_plot_scan_pair(d, 1, 2, 199), "outside_range")
  expect_error(ls_plot_scan_pair(d, 1, 2, 200), "incomplete")
  expect_equal(length(unique(ls_plot_scan_pair(d, 1, 2)$data$segment)), 2)
  expect_equal(range(ls_plot_scan_pair(d, 1, 2, 207)$data$wavelength_nm), c(200, 214))
})


test_that("a local probe cannot silently inherit a different reference, value or setting", {
  x <- ls_simulate_scans()
  d <- ls_discover(x, unit = "scan")
  probe <- function(w) ls_probe_elements(x, d, data.frame(element = "X", wavelength_nm = w))
  a <- probe(412)
  b <- probe(414)
  for (field in c("lines", "values", "summary")) {
    z <- a
    z[[field]] <- b[[field]]
    expect_error(ls_plot_elements(z), "consistent")
    expect_error(ls_heatmap_data(d, z), "consistent")
  }
  a$settings$half_width <- 2
  expect_error(ls_heatmap_data(d, a), "consistent")
  z <- ls_probe_elements(x, d, data.frame(element = c("A", "B"),
                                          wavelength_nm = x$wavelength[c(5, 4)]),
                         elements = "A", tolerance_nm = 0)
  expect_true(z$lines$overlap && z$lines$ambiguous)
})
