app_modules <- function() {
  for (pkg in c("shiny", "bslib", "plotly", "DT")) skip_if_not_installed(pkg)
  env <- new.env(parent = globalenv())
  path <- system.file("shiny", "libscanR", package = "libscanR")
  if (!nzchar(path)) path <- test_path("..", "..", "inst", "shiny", "libscanR")
  for (file in list.files(file.path(path, "modules"), "[.]R$", full.names = TRUE)) {
    sys.source(file, envir = env)
  }
  env
}

app_fixture <- function() {
  wl <- seq(390, 600, length.out = 64)
  specs <- lapply(seq_len(12), function(i) ls_spectrum(wl,
    rbind(10 + i * sin(wl / 10) + i^2 * wl / 100,
          11 + i * sin(wl / 10) + i^2 * wl / 100),
    metadata = list(sample_id = paste0("s", i), provenance = list(kind = "synthetic"))))
  ls_dataset(specs, data.frame(sample_id = paste0("s", seq_len(12)),
    concentration = seq_len(12), tissue = rep(c("A", "B"), each = 6)))
}

app_state <- function(data = NULL) shiny::reactiveValues(raw_data = data,
  processed_data = NULL, import_error = NULL, peaks = NULL, calibrations = list(),
  pca_result = NULL, plsda_result = NULL, cluster_result = NULL)

test_that("uploads retain original format, identity and all shots", {
  app <- app_modules()
  staging <- tempfile(); dir.create(staging)
  withr::defer(unlink(staging, recursive = TRUE))
  path <- file.path(staging, "0")
  writeLines(c("wavelength\tshot1\tshot2", "400\t1\t3", "401\t2\t4"), path)
  files <- data.frame(name = "actual.tsv", datapath = path)
  spec <- app$.ls_app_upload(files, "auto")
  expect_equal(spec$wavelength, c(400, 401))
  expect_equal(unname(spec$intensity), rbind(c(1, 2), c(3, 4)))
  expect_identical(spec$metadata$sample_id, "actual")
  expect_identical(spec$metadata$source_file, "actual.tsv")
  expect_identical(spec$metadata$source_location, "browser upload")
  expect_error(app$.ls_app_upload(transform(files, name = "../actual.tsv"), "auto"), "without paths")
  expect_error(app$.ls_app_upload(rbind(files, files), "auto"), "distinct")
})

test_that("failed batch admission preserves the previous valid state", {
  app <- app_modules(); initial <- app_fixture(); rv <- app_state(initial)
  staging <- tempfile(); dir.create(staging)
  withr::defer(unlink(staging, recursive = TRUE))
  ls_write_csv(initial$spectra[[1]], file.path(staging, "0"))
  writeLines("invalid spectrum", file.path(staging, "1"))
  files <- data.frame(name = c("valid.csv", "broken.tsv"), datapath = file.path(staging, c("0", "1")))
  shiny::testServer(app$mod_import_server, args = list(rv = rv), {
    session$setInputs(format = "auto", file = files)
    expect_identical(rv$raw_data, initial)
    expect_match(rv$import_error, "broken.tsv")
    expect_match(output$status$html, "previously loaded data are retained")
    session$setInputs(file = files[1, , drop = FALSE])
    expect_s3_class(rv$raw_data, "libs_spectrum")
    expect_identical(rv$raw_data$metadata$sample_id, "s1")
    expect_null(rv$import_error)
  })
})

test_that("admitting identical data still clears every derived result", {
  app <- app_modules(); initial <- app_fixture(); rv <- app_state(initial)
  shiny::isolate({
    rv$processed_data <- initial; rv$peaks <- data.frame(x = 1)
    rv$calibrations <- list(Ca = 1); rv$pca_result <- 1
    rv$plsda_result <- 1; rv$cluster_result <- 1
    app$.ls_app_admit(rv, initial)
    expect_identical(rv$raw_data, initial)
    expect_null(rv$processed_data); expect_null(rv$peaks)
    expect_length(rv$calibrations, 0)
    expect_null(rv$pca_result); expect_null(rv$plsda_result)
    expect_null(rv$cluster_result)
  })
})

test_that("preprocessing failure retains the last applied data and reset invalidates results", {
  app <- app_modules(); initial <- app_fixture(); rv <- app_state(initial)
  shiny::testServer(app$mod_preprocess_server, args = list(rv = rv), {
    session$setInputs(baseline_method = "none", norm_method = "max",
      smooth_method = "none", crop_min = 0, crop_max = 0, apply = 1)
    expect_equal(rv$processed_data$spectra[[1]]$intensity,
                 ls_normalize(initial, "max")$spectra[[1]]$intensity)
    prior <- rv$processed_data
    session$setInputs(crop_min = 900, crop_max = 800, apply = 2)
    expect_identical(rv$processed_data, prior)
    expect_match(status(), "Failed:.*previous data are retained")
    rv$peaks <- data.frame(x = 1); rv$calibrations <- list(Ca = 1)
    session$setInputs(reset = 1)
    expect_null(rv$processed_data); expect_null(rv$peaks)
    expect_length(rv$calibrations, 0)
    expect_match(status(), "raw data")
  })
})

