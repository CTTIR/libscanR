scan_inputs <- function(dir) {
  paths <- file.path(dir, paste0("a", 1:6, ".spa"))
  for (i in seq_along(paths)) {
    writeLines(c("Wavelength 1-0-1-1", "400\t-3", "401\t-1", paste(402, i),
                 "403 0", "404 6"), paths[i])
  }
  paths
}

test_that("ASCII import preserves signed channels and rejects invalid exports", {
  d <- withr::local_tempdir()
  f <- scan_inputs(d)
  s <- ls_read_auto(f[1], verbose = FALSE)
  expect_identical(s$metadata$channel_code, "1-0-1-1")
  expect_equal(as.vector(s$intensity), c(-3, -1, 1, 0, 6))
  expect_equal(ls_read_auto(d, verbose = FALSE)$n_spectra, 6)
  writeBin(as.raw(c(1, 0, 3)), f[1])
  expect_error(ls_read_auto(f[1]), "Binary")
  writeLines(c("Wavelength 1-2", "400 0", "400 -1"), f[1])
  expect_error(ls_read_esawin(f[1]), "increasing")
  writeLines(c("Wavelength 1-2", "400 0", "401 NaN"), f[1])
  expect_error(ls_read_esawin(f[1]), "finite")
  writeLines(c("Wavelength 1-2", "400 0", "401 0 1"), f[1])
  expect_error(ls_read_esawin(f[1]), "two columns")
  writeLines(c("wrong header", "400 0", "401 0"), f[1])
  expect_error(ls_read_esawin(f[1]), "header")
})

test_that("series follow the supplied order and restart at scan one", {
  f <- scan_inputs(withr::local_tempdir())
  x <- ls_read_scans(rev(f), 0:1, rep(c("x", "y", "x"), each = 2), 0)
  expect_equal(x$sample_info$scan, c(1, 1, 1, 1, 2, 2))
  expect_equal(x$sample_info$included, rep(c(FALSE, TRUE), 3))
  expect_equal(unname(x$intensity_matrix[, 3]), 6:1)
  expect_error(ls_read_scans(c(f, f[1]), 1), "distinct")
  expect_error(ls_read_scans(f, 1:4), "Incomplete")
  expect_error(ls_read_scans(f, 1:2, exclude = 0), "subset")
  expect_error(ls_read_scans(f, 1:2, series = c("x", "y")), "label")
  dest <- withr::local_tempdir()
  ls_export_spectra(x, dest)
  z <- ls_read_dir(dest, verbose = FALSE)
  expect_setequal(z$sample_info$sample_id, x$sample_info$sample_id)
  writeLines(c("Wavelength 1-0", "400 1", "410 2"), f[1])
  expect_error(ls_read_scans(f, 1:3), "channel counts")
})

test_that("contrasts weight flank means equally and exclude only flagged positions", {
  x <- ls_read_scans(scan_inputs(withr::local_tempdir()), 0:2, exclude = 0)
  b <- list(test = c(400, 401, 402, 402, 404, 404))
  v <- ls_scan_bands(x, b)
  expect_equal(v$contrast, 1:6 - 2)
  expect_equal(v$n_left, rep(2, 6))
  out <- ls_scan_summary(v)
  expect_equal(out$n, c(2, 2))
  expect_equal(out$mean, c(.5, 3.5))
  expect_equal(out$excluded, c(1, 1))
  expect_true(all(is.na(ls_scan_summary(v[!v$included, ])$median)))
  expect_error(ls_scan_summary(rbind(v, v)), "one finite")
  expect_silent(ggplot2::ggplot_build(ls_plot_scans(v)))
  expect_error(ls_scan_bands(x, unname(b)), "uniquely")
  expect_error(ls_scan_bands(x, list(b = 1:6)), "no channels")
  expect_error(ls_scan_bands(x, list(b = rep(401, 6))), "disjoint")
  expect_error(ls_scan_bands(x, list(b = c(399,400,401,401,402,403))), "outside")
})

test_that("tidying preserves each shot with exact wavelength alignment", {
  x <- ls_dataset(list(ls_spectrum(1:3, rbind(1:3, 4:6)), ls_spectrum(1:3, 7:9)))
  v <- ls_tidy_spectra(x, c(2, 3))
  expect_equal(v$intensity, c(2, 3, 5, 6, 8, 9))
  expect_equal(v$shot, c(1, 1, 2, 2, 1, 1))
  expect_equal(v$wavelength_nm, rep(2:3, 3))
  expect_error(ls_tidy_spectra(x, c(4, 5)), "No channels")
  expect_error(ls_tidy_spectra(x, c(3, 1)), "ordered")
})
