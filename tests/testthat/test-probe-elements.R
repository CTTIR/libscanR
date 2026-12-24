test_that("a scan partition maps back to included acquisitions exactly once per line", {
  x <- ls_simulate_scans()
  d <- ls_discover(x, k = 2L, unit = "scan")
  ref <- data.frame(element = c("Fictional A", "Fictional B"),
                    wavelength_nm = c(412, 413.9), observed_nm = c(NA, 414),
                    ionization = c(1L, 2L), source = "fictional")
  p <- ls_probe_elements(x, d, ref)
  expect_equal(p$lines$observed_nm, c(412, 414))
  expect_equal(p$lines$wavelength_nm, ref$wavelength_nm)
  expect_equal(p$lines$source, ref$source)
  expect_equal(p$lines$ionization, ref$ionization)
  expect_equal(p$lines$status, c("ok", "ok"))
  expect_equal(p$lines$channel_error_nm, c(0, 0))
  keep <- x$sample_info$included
  expect_identical(p$values$sample_id, rep(x$sample_info$sample_id[keep], 2))
  expect_identical(p$values$cluster, rep(d$assignments$cluster, 2))
  expect_equal(sum(p$summary$n), 2 * sum(keep))
  for (i in seq_len(nrow(ref))) {
    mu <- p$lines$observed_nm[i]
    distance <- abs(d$regions$wavelength_nm - mu)
    expect_equal(p$lines$region_rank[i], which.min(distance))
    expect_equal(p$lines$region_distance_nm[i], min(distance))
    expect_equal(p$lines$region_hit[i], min(distance) <= 0.15)
    y <- x$intensity_matrix[keep, ]
    j <- match(mu, x$wavelength)
    # Independent formula for a uniform grid and h = 1.
    estimate <- (y[, j - 1] + y[, j] + y[, j + 1]) / 3 -
      (y[, j - 4] + y[, j - 3] + y[, j + 3] + y[, j + 4]) / 4
    expect_equal(p$values$contrast[p$values$line_id == i], unname(estimate))
    for (g in levels(d$assignments$cluster)) {
      z <- estimate[d$assignments$cluster == g]
      row <- p$summary[p$summary$line_id == i & p$summary$cluster == g, ]
      expect_equal(row$n, length(z))
      expect_equal(row$median, stats::median(z))
      expect_equal(row$iqr, stats::IQR(z))
    }
  }
  expect_silent(ggplot2::ggplot_build(ls_plot_elements(p)))
  p$summary$line_id[1] <- 99
  expect_error(ls_plot_elements(p), "consistent")
})

test_that("local contrasts cancel a slope on an irregular grid and preserve negative signals", {
  w <- c(400, 400.25, 400.5, 401, 401.25, 401.5, 401.75, 402, 402.25)
  shift <- c(-9, -8, 1, 3, 5)
  x <- ls_dataset(lapply(shift, function(a) {
    y <- 8 * (w - 401) + 10
    y[4:6] <- y[4:6] + a
    y[c(3, 7)] <- y[c(3, 7)] + 100
    ls_spectrum(w, rbind(y - 2, y + 2))
  }))
  d <- ls_discover(x, k = 2, mode = "raw")
  target <- data.frame(element = "A", wavelength_nm = 401.25)
  p <- ls_probe_elements(x, d, target)
  expect_equal(p$values$contrast, shift)
  expect_equal(p$lines$channel, 5L)
  # The same signal fills both immediate flanks at h = 0.
  expect_equal(ls_probe_elements(x, d, target, half_width = 0)$values$contrast,
               rep(0, length(shift)))
  expect_error(ls_probe_elements(x[5:1], d, target))
  changed <- d
  changed$regions$wavelength_nm[1] <- 501
  expect_error(ls_probe_elements(x, changed, target))
})

test_that("edge, gap and tolerance failures remain visible without numerical estimates", {
  w <- c(100:106, 120:126)
  x <- ls_dataset(lapply(1:5, function(i) ls_spectrum(w, w + i)))
  d <- ls_discover(x, k = 2, mode = "raw")
  targets <- data.frame(element = "A", wavelength_nm = c(80, 100, 105, 110))
  p <- ls_probe_elements(x, d, targets)
  expect_equal(p$lines$status, c("outside_range", "incomplete_window",
                                "wavelength_gap", "no_channel_in_tolerance"))
  expect_false(any(p$lines$region_hit))
  expect_equal(nrow(p$values), 0)
  expect_equal(nrow(p$summary), 0)
  expect_error(ls_plot_elements(p), "supported")
  # A complete window outside the ranked shortlist still gets a contrast.
  q <- ls_probe_elements(x, d, targets[3, ], half_width = 0)
  expect_equal(nrow(q$values), 5)
  expect_false(q$lines$region_hit)
  expect_equal(q$values$contrast, rep(0, 5))
})

test_that("target filtering retains ambiguity from other lines and keeps row identities", {
  x <- ls_dataset(lapply(1:5, function(i) {
    ls_spectrum(200:220, (200:220 == 210) * i)
  }))
  d <- ls_discover(x, k = 2, mode = "raw")
  ref <- data.frame(element = c("A", "B", "B", "C"),
                    wavelength_nm = c(210.10, 210, 210, 214.50))
  p <- ls_probe_elements(x, d, ref, elements = "B")
  expect_equal(p$lines$line_id, 2:3)
  expect_true(all(p$lines$adjacent & p$lines$shared_region & p$lines$overlap))
  expect_true(all(p$lines$ambiguous))
  expect_equal(nrow(p$summary), 4)
  expect_equal(nrow(p$values), 10)
  expect_silent(ggplot2::ggplot_build(ls_plot_elements(p)))
  q <- ls_probe_elements(x, d, ref[c(1, 2), ], elements = "B")
  expect_true(q$lines$adjacent)
  tie <- ls_probe_elements(x, d, ref, elements = "C", tolerance_nm = .5)
  expect_equal(tie$lines$channel_nm, 214)
  expect_equal(tie$lines$channel_error_nm, -.5)
  expect_true(tie$lines$channel_tie && tie$lines$ambiguous)
})

test_that("invalid references and unsafe window specifications fail early", {
  x <- ls_dataset(lapply(1:5, function(i) ls_spectrum(200:210, i + 0:10)))
  d <- ls_discover(x, k = 2, mode = "raw")
  ref <- data.frame(element = "A", wavelength_nm = 205)
  for (bad in list(ref[0, ], list(), transform(ref, element = ""),
                   transform(ref, wavelength_nm = NA_real_),
                   transform(ref, observed_nm = Inf), transform(ref, observed_nm = 0),
                   transform(ref, ionization = 1.5))) {
    expect_error(ls_probe_elements(x, d, bad))
  }
  expect_error(ls_probe_elements(x, d, ref, "Z"), "present")
  expect_error(ls_probe_elements(x, d, ref, half_width = .5), "half_width")
  expect_error(ls_probe_elements(x, d, ref, max_gap_nm = 0), "max_gap_nm")
  expect_error(ls_probe_elements(x, d, ref, tolerance_nm = -1), "tolerance_nm")
})