test_that("calibration controls and errors cannot retain an obsolete fit", {
  app <- app_modules(); rv <- app_state(app_fixture())
  shiny::testServer(app$mod_calibration_server, args = list(rv = rv), {
    session$setInputs(element = "Ca", line_nm = 393.37, method = "univariate",
      internal_std = 589, window = 10, conc_col = "concentration", build = 1)
    expect_s3_class(rv$calibrations$Ca, "libs_calibration")
    session$setInputs(window = 12)
    expect_null(rv$calibrations$Ca)
    session$setInputs(conc_col = "absent", build = 2)
    expect_null(rv$calibrations$Ca)
    expect_match(status(), "Failed:.*absent")
  })
})

test_that("chemometrics controls invalidate only the affected fit and failures remain visible", {
  app <- app_modules(); rv <- app_state(app_fixture())
  shiny::testServer(app$mod_chemometrics_server, args = list(rv = rv), {
    session$setInputs(pca_n = 2, pca_color = "tissue", cluster_method = "hclust",
      cluster_k = 2, run_pca = 1, run_cluster = 1)
    expect_s3_class(rv$pca_result, "libs_pca")
    expect_s3_class(rv$cluster_result, "libs_clusters")
    prior <- rv$pca_result
    session$setInputs(pca_color = "absent")
    expect_identical(rv$pca_result, prior)
    session$setInputs(pca_n = 3)
    expect_null(rv$pca_result)
    expect_s3_class(rv$cluster_result, "libs_clusters")
    session$setInputs(cluster_k = 99, run_cluster = 2)
    expect_null(rv$cluster_result)
    expect_match(cluster_status(), "Failed:")
    rv$raw_data <- rv$raw_data$spectra[[1]]
    session$flushReact()
    session$setInputs(run_pca = 2)
    expect_null(rv$pca_result)
    expect_match(pca_status(), "dataset with multiple spectra")
  })
})

test_that("complete archives retain shots, source metadata and sample information", {
  app <- app_modules()
  skip_if(Sys.which(Sys.getenv("R_ZIPCMD", "zip")) == "",
    "configured system zip command unavailable")
  staging <- tempfile(); dir.create(staging)
  withr::defer(unlink(staging, recursive = TRUE))
  original <- app_fixture()[1:2]
  archive <- file.path(staging, "spectra.zip")
  app$.ls_app_archive(original, archive)
  members <- utils::unzip(archive, list = TRUE)$Name
  expect_setequal(members, c("s1.csv", "s2.csv", "sample_info.csv"))
  utils::unzip(archive, exdir = staging)
  readback <- ls_read_spectrum(file.path(staging, "s1.csv"), verbose = FALSE)
  expect_equal(unname(readback$intensity), unname(original$spectra[[1]]$intensity))
  expect_equal(readback$metadata$provenance, list(kind = "synthetic"))
  expect_equal(read.csv(file.path(staging, "sample_info.csv")), as.data.frame(original$sample_info))
  means <- app$.ls_app_mean_table(original)
  expect_equal(means$s1, colMeans(original$spectra[[1]]$intensity))
  original$spectra[[1]]$metadata$sample_id <- "wavelength_nm"
  original$sample_info$sample_id[1] <- "wavelength_nm"
  expect_error(app$.ls_app_mean_table(original), "conflicts.*complete ZIP")
})

test_that("scientific warnings remain visible and do not become silent successes", {
  app <- app_modules(); seen <- character()
  with_mocked_bindings({
    expect_warning(result <- app$.ls_app_attempt({warning("Synthetic QC warning"); 42}), "Synthetic QC warning")
    expect_true(result$ok); expect_identical(result$value, 42)
  }, showNotification = function(ui, ...) { seen <<- c(seen, ui) }, .package = "shiny")
  expect_identical(seen, "Synthetic QC warning")
})

test_that("the served app invalidates derived data centrally and isolates sessions", {
  app <- app_modules()
  path <- system.file("shiny", "libscanR", package = "libscanR")
  sys.source(file.path(path, "app.R"), envir = app)
  fixture_data <- app_fixture()
  session_one <- shiny::MockShinySession$new()
  session_one$options <- list(libscanR.data = fixture_data)
  session_two <- shiny::MockShinySession$new()
  session_two$options <- list(libscanR.data = fixture_data)
  shiny::testServer(app$server, session = session_one, {
    session$flushReact()
    rv$processed_data <- fixture_data
    session$flushReact()
    rv$peaks <- data.frame(x = 1); rv$calibrations <- list(Ca = 1)
    rv$pca_result <- 1; rv$plsda_result <- 1; rv$cluster_result <- 1
    rv$raw_data <- fixture_data[1:2]
    session$flushReact()
    expect_null(rv$processed_data); expect_null(rv$peaks)
    expect_length(rv$calibrations, 0)
    expect_null(rv$pca_result); expect_null(rv$plsda_result)
    expect_null(rv$cluster_result)
    rv$peaks <- data.frame(x = 2)
    rv$processed_data <- ls_normalize(rv$raw_data, "max")
    session$flushReact()
    expect_null(rv$peaks)
  })
  shiny::testServer(app$server, session = session_two, {
    session$flushReact()
    expect_identical(rv$raw_data, fixture_data)
    expect_null(rv$processed_data); expect_null(rv$peaks)
    expect_length(rv$calibrations, 0)
  })
})

