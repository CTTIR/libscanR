test_that("a partly numeric first row cannot disappear as a header", {
  path <- withr::local_tempfile(fileext = ".csv")
  for (row in c("400,bad", "400,NaN", "400,", "NA,2", "Inf,3", "bad,5")) {
    writeLines(c(row, "401,4", "402,3"), path)
    expect_error(ls_read_spectrum(path, verbose = FALSE), "no rows were discarded")
  }
  writeLines(c("   400   -1", "   401  5", "   402 -2"), path)
  x <- ls_read_spectrum(path, format = "txt", verbose = FALSE)
  expect_equal(x$wavelength, 400:402)
  expect_equal(as.numeric(x$intensity), c(-1, 5, -2))
  writeLines(c("wavelength,1,2", "400,-2,3", "401,0,5"), path)
  expect_equal(ls_read_auto(path, FALSE)$intensity, rbind(c(-2, 0), c(3, 5)))
})

test_that("explicit column selections are exact and disjoint", {
  path <- withr::local_tempfile(fileext = ".csv")
  writeLines(c("wl,a,b", "400,-2,7", "401,1,8"), path)
  read <- function(...) ls_read_spectrum(path, ..., verbose = FALSE)
  expect_identical(read()$n_shots, 2L)
  expect_equal(read(intensity_col = 2)$intensity, rbind(c(-2, 1)))
  expect_equal(read(intensity_col = c("b", "a"))$intensity, rbind(7:8, c(-2, 1)))
  expect_error(read(intensity_col = "wl"), "distinct")
  expect_error(read(wavelength_col = "a", intensity_col = c(1, 2)), "distinct")
  writeLines(c("a,wl,b", "-2,400,7", "1,401,8"), path)
  x <- read(wavelength_col = 2)
  expect_equal(x$wavelength, 400:401)
  expect_equal(x$intensity, rbind(c(-2, 1), 7:8))
})

test_that("metadata must be inline and survives vendor re-import", {
  path <- withr::local_tempfile(fileext = ".csv")
  unrelated <- withr::local_tempfile(fileext = ".json")
  writeLines('{"metadata":{"sample_id":"another"},"baseline":null}', unrelated)
  writeLines(c(paste0("# libscanR-json-v1: ", unrelated), "wl,a", "400,1", "401,2"), path)
  expect_error(ls_read_auto(path, FALSE), "Invalid libscanR JSON")
  for (vendor in c("SciAps", "Applied Spectra")) {
    x <- ls_spectrum(400:401, c(-2, 5), list(vendor = vendor, sample_id = "001"), c(2, 1))
    ls_write_csv(x, path)
    y <- ls_read_auto(path, FALSE)
    expect_identical(y$metadata$sample_id, "001")
    expect_identical(y$metadata$vendor, vendor)
    expect_equal(y$baseline, c(2, 1))
  }
})

test_that("binary truncation is rejected and compressed tables reach EOF", {
  path <- withr::local_tempfile(fileext = ".csv")
  writeBin(c(charToRaw("wl,i\n400,1"), as.raw(0), charToRaw("2\n401,3\n")), path)
  expect_error(ls_read_spectrum(path, verbose = FALSE), "binary")
  compressed <- withr::local_tempfile(fileext = ".csv.gz")
  con <- gzfile(compressed, "wt")
  writeLines(c("wl,i", paste0(seq_len(10000), ",-1")), con)
  close(con)
  y <- ls_read_spectrum(compressed, verbose = FALSE)
  expect_identical(y$n_channels, 10000L)
  expect_equal(y$wavelength[10000], 10000)
})

test_that("folder auto-dispatch uses the same formats as single-file import", {
  dir <- withr::local_tempdir()
  writeLines(c("Wavelength 1-0", "400 -1", "401 5"), file.path(dir, "a.txt"))
  writeLines(c("Applied Spectra J200", "Model,J200", "wl,a", "400,1", "401,2"),
             file.path(dir, "b.csv"))
  dir.create(file.path(dir, "folder.csv"))
  y <- ls_read_dir(dir, verbose = FALSE)
  expect_identical(y$n_spectra, 2L)
  expect_identical(y$spectra[[1]]$metadata$channel_code, "1-0")
  expect_identical(y$spectra[[2]]$metadata$instrument_model, "J200")
})

test_that("vendor timing units and quoted first readings are retained", {
  path <- withr::local_tempfile(fileext = ".csv")
  writeLines(c("# SciAps", "# Gate Delay (ns): 5e2", "# Integration time: 0.3 ms",
               '"400","-2"', "401,4", "402,7"), path)
  x <- ls_read_auto(path, FALSE)
  expect_equal(x$wavelength, 400:402)
  expect_equal(x$metadata$gate_delay_us, 0.5)
  expect_equal(x$metadata$integration_time_us, 300)
  expect_equal(.sciaps_time_us("Gate Delay (\u00b5s): 1.2"), 1.2)
  expect_equal(.sciaps_time_us("Integration: 2"), 2)
  expect_warning(expect_null(.sciaps_time_us("Integration: 1.2 Hz")), "units")
})

test_that("folder defaults include vendor ASCII and mixed-case exports", {
  dir <- withr::local_tempdir()
  for (name in c("a.CSV", "b.cSv", "c.asc", "d.csv")) {
    writeLines(c("wl,i", "400,-1", "401,4"), file.path(dir, name))
  }
  expect_identical(ls_read_dir(dir, verbose = FALSE)$n_spectra, 4L)
  expect_identical(ls_read_dir(dir, pattern = "[.]csv$", verbose = FALSE)$n_spectra, 1L)
})
