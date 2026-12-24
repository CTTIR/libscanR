test_that("the demo has known faults and respects RNG and inclusion flags", {
  set.seed(123)
  old <- .Random.seed
  d <- ls_simulate_scans()
  expect_identical(.Random.seed, old)
  expect_identical(d$intensity_matrix, ls_simulate_scans()$intensity_matrix)
  expect_false(identical(d$intensity_matrix, ls_simulate_scans(7)$intensity_matrix))
  expect_error(ls_simulate_scans(4.5), "integer")
  m <- d$sample_info
  expect_equal(sum(m$included), 216)
  expect_equal(sum(!m$included), 18)
  expect_true(all(vapply(d$spectra, function(s)
    identical(s$metadata$line_source$kind, "explicit_synthetic_peaks"), logical(1))))
  q <- ls_scan_qc(d, c(411.50, 411.75))
  expect_identical(q$sample_id, m$sample_id)
  expect_true(all(q$channels == 11))
  expect_equal(q$fraction_at_min == 1, m$floor_added)
  expect_equal(sum(ls_scan_qc(d)$negative), sum(d$intensity_matrix < 0))
  expect_error(ls_scan_qc(d, c(409, 411)), "recorded range")
  expect_error(ls_scan_qc(d, c(411.001, 411.002)), "No recorded")
  expect_error(ls_plot_scan_spectra(d, "unknown"), "column")
  p <- ls_plot_scan_spectra(d, "level")
  expect_equal(nrow(p$data), 3 * d$n_channels)
  f <- ls_scan_bands(d, list(A = c(411.5, 411.75, 411.9, 412.1, 412.25, 412.5)))
  expect_equal(nrow(ls_plot_scan_trends(f)$data), sum(m$included))
  expect_error(ls_plot_scan_trends(f[!f$included, ]), "No positions")
  expect_silent(ggplot2::ggplot_build(ls_plot_scan_trends(f)))
  expect_silent(ggplot2::ggplot_build(ls_plot_scan_spectra(d, range_nm = c(412, 412))))
})

test_that("a tilted continuum on uneven channels cancels without clipping", {
  w <- c(400, 400.15, 400.26, 400.3, 400.45, 400.6, 400.7)
  line <- c(0, 0, 1, 4, 1, 0, 0)
  make <- function(a, i) ls_spectrum(w, a * line - i + (w - 400) * i,
                                      metadata = list(sample_id = paste0("a", i)))
  d <- ls_dataset(Map(make, c(4, 0, 2, -1), 1:4))
  model <- ls_fit_profile(d, "a1", "a2", 400.3, 3)
  s <- ls_score_profile(d, model)
  expect_equal(s$net, c(100, 0, 50, -25), tolerance = 1e-10)
  expect_equal(s$cosine, c(1, NA, 1, -1), tolerance = 1e-10)
  expect_equal(ls_score_profile(d[4], model)$net, -25)
  expect_equal(ls_score_profile(d[3:4], model)$sample_id, c("a3", "a4"))
  expect_error(ls_fit_profile(d, "a1", "a2", 400.3, 3, max_gap_nm = .10), "gap")
  expect_error(ls_fit_profile(d, "a1", "a1", 400.3, 3), "disjoint")
  expect_error(ls_fit_profile(d, "a1", character(), 400.3, 3), "disjoint")
  expect_error(ls_fit_profile(d, "a1", "a2", 400.3, 1, 2), "degrees")
  expect_error(ls_fit_profile(d, "a1", "a2", c(400.3,400.45), 1), "disjoint")
  expect_error(ls_fit_profile(d, "a1", "a2", 400.31, 2), "exact")
  expect_error(ls_fit_profile(d, "a1", "a2", 400, 2), "complete")
  expect_error(ls_fit_profile(ls_dataset(list(make(0, 1), make(0, 2))),
                              "a1", "a2", 400.3, 3), "stable")
  expect_error(ls_score_profile(ls_dataset(list(ls_spectrum(w + 1, line))), model), "contract")
  model$template <- model$template[7:1, ]
  expect_error(ls_score_profile(d, model), "changed")
})

test_that("the frozen two-window model transfers to an independent series", {
  d <- ls_simulate_scans()
  m <- d$sample_info
  use <- m$series == "Run A" & m$included
  r <- m$sample_id[use & m$level == "Strong"]
  b <- m$sample_id[use & m$level == "Blank"]
  expect_error(ls_fit_profile(d, r, c(b, "demo_001"), 412), "included")
  fit <- ls_fit_profile(d, r, b, c(412, 414), max_gap_nm = .025)
  expect_silent(ggplot2::ggplot_build(ls_plot_profile(fit)))
  scores <- ls_score_profile(d, fit)
  expect_equal(mean(scores$net[scores$sample_id %in% r]), 100)
  expect_equal(mean(scores$net[scores$sample_id %in% b]), 0, tolerance = 1e-10)
  hold <- m$series == "Run B" & m$included
  z <- ls_score_profile(d[which(hold)], fit)
  expect_equal(z$score, scores$score[hold])
  expect_gt(stats::cor(z$net, m$truth[hold]), .9)
  expect_error(ls_score_profile(ls_dataset(list(ls_normalize(d$spectra[[1]], "max"))),
                                fit), "contract")
  fit$template$value[] <- 0
  expect_error(ls_plot_profile(fit), "template")
})

test_that("a stored template cannot be rescored with altered settings", {
  x <- ls_simulate_scans()
  fit <- ls_fit_profile(x, "demo_095", "demo_002", c(412, 414))
  for (field in c("degree", "reference", "background_score", "template")) {
    bad <- fit
    bad[[field]] <- switch(field, degree = 2L, reference = fit$background,
      background_score = 4, template = transform(fit$template, value = value * 1.1))
    expect_error(ls_score_profile(x, bad), "changed")
  }
})