test_that("peak markers and exports use the detected table and stale controls clear it", {
  app <- app_modules()
  wl <- seq(390, 410, length.out = 201)
  y <- 2 + sin(wl * 2) / 50 + 100 * exp(-(wl - 393)^2 / 0.08) +
    10 * exp(-(wl - 403)^2 / 0.08)
  rv <- app_state(ls_spectrum(wl, y, list(sample_id = "peak-fixture")))
  shiny::testServer(app$mod_peaks_server, args = list(rv = rv), {
    session$setInputs(snr = 1, prom = 0.2, dist = 0.5,
                     elements = character(), detect = 1)
    expect_gt(nrow(rv$peaks), 0)
    expect_true(all(rv$peaks$sample_id == "peak-fixture"))
    widget <- jsonlite::fromJSON(output$plot, simplifyVector = FALSE)
    markers <- Filter(function(trace) identical(trace$mode, "markers"), widget$x$data)
    expect_length(markers, 1)
    expect_equal(as.numeric(unlist(markers[[1]]$x)), rv$peaks$wavelength_nm)
    expect_equal(as.numeric(unlist(markers[[1]]$y)), rv$peaks$intensity)
    session$setInputs(prom = 0.001)
    expect_null(rv$peaks)
    expect_match(status(), "Ready")
  })
})

test_that("download rejection explains how to create current results", {
  app <- app_modules(); rv <- app_state(app_fixture()); seen <- character()
  with_mocked_bindings({
    shiny::testServer(app$mod_export_server, args = list(rv = rv), {
      expect_error(output$dl_peaks, class = "shiny.silent.error")
      expect_true(any(grepl("Detect peaks for the current data", seen)))
      expect_error(output$dl_calibration, class = "shiny.silent.error")
      expect_true(any(grepl("Build a calibration for the current data", seen)))
      expect_match(output$summary$html, "Detect peaks before downloading")
    })
  }, showNotification = function(ui, ...) { seen <<- c(seen, ui) }, .package = "shiny")
})

test_that("single-spectrum preload labels use only the exact sample ID field", {
  app <- app_modules()
  wl <- seq(390, 410, length.out = 201)
  spec <- ls_spectrum(wl, 2 + 100 * exp(-(wl - 393)^2 / 0.08),
    metadata = list(sample_id_unknown = "not-the-sample-id"))
  path <- system.file("shiny", "libscanR", package = "libscanR")
  sys.source(file.path(path, "app.R"), envir = app)
  mock_session <- shiny::MockShinySession$new()
  mock_session$options <- list(libscanR.data = spec)
  shiny::testServer(app$server, session = mock_session, {
    session$setInputs(`peaks-snr` = 1, `peaks-prom` = 0.01,
      `peaks-dist` = 0.5, `peaks-elements` = character(), `peaks-detect` = 1)
    expect_gt(nrow(rv$peaks), 0)
    expect_true(all(rv$peaks$sample_id == "spectrum"))
    expect_identical(rv$raw_data$metadata[["sample_id_unknown"]],
      "not-the-sample-id")
  })
})

test_that("reloading identical input cannot leave a Complete label without results", {
  app <- app_modules(); fixture_data <- app_fixture(); rv <- app_state(fixture_data)
  shiny::testServer(app$mod_chemometrics_server, args = list(rv = rv), {
    session$setInputs(pca_n = 2, pca_color = "tissue", run_pca = 1)
    expect_match(output$pca_state$html, "Complete")
    app$.ls_app_admit(rv, fixture_data)
    session$flushReact()
    expect_null(rv$pca_result)
    expect_match(output$pca_state$html, "Ready")
  })
})

test_that("calibration exports distinguish unavailable limits from training error", {
  app <- app_modules(); rv <- app_state(app_fixture())
  shiny::isolate(rv$calibrations <- list(Ca = list(element = "Ca",
    wavelength_nm = 393.37, method = "pls", r_squared = 0.9,
    lod = NA_real_, loq = NA_real_, unit = "ppm", n_standards = 12,
    lod_basis = "unavailable", training_rmse = 0.25)))
  shiny::testServer(app$mod_export_server, args = list(rv = rv), {
    exported <- read.csv(output$dl_calibration)
    expect_true(is.na(exported$lod) && is.na(exported$loq))
    expect_identical(exported$lod_basis, "unavailable")
    expect_equal(exported$training_rmse, 0.25)
  })
})

