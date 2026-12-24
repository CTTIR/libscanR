test_that("scan identifiers remain distinct on disk and after re-import", {
  source <- withr::local_tempdir()
  files <- file.path(source, sprintf("%03d.spa", 1:6))
  for (f in files) writeLines(c("Wavelength 1-0", "400 -1", "401 4", "402 -2"), f)
  labels <- rep(c("01", "1", "NA"), 2)
  x <- ls_read_scans(files, positions = c(3, -1), series = labels, exclude = -1)
  dest <- withr::local_tempdir()
  ls_export_spectra(x, dest)
  y <- ls_read_dir(dest, verbose = FALSE)
  info <- y$sample_info[match(x$sample_info$sample_id, y$sample_info$sample_id), ]
  expect_identical(info$series, labels)
  expect_identical(info$source_id, sprintf("%03d", 1:6))
  expect_identical(info$included, rep(c(TRUE, FALSE), each = 3))
  bands <- list(a = c(400, 400, 401, 401, 402, 402))
  v <- ls_scan_bands(y, bands)
  expect_equal(v$contrast, rep(5.5, 6))
  expect_equal(ls_scan_summary(v)$n, rep(1, 3))
  expect_error(ls_read_scans(source, 1), "file paths")
})

test_that("scans reject multiple shots and mixed axes without rounding", {
  folder <- withr::local_tempdir()
  a <- file.path(folder, "a.csv")
  b <- file.path(folder, "b.csv")
  writeLines(c("wl,x", "400,-4", "401,2"), a)
  writeLines(c("wl,x,y", "400,1,2", "401,3,4"), b)
  expect_error(ls_read_scans(c(a, b), 1:2), "one shot")
  writeLines(c("wl,x", "400.000001,1", "401,3"), b)
  expect_error(ls_read_scans(c(a, b), 1:2), "axes differ")
})

test_that("optional gap checks cover intervals and inter-window gaps", {
  file <- withr::local_tempfile(fileext = ".spa")
  writeLines(c("Wavelength 1-0", "400 -2", "400.1 3", "400.2 0",
               "410 0", "410.1 2", "410.2 1"), file)
  x <- ls_read_scans(file, 1)
  covered <- list(peak = c(400, 400, 400.1, 400.1, 400.2, 400.2))
  expect_equal(ls_scan_bands(x, covered, max_gap_nm = 0.1)$contrast, 4)
  spans <- list(peak = c(400, 400, 400.1, 410.1, 410.2, 410.2))
  expect_equal(ls_scan_bands(x, spans)$n_signal, 4)
  expect_error(ls_scan_bands(x, spans, 0.1), "gap")
  spans <- list(peak = c(400, 400, 400.1, 400.2, 410, 410.1))
  expect_error(ls_scan_bands(x, spans, 0.1), "gap")
  for (bad in list(0, -1, NA, Inf, 1:2)) {
    expect_error(ls_scan_bands(x, covered, bad), "max_gap_nm")
  }
})

test_that("scan groups are collision-safe and acquisition fields cannot silently diverge", {
  data <- data.frame(sample_id = rep(c("a", "b"), each = 2),
                     series = rep(c("A.1", "A"), each = 2),
                     scan = 1, position = -1, included = TRUE,
                     band = c("B", "C", "1.B", "C"), contrast = 1:4)
  expect_equal(nrow(ls_scan_summary(data)), 4)
  wrong <- data
  wrong$included[1] <- FALSE
  expect_error(ls_scan_summary(wrong), "across bands")
  wrong <- data
  wrong$sample_id[2] <- "other"
  expect_error(ls_plot_scans(wrong), "across bands")
  wrong <- data
  wrong$sample_id <- "same"
  expect_error(ls_scan_summary(wrong), "across bands")
  for (field in c("series", "band", "position", "scan")) {
    wrong <- data
    wrong[[field]][1] <- if (is.character(data[[field]])) " " else 0.5
    expect_error(ls_scan_summary(wrong), "one finite")
  }
})

test_that("shuffling measurements preserves independent group calculations", {
  withr::local_seed(178)
  data <- expand.grid(series = c("01", "1", "A.2"), scan = c(1L, 3L, 7L),
                      position = 0:6, band = c("line", "2.line"),
                      stringsAsFactors = FALSE)
  data$included <- data$position > 1 & data$scan != 3
  data$contrast <- stats::rnorm(nrow(data), sd = 4) + data$scan / 2
  data$contrast[!data$included] <- 1000
  out <- ls_scan_summary(data[sample.int(nrow(data)), ])
  expect_equal(nrow(out), 18)
  direct <- vapply(seq_len(nrow(out)), function(i) {
    keep <- data$series == out$series[i] & data$scan == out$scan[i] &
      data$band == out$band[i] & data$included
    y <- data$contrast[keep]
    c(n = sum(keep), excluded = 7 - sum(keep),
      mean = if (length(y)) sum(y) / length(y) else NA_real_,
      median = if (length(y)) sort(y)[3] else NA_real_,
      iqr = if (length(y)) sort(y)[4] - sort(y)[2] else NA_real_)
  }, numeric(5))
  expect_equal(as.matrix(out[rownames(direct)]), t(direct))
})
