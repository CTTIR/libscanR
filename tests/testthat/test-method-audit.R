test_that("signed SNIP subtracts a negative continuum without folding the data", {
  y <- c(-5, -5, -5, 6, -5, -5, -5)
  s <- ls_spectrum(301:307, y)
  corrected <- ls_baseline(s, iterations = 5)
  expect_equal(corrected$baseline, rep(-5, 7L), tolerance = 1e-12)
  expect_equal(as.numeric(corrected$intensity), y + 5, tolerance = 1e-12)
  expect_equal(.baseline_snip(y, 4L), .baseline_snip(y + 5, 4L) - 5)
  expect_equal(.baseline_snip(rep(-2, 10)), rep(-2, 10), tolerance = 1e-12)
  expect_equal(corrected$metadata$processing[[1]]$parameters$algorithm, "segmented-v2")
})

test_that("baseline estimates use stable and symmetric wavelength coordinates", {
  wl <- seq(590, 590.2, length.out = 101)
  y <- seq(-3, 5, length.out = 101)
  expect_equal(.baseline_linear(y, wl), y, tolerance = 1e-10)
  expect_equal(.baseline_linear(y, wl), rev(.baseline_linear(rev(y), wl)),
               tolerance = 1e-10)
  poly <- y + y^2 - .3 * y^3
  expect_equal(.baseline_poly(wl, poly, 3), poly, tolerance = 1e-8)
})

test_that("filters keep detector segments separate and integrate measured spans", {
  wl <- c(390:394, 400:404)
  y <- rep(c(2, 80), each = 5L)
  s <- ls_spectrum(wl, y)
  for (method in c("savgol", "moving_avg", "gaussian", "median")) {
    expect_equal(ls_smooth(s, method, window = 3, poly_order = 1)$intensity, s$intensity)
  }
  expect_error(ls_smooth(s, "moving_avg", 7), "contiguous")
  for (method in c("snip", "als", "rolling_ball", "linear", "polynomial")) {
    expect_equal(ls_baseline(s, method, iterations = 5, lambda = 10)$baseline, y,
                 tolerance = 1e-9)
  }
  expect_equal(as.numeric(ls_normalize(s, "area")$intensity), y / (4 * (2 + 80)))
  irregular <- ls_spectrum(c(390, 390.5, 391.5, 392), rep(2, 4))
  expect_equal(as.numeric(ls_normalize(irregular, "area")$intensity), rep(.5, 4))
})

test_that("line measurements reject missing windows and boundary pseudo-peaks", {
  wl <- c(390:394, 400:404)
  y <- c(0, 0, 0, 0, 7, 0, 0, 10, 0, 0)
  s <- ls_spectrum(wl, y)
  expect_error(ls_peak_area(s, 397, .4), "wavelength gap")
  expect_error(ls_peak_area(s, 397, 12), "wavelength gap")
  expect_error(ls_peak_area(ls_spectrum(1:2, 1:2), 1.5), "three")
  expect_equal(ls_peak_area(s, 402), 10)
  p <- ls_find_peaks(s, snr_threshold = 0)
  expect_equal(p$wavelength_nm, 402)
  expect_equal(p$fwhm_nm, 1)
  expect_equal(p$area, 10)
  missing <- ls_gate_optimize(list(s), "X", 397, 8)
  expect_true(is.na(missing$snr))
  expect_identical(attr(missing, "recommended"), NA_integer_)
  # An unmeasured target cannot outrank a present but negative contrast.
  empty <- ls_spectrum(200:204, 1:5)
  low <- ls_spectrum(400:404, c(0, 1, -3, 1, 0))
  gates <- ls_gate_optimize(list(empty, low), "X", 402)
  expect_true(is.na(gates$peak_intensity[1]))
  expect_lt(gates$snr[2], 0)
  expect_equal(attr(gates, "recommended"), 2L)
})

test_that("spectral plots break lines at large gaps without removing observations", {
  wl <- c(390:394, 400:404)
  ds <- ls_dataset(lapply(1:3, function(i) {
    ls_spectrum(wl, c(0, 0, 0, 0, i, 0, 0, i^2, 0, 0))
  }))
  s <- ds$spectra[[1L]]
  for (plot in list(ls_plot_spectrum(s, show_peaks = TRUE, snr_threshold = 0),
                    ls_plot_region(s, 390, 404),
                    ls_plot_loadings(ls_pca(ds), n_top = 0))) {
    traces <- ggplot2::ggplot_build(plot)$data[[1]]
    expect_equal(nrow(traces), 10)
    expect_length(unique(traces$group), 2)
  }
  for (plot in list(ls_plot_overlay(ds), ls_plot_overlay(ds, "sample_id"))) {
    traces <- ggplot2::ggplot_build(plot)$data[[1]]
    expect_equal(nrow(traces), 30)
    expect_length(unique(traces$group), 6)
  }
})

test_that("blocked PLS-DA predicts entire held-out specimens and checks fold classes", {
  skip_if_not_installed("pls")
  ids <- paste0("s", 1:12)
  ds <- ls_dataset(lapply(1:12, function(i) {
    ls_spectrum(400:403, c(sin(i), cos(i), i, i^2), list(sample_id = ids[i]))
  }), data.frame(sample_id = ids, specimen = rep(1:6, 2),
                 label = rep(c("A", "B", "C"), 4)))
  fit <- ls_plsda(ds, "label", 1, validation_blocks = "specimen")
  expect_identical(fit$evaluation_basis, "leave_one_block_out")
  expect_match(ls_plot_plsda(fit)$labels$subtitle, "Leave-one-block-out")
  for (i in seq_len(6)) {
    test <- which(ds$sample_info$specimen == i)
    expect_identical(fit$model$validation$segments[[i]], test)
    refit <- ls_plsda(ds[-test], "label", 1, validation = "none")
    expect_equal(fit$predictions$predicted[test], ls_classify(refit, ds[test])$predicted_class)
  }
  expect_error(ls_plsda(ds, "label", validation_blocks = "absent"), "validation_blocks")
  expect_error(ls_plsda(ds, "label", validation_blocks = "label"), "every class")
  expect_error(ls_plsda(ds, "label", validation = "LOO", validation_blocks = "specimen"), "CV")
  ds$sample_info$specimen[1] <- NA
  expect_error(ls_plsda(ds, "label", validation_blocks = "specimen"), "complete validation")
})

test_that("normalisation guards against sign reversal and unmeasured reference lines", {
  y <- rep(c(-5, 80), each = 5L)
  s <- ls_spectrum(c(390:394, 400:404), y)
  expect_error(ls_normalize(s, "internal_std", 397, 8), "one measured")
  expect_error(ls_normalize(s, "internal_std", 406, 6), "one measured")
  expect_error(ls_normalize(s, "internal_std", 392, 3), "negative denominator")
  expect_equal(as.numeric(ls_normalize(s, "internal_std", 404, 2)$intensity), y / 80)
  for (method in c("total", "max")) {
    expect_error(ls_normalize(ls_spectrum(1:5, -1:-5), method), "negative denominator")
  }
})