test_that("calibration figures are visible and distinguish unavailable PLS limits", {
  skip_if_not_installed("pls")
  app <- app_modules(); rv <- app_state(app_fixture())
  shiny::testServer(app$mod_calibration_server, args = list(rv = rv), {
    session$setInputs(element = "Ca", line_nm = 393.37, method = "pls",
      internal_std = 589, window = 1, conc_col = "concentration", build = 1)
    expect_match(output$stats, "Element: Ca")
    expect_match(output$stats, "Standards: 12")
    expect_match(output$stats, "LOD (ppm): Unavailable", fixed = TRUE)
    expect_match(output$stats, "LOQ (ppm): Unavailable", fixed = TRUE)
    expect_match(output$stats, "Training RMSE (ppm):", fixed = TRUE)
    expect_false(grepl("Training RMSE (ppm): Unavailable", output$stats, fixed = TRUE))
    session$setInputs(line_nm = 0)
    expect_null(rv$calibrations$Ca)
    expect_error(output$stats, class = "shiny.silent.error")
  })
})

test_that("peak detection and raw plots remain usable without an atomic reference", {
  app <- app_modules()
  withr::local_options(libscanR.element_db = NULL)
  withr::local_envvar(LIBSCANR_ELEMENT_DB = NA_character_)
  ui <- as.character(app$mod_peaks_ui("test"))
  expect_false(grepl('<option value="Ca" selected', ui, fixed = TRUE))
  wl <- seq(390, 410, length.out = 201)
  spec <- ls_spectrum(wl, 2 + 100 * exp(-(wl - 393)^2 / 0.08),
    metadata = list(sample_id = "reference-free"))
  rv <- app_state(spec)
  shiny::testServer(app$mod_peaks_server, args = list(rv = rv), {
    session$setInputs(snr = 1, prom = 0.01, dist = 0.5,
                     elements = character(), detect = 1)
    expect_gt(nrow(rv$peaks), 0)
    raw <- rv$peaks
    expect_match(output$plot, "plotly")
    session$setInputs(elements = "Ca", detect = 2)
    expect_equal(rv$peaks, raw)
    expect_match(status(), "Annotation unavailable")
    expect_match(output$reference_state$html, "libscanR.element_db")
    expect_match(output$plot, "plotly")
    expect_identical(rv$raw_data, spec)
    session$setInputs(elements = character(), detect = 3)
    expect_match(status(), "Complete")
    expect_null(output$reference_state)
  })
})

test_that("fictional teaching provenance is visible after loading and fitting", {
  app <- app_modules(); ds <- app_fixture()
  for (i in seq_along(ds$spectra)) {
    ds$spectra[[i]]$metadata$line_source <- list(kind = "explicit_synthetic_peaks")
  }
  rv <- app_state(ds)
  shiny::testServer(app$mod_import_server, args = list(rv = rv), {
    expect_match(output$status$html, "Fictional teaching")
    expect_match(output$status$html, "not.*experimental measurements")
  })
  shiny::testServer(app$mod_calibration_server, args = list(rv = rv), {
    session$setInputs(element = "Ca", line_nm = 393.37, method = "univariate",
      internal_std = 589, window = 10, conc_col = "concentration", build = 1)
    expect_s3_class(rv$calibrations$Ca, "libs_calibration")
    expect_match(output$state$html, "Fictional teaching")
    expect_match(output$stats, "Fictional teaching")
  })
  shiny::testServer(app$mod_export_server, args = list(rv = rv), {
    rv$peaks <- data.frame(wavelength_nm = 393, intensity = 10)
    expect_identical(read.csv(output$dl_peaks)$data_origin, "explicit_synthetic_peaks")
    expect_identical(read.csv(output$dl_calibration)$data_origin, "explicit_synthetic_peaks")
    expect_match(output$summary$html, "Fictional teaching")
  })
  expect_null(app$.ls_app_teaching_note(app_fixture()))
  alias <- ds$spectra[[1]]
  alias$metadata$line_source <- NULL
  alias$metadata$line_source_other <- list(kind = "explicit_synthetic_peaks")
  expect_null(app$.ls_app_teaching_note(alias))
})


