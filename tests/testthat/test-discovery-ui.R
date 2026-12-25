discovery_module <- function() {
  for (pkg in c("shiny", "bslib", "DT")) skip_if_not_installed(pkg)
  env <- new.env(parent = globalenv())
  path <- system.file("shiny", "libscanR", "modules", package = "libscanR")
  if (!nzchar(path)) path <- test_path("..", "..", "inst", "shiny", "libscanR", "modules")
  for (file in c("00_helpers.R", "mod_scans.R", "mod_discovery.R")) {
    sys.source(file.path(path, file), envir = env)
  }
  env
}

test_that("discovery UI offers metric views with scan labels independent of optional engines", {
  app <- discovery_module()
  ui <- as.character(app$mod_discovery_ui("discovery"))
  expect_match(ui, 'value="mds"')
  expect_match(ui, "Metric MDS")
  expect_match(ui, "discovery-baseline")
  expect_match(ui, "discovery-pair_a")
  expect_match(ui, "discovery-effect_source")
  expect_match(ui, "discovery-shepard_on")
  x <- ls_simulate_scans()
  d <- ls_discover(x, unit = "scan")
  choices <- app$.ls_pair_choices(d)
  expect_identical(unname(choices), as.character(d$scores$unit_id))
  expect_match(names(choices)[10], "Run B / 1")
  probe <- ls_probe_elements(x, d, data.frame(element = c("A", "B", "C"),
                                               wavelength_nm = c(412, 700, 414)))
  expect_identical(unname(app$.ls_line_choices(probe)), c("full", "1", "3"))
  expect_identical(unname(app$.ls_line_choices(NULL)), "full")
})

test_that("effect metadata are joined by ID before choosing complete scans", {
  app <- discovery_module()
  x <- ls_simulate_scans()
  d <- ls_discover(x, unit = "scan", baseline = "median")
  full <- app$.ls_effect_fit(x, d, "level", "pass", TRUE, NULL)
  expect_equal(nlevels(full$design$source), 6L)
  expect_identical(nrow(full$design), 18L)
  expect_error(app$.ls_effect_fit(x, d, "level", "pass", FALSE, NULL), "balanced")
  expect_error(app$.ls_effect_fit(x, d, "level", "level", FALSE, NULL), "two different")
  expect_error(app$.ls_effect_fit(x, d, "level", "pass", TRUE, "Missing"), "present")
  sub <- app$.ls_effect_fit(x, d, "level", "pass", TRUE, c("Blank", "Check"))
  expect_equal(nrow(sub$design), 12L)
  keep <- x$sample_info$level != "Strong" & x$sample_info$included
  ref <- ls_discover(x[keep], unit = "scan", baseline = "median")
  expect_equal(sub$shares, ls_scan_effects(ref, sub$design$source, sub$design$pass)$shares)
  x$sample_info$level[1L] <- "Excluded"
  expect_equal(app$.ls_effect_fit(x, d, "level", "pass", TRUE, NULL)$shares, full$shares)
  x$sample_info$level[2L] <- "Other"
  expect_error(app$.ls_effect_fit(x, d, "level", "pass", TRUE, "Other"), "constant")
  x$sample_info <- x$sample_info[rev(seq_len(nrow(x$sample_info))), ]
  expect_identical(app$.ls_unit_metadata(x, d, "pass")$pass, rep(1:3, 6L))
})

test_that("projection diagnostics, paired spectra and effects update without changing discovery", {
  app <- discovery_module()
  rv <- shiny::reactiveValues(raw_data = ls_simulate_scans())
  shiny::testServer(app$mod_discovery_server, args = list(rv = rv), {
    session$setInputs(mode = "shape", unit = "scan", baseline = "median", k = "2 3", run = 1,
      source = "demo", width = 1, tolerance = .15, pair_a = "1", pair_b = "4", pair_line = "full",
      effect_source = "level", effect_pass = "pass", effect_series = TRUE,
      methods = c("pca", "mds"), seed = 42, shepard_on = TRUE)
    expect_identical(output$ready, "yes")
    fixed <- rv$discovery
    expect_identical(fixed$baseline, "median")
    expect_true(nzchar(output$pair$src))
    session$setInputs(embed = 1)
    expect_identical(output$mapped, "yes")
    expect_true(nzchar(output$embedding$src))
    expect_true(nzchar(output$shepard$src))
    expect_match(output$embed_diagnostics, "Trustworthiness")
    expect_identical(embedding()$diagnostics$method, c("pca", "mds"))
    session$setInputs(probe = 1, effect_run = 1)
    expect_identical(output$effect_ready, "yes")
    expect_match(output$effect_state$html, "18 scan means")
    for (view in c("shares", "scores", "loadings", "adjusted")) {
      session$setInputs(effect_view = view)
      expect_true(nzchar(output$effects$src))
    }
    session$setInputs(pair_line = "1")
    expect_true(nzchar(output$pair$src))
    session$setInputs(pair_a = "4")
    expect_error(output$pair, "two different")
    session$setInputs(pair_b = "5", effect_levels = c("Blank", "Check"))
    expect_identical(output$effect_ready, "no")
    session$setInputs(effect_run = 2)
    expect_match(output$effect_state$html, "12 scan means")
    expect_identical(fixed, rv$discovery)
    expect_identical(output$probed, "yes")
    expect_identical(output$mapped, "yes")
    session$setInputs(effect_series = FALSE, effect_run = 3)
    expect_identical(output$effect_ready, "no")
    expect_match(output$effect_state$html, "balanced")
    session$setInputs(effect_series = TRUE, effect_run = 4)
    expect_identical(output$effect_ready, "yes")
    session$setInputs(width = 2)
    expect_identical(output$effect_ready, "yes")
    expect_error(output$pair, class = "shiny.silent.error")
    session$setInputs(baseline = "none")
    expect_identical(output$effect_ready, "no")
    expect_identical(output$mapped, "no")
    expect_identical(output$ready, "no")
    expect_null(rv$probe)
  })
})