test_that("teaching export provenance follows the actual source spectra", {
  app <- app_modules(); mixed <- app_fixture()
  mixed$spectra[[2]]$metadata$line_source <- list(kind = "explicit_synthetic_peaks")
  expect_identical(app$.ls_app_teaching_origin(mixed), "includes_explicit_synthetic_peaks")
  expect_null(app$.ls_app_teaching_origin(mixed$spectra[[1]]))
  rv <- app_state(mixed)
  shiny::isolate({
    rv$peaks <- data.frame(wavelength_nm = 393, intensity = 10)
    rv$calibrations <- list(Ca = ls_calibrate(mixed, "Ca", 393.37,
      mixed$sample_info$concentration, window_nm = 10, verbose = FALSE))
  })
  shiny::testServer(app$mod_export_server, args = list(rv = rv), {
    expect_false("data_origin" %in% names(read.csv(output$dl_peaks)))
    expect_identical(read.csv(output$dl_calibration)$data_origin,
      "includes_explicit_synthetic_peaks")
  })
})

test_that("the explorer accepts ASCII SPA files including case variants", {
  app <- app_modules()
  path <- withr::local_tempfile()
  writeLines(c("Wavelength 1-0-1-1", "400 -1", "401 2"), path)
  files <- data.frame(name = "example.SPA", datapath = path)
  for (format in c("auto", "esawin")) {
    s <- app$.ls_app_upload(files, format)
    expect_equal(s$metadata$source_file, "example.SPA")
    expect_equal(as.numeric(s$intensity), c(-1, 2))
  }
})

test_that("the scan explorer keeps signed values, exclusions and teaching provenance", {
  app <- app_modules()
  rv <- app_state()
  shiny::testServer(app$mod_import_server, args = list(rv = rv), {
    session$setInputs(load_scans = 1)
    expect_true(app$.ls_has_scans(rv$raw_data))
    expect_match(output$status$html, "Fictional teaching")
  })
  shiny::testServer(app$mod_scans_server, args = list(rv = rv), {
    session$setInputs(series = "Run A", windows = app$.ls_scan_preset(), gap = "0.025")
    expect_true(demo())
    expect_identical(output$valid, "yes")
    expect_match(output$status$html, "11, 9 and 11 channels")
    expect_equal(sum(by_scan()$n), 108)
    expect_equal(sum(by_scan()$excluded), 9)
    expect_true(any(rows()$contrast < 0))
    expect_match(output$spread, "Median")
    session$setInputs(series = "Run B", windows = app$.ls_scan_preset(2))
    csv <- read.csv(output$csv)
    expect_equal(nrow(csv), 117)
    expect_true(all(csv$series == "Run B" & csv$processing == "raw"))
    session$setInputs(windows = app$.ls_scan_preset())
    expect_match(output$qc$html, "9 included readings have identical")
    expect_equal(sum(rows()$left_at_min == rows()$n_left), 9)
    session$setInputs(windows = app$.ls_scan_preset(2))
    expect_true(all(csv$data_origin == "explicit_synthetic_peaks"))
    expect_equal(unique(csv$signal_min_nm), 413.9)
    expect_equal(unique(csv$max_gap_nm), 0.025)
    expect_equal(sum(!csv$included), 9)
    expect_equal(csv$contrast, rows()$contrast)
    w <- csv$included & csv$scan <= 3
    expect_gt(mean(csv$contrast[w & csv$position %in% 8:10]),
              mean(csv$contrast[w & csv$position %in% 1:3]))
  })
})

test_that("stale scan plots and downloads clear on invalid settings and data changes", {
  app <- app_modules()
  rv <- app_state(ls_simulate_scans())
  shiny::testServer(app$mod_scans_server, args = list(rv = rv), {
    session$setInputs(series = "Run B", windows = app$.ls_scan_preset(), gap = "")
    expect_equal(output$valid, "yes")
    session$setInputs(gap = "0.01")
    expect_match(output$status$html, "wavelength gap")
    expect_identical(output$valid, "no")
    expect_error(output$csv, class = "shiny.silent.error")
    session$setInputs(gap = "", windows = "not six limits")
    expect_match(output$status$html, "six wavelengths")
    session$setInputs(windows = app$.ls_scan_preset())
    rv$processed_data <- libscanR::ls_crop(rv$raw_data, min_nm = 413)
    session$flushReact()
    expect_identical(output$valid, "no")
    session$setInputs(windows = app$.ls_scan_preset(2))
    expect_identical(output$valid, "yes")
    expect_identical(unique(read.csv(output$csv)$processing), "processed")
    app$.ls_app_admit(rv, app_fixture())
    session$flushReact()
    expect_identical(output$valid, "no")
    expect_match(output$status$html, "ls_read_scans")
    expect_error(output$csv, class = "shiny.silent.error")
  })
})

test_that("ordinary preloaded scan labels work without simulation defaults", {
  app <- app_modules()
  x <- ls_dataset(lapply(1:4, function(i) ls_spectrum(
    c(400, 401, 402), c(-1, -i, 1), list(sample_id = paste0("a", i)))),
    data.frame(sample_id = paste0("a", 1:4), series = "Test",
               scan = rep(1:2, each = 2), position = rep(1:2, 2), included = TRUE))
  rv <- app_state(x)
  shiny::testServer(app$mod_scans_server, args = list(rv = rv), {
    expect_false(demo())
    expect_match(output$status$html, "400 to 402")
    session$setInputs(series = "Test", windows = "400 400 401 401 402 402")
    expect_equal(by_scan()$median, c(-1.5, -3.5))
    expect_false("data_origin" %in% names(read.csv(output$csv)))
  })
})

test_that("the raw preview follows selected rows and keeps gaps visible", {
  app <- app_modules()
  ds <- ls_dataset(lapply(1:12, function(i) {
    ls_spectrum(c(400, 401, 402, 490, 491), c(i, -1, 0, 2, i))
  }))
  rv <- app_state(ds)
  shiny::testServer(app$mod_import_server, args = list(rv = rv), {
    expect_equal(range(preview_rows()), c(1, 12))
    expect_equal(length(preview_rows()), 10)
    expect_match(output$status$html, "Preview breaks at 1")
    session$setInputs(info_rows_selected = c(5, 11))
    preview <- jsonlite::fromJSON(output$preview, simplifyVector = FALSE)
    expect_length(preview$x$data, 2)
    expect_identical(preview$x$data[[2]]$name, "Row 11")
    expect_equal(as.numeric(preview$x$data[[2]]$y[[1]]), 11)
    expect_length(preview$x$data[[2]]$x, 6)
    expect_null(preview$x$data[[2]]$x[[4]])
  })
})

test_that("a blocked PLS-DA fit is labelled and cleared when the block changes", {
  skip_if_not_installed("pls")
  app <- app_modules()
  ds <- app_fixture()
  ds$sample_info$specimen <- rep(1:6, each = 2)
  rv <- app_state(ds)
  shiny::testServer(app$mod_chemometrics_server, args = list(rv = rv), {
    session$setInputs(plsda_col = "tissue", plsda_n = 2, plsda_validation = "blocked",
                      plsda_block = "specimen", run_plsda = 1)
    expect_identical(rv$plsda_result$validation_blocks, "specimen")
    expect_match(output$plsda_state$html, "Leave-one-block-out")
    session$setInputs(plsda_block = "")
    expect_null(rv$plsda_result)
    session$setInputs(run_plsda = 2)
    expect_null(rv$plsda_result)
    expect_match(output$plsda_state$html, "validation_blocks")
  })
})

test_that("dataset fits honour scan exclusions while raw rows remain available", {
  app <- app_modules()
  ds <- ls_simulate_scans()
  rv <- app_state(ds)
  shiny::isolate({
    fits <- app$.ls_app_dataset(rv)
    expect_equal(nrow(fits$sample_info), 216)
    expect_true(all(fits$sample_info$included))
    expect_equal(nrow(rv$raw_data$sample_info), 234)
    ds$sample_info$included[] <- FALSE
    rv$raw_data <- ds
    expect_error(app$.ls_app_dataset(rv), "inclusion flags")
    ds$sample_info$included <- rep("TRUE", nrow(ds$sample_info))
    rv$raw_data <- ds
    expect_error(app$.ls_app_dataset(rv), "inclusion flags")
  })
})

test_that("discovery fixes the full-spectrum groups before any line probe", {
  app <- app_modules()
  ds <- ls_simulate_scans()
  rv <- app_state(ds)
  withr::local_options(libscanR.element_db = NULL)
  withr::local_envvar(LIBSCANR_ELEMENT_DB = NA_character_)
  shiny::testServer(app$mod_discovery_server, args = list(rv = rv), {
    session$setInputs(mode = "shape", unit = "scan", k = "2 3 4 5", run = 1,
                      source = "db", symbols = "X", width = 1, tolerance = 0.15)
    expect_identical(output$ready, "yes")
    expect_identical(output$probed, "no")
    expect_equal(nrow(rv$discovery$scores), 18L)
    expect_equal(nrow(rv$discovery$assignments), 216L)
    expect_null(rv$probe)
    fixed <- rv$discovery
    session$setInputs(probe = 1)
    expect_null(rv$probe)
    expect_match(output$line_state$html, "No atomic reference")
    session$setInputs(source = "demo", probe = 2)
    expect_equal(sum(rv$probe$lines$status == "ok"), 2)
    expect_identical(output$plottable, "yes")
    expect_match(output$line_state$html, "Fictional")
    expect_identical(rv$discovery, fixed)
    session$setInputs(tolerance = 0.125)
    expect_null(rv$probe)
    expect_identical(rv$discovery, fixed)
    session$setInputs(source = "manual", csv = "element,wavelength_nm\nOther,800", probe = 3)
    expect_identical(output$probed, "yes")
    expect_identical(output$plottable, "no")
    expect_identical(rv$probe$lines$status, "outside_range")
    session$setInputs(csv = "element,wavelength_nm\nCandidate,412", probe = 4)
    expect_equal(nrow(rv$probe$values), 216L)
    expect_identical(rv$discovery, fixed)
    session$setInputs(mode = "raw")
    expect_null(rv$discovery)
    expect_null(rv$probe)
    session$setInputs(run = 2)
    expect_equal(rv$discovery$mode, "raw")
    session$setInputs(probe = 5)
    expect_identical(output$plottable, "yes")
    app$.ls_app_admit(rv, ds)
    session$flushReact()
    expect_null(rv$discovery)
    expect_null(rv$probe)
    expect_false(grepl("Complete", output$state$html))
  })
})

test_that("discovery requires valid inputs and only offers matching demo lines", {
  app <- app_modules()
  rv <- app_state(app_fixture())
  shiny::testServer(app$mod_discovery_server, args = list(rv = rv), {
    session$setInputs(mode = "raw", unit = "spectrum", k = "2 3", run = 1)
    expect_identical(output$ready, "yes")
    session$setInputs(source = "demo", width = 1, tolerance = 0.15, probe = 1)
    expect_match(output$line_state$html, "Fictional lines require")
    expect_null(rv$probe)
    session$setInputs(k = "1 2", run = 2)
    expect_null(rv$discovery)
    expect_match(output$state$html, "integer cluster counts")
    session$setInputs(k = "2", run = 3)
    expect_identical(output$ready, "yes")
    rv$processed_data <- ls_normalize(rv$raw_data, "max")
    session$flushReact()
    expect_null(rv$discovery)
  })
})

test_that("the configured reference keeps nearby non-target lines for ambiguity checks", {
  app <- app_modules()
  ds <- ls_simulate_scans()
  lines <- data.frame(element = c("A", "B", "A"), wavelength_nm = c(412, 412.05, 414),
    ionization = 1, wavelength_medium = c("air", "air", "vacuum"),
    source = "fictional", aki = 1)
  path <- withr::local_tempfile(fileext = ".csv")
  utils::write.csv(lines, path, row.names = FALSE)
  withr::local_options(libscanR.element_db = path)
  expect_error(app$.ls_probe_input(ds, "db", "", "A", "", FALSE), "mixes air and vacuum")
  expect_error(app$.ls_probe_input(ds, "manual", "bad\nline", "", "", FALSE), "CSV header")
  selectors <- app$.ls_probe_input(ds, "db", "", "A", "air", FALSE)
  expect_identical(selectors$targets, "A")
  expect_equal(selectors$lines$element, c("A", "B"))
  probe <- ls_probe_elements(ds, ls_discover(ds, unit = "scan"), selectors$lines,
                             elements = selectors$targets)
  expect_identical(probe$lines$element, "A")
  expect_true(probe$lines$ambiguous)
})

test_that("projection choices always include PCA and load optional engines on demand", {
  app <- app_modules()
  none <- app$.ls_map_methods(function(pkg) FALSE)
  expect_identical(none$choices, c(PCA = "pca"))
  expect_identical(unname(none$missing), c("Rtsne", "uwot", "songR", "sorenR"))
  partial <- app$.ls_map_methods(function(pkg) pkg %in% c("uwot", "sorenR"))
  expect_identical(unname(partial$choices), c("pca", "umap", "soren"))
  all <- app$.ls_map_methods(function(pkg) TRUE)
  expect_identical(unname(all$choices), c("pca", "tsne", "umap", "song", "soren"))
  expect_length(all$missing, 0L)
})

test_that("requested maps and probes share discovery but keep independent settings", {
  app <- app_modules()
  ds <- ls_simulate_scans()
  rv <- app_state(ds)
  shiny::testServer(app$mod_discovery_server, args = list(rv = rv), {
    session$setInputs(mode = "shape", unit = "scan", k = "2 3 4 5", run = 1,
                      methods = "pca", seed = 42, source = "demo", width = 1, tolerance = 0.15)
    fixed <- rv$discovery
    expect_identical(output$mapped, "no")
    expect_null(embedding())
    session$setInputs(embed = 1)
    expect_identical(output$mapped, "yes")
    expect_match(output$embed_state$html, "1 projection of 18 observations")
    expect_true(nzchar(output$embedding$src))
    expect_match(output$embed_diagnostics, "Neighbour recall")
    mapped <- embedding()
    expect_equal(nrow(mapped$scores), 18L)
    expect_equal(as.character(mapped$scores$cluster), as.character(fixed$scores$cluster))
    expect_null(rv$probe)
    session$setInputs(probe = 1)
    expect_identical(output$probed, "yes")
    expect_identical(embedding(), mapped)
    session$setInputs(width = 2)
    expect_identical(output$probed, "no")
    expect_identical(embedding(), mapped)
    session$setInputs(probe = 2)
    probed <- rv$probe
    session$setInputs(seed = 17)
    expect_identical(output$mapped, "no")
    expect_identical(rv$probe, probed)
    session$setInputs(embed = 2)
    expect_match(output$embed_state$html, "seed 17")
    expect_identical(rv$discovery, fixed)
    session$setInputs(methods = character())
    expect_null(embedding())
    session$setInputs(embed = 3)
    expect_match(output$embed_state$html, "at least one projection")
    expect_identical(rv$probe, probed)
    session$setInputs(methods = "pca", seed = -1, embed = 4)
    expect_match(output$embed_state$html, "integer seed")
    expect_null(embedding())
    session$setInputs(seed = 42, embed = 5)
    expect_identical(output$mapped, "yes")
    session$setInputs(run = 2)
    expect_null(embedding())
    expect_null(rv$probe)
    session$setInputs(embed = 6)
    expect_identical(output$mapped, "yes")
    app$.ls_app_admit(rv, ds)
    session$flushReact()
    expect_null(embedding())
    expect_null(rv$discovery)
    session$setInputs(embed = 7)
    expect_match(output$embed_state$html, "Discover clusters")
    expect_null(embedding())
  })
})

test_that("heatmap labels are aligned by acquisition and constant within each scan", {
  app <- app_modules()
  ds <- ls_simulate_scans()
  d <- ls_discover(ds, unit = "scan")
  ds$sample_info$level[1] <- "Excluded"
  ds$sample_info <- ds$sample_info[rev(seq_len(nrow(ds$sample_info))), ]
  labels <- app$.ls_heat_annotations(ds, d)
  expect_identical(labels$sample_id, d$assignments$sample_id)
  expect_named(labels, c("sample_id", "series", "pass", "level"))
  expect_false("Excluded" %in% labels$level)
  ds$sample_info$level[1] <- "Changed"
  expect_error(ls_heatmap_data(d, annotations = app$.ls_heat_annotations(ds, d)), "constant")
  ds$sample_info$level <- ds$sample_info$sample_id
  expect_error(app$.ls_heat_annotations(ds, d), "20 categories")
  expect_error(app$.ls_heat_annotations(app_fixture(), d), "No series")
  expect_identical(unname(app$.ls_heat_views()), c("regions", "overview", "distance"))
})

test_that("heatmap views and downloads follow the current discovery and line panel", {
  skip_if_not_installed("ComplexHeatmap")
  skip_if_not_installed("circlize")
  app <- app_modules()
  rv <- app_state(ls_simulate_scans())
  shiny::testServer(app$mod_discovery_server, args = list(rv = rv), {
    session$setInputs(heat_run = 1)
    expect_match(output$heat_state$html, "Discover clusters")
    session$setInputs(mode = "shape", unit = "scan", k = "2 3 4 5", run = 1,
                      source = "demo", width = 1, tolerance = 0.15,
                      heat_view = "regions", heat_order = "cluster", heat_annotations = TRUE)
    fixed <- rv$discovery
    expect_identical(output$heat_ready, "no")
    session$setInputs(heat_run = 2)
    expect_identical(output$heat_ready, "yes")
    expect_match(output$heat_state$html, "18 observations")
    expect_true(nzchar(output$heatmap$src))
    expect_null(heat_result()$data$elements)
    session$setInputs(heat_order = "acquisition")
    expect_identical(output$heat_ready, "no")
    expect_error(output$heat_pdf, class = "shiny.silent.error")
    session$setInputs(heat_view = "combined", heat_run = 3)
    expect_match(output$heat_state$html, "Probe supported lines")
    session$setInputs(probe = 1)
    expect_true(all(c("elements", "combined") %in% app$.ls_heat_views(rv$probe)))
    session$setInputs(heat_run = 4)
    expect_identical(output$heat_ready, "yes")
    expect_identical(dim(heat_result()$data$elements), c(2L, 18L))
    expect_identical(heat_result()$data$metadata$unit_id, seq_len(18L))
    expect_true(nzchar(output$heatmap$src))
    pdf_file <- output$heat_pdf
    expect_true(file.size(pdf_file) > 1024)
    expect_identical(rawToChar(readBin(pdf_file, "raw", 4L)), "%PDF")
    expect_identical(rv$discovery, fixed)
    session$setInputs(seed = 17)
    expect_identical(output$heat_ready, "yes")
    session$setInputs(heat_view = "elements", heat_run = 5)
    expect_true(nzchar(output$heatmap$src))
    session$setInputs(width = 2)
    expect_identical(output$heat_ready, "no")
    session$setInputs(source = "manual", csv = "element,wavelength_nm\nOther,800", probe = 2)
    expect_false("elements" %in% app$.ls_heat_views(rv$probe))
    session$setInputs(heat_view = "distance", heat_run = 6)
    expect_identical(output$heat_ready, "yes")
    expect_true(nzchar(output$heatmap$src))
    session$setInputs(heat_annotations = FALSE)
    expect_identical(output$heat_ready, "no")
    session$setInputs(heat_view = "overview", heat_run = 7)
    expect_true(nzchar(output$heatmap$src))
    session$setInputs(unit = "spectrum")
    expect_null(heat_result())
    expect_null(rv$discovery)
  })
})
