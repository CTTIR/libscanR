# libscanR Shiny Application
# Do not call library() here — use namespace-qualified functions.

# Source module files from the same directory tree
.module_dir <- file.path(
  system.file("shiny", "libscanR", package = "libscanR"),
  "modules"
)
if (!nzchar(.module_dir) || !dir.exists(.module_dir)) {
  # Fallback when running via runApp() from the installed location
  .module_dir <- file.path(getwd(), "modules")
}
for (.f in list.files(.module_dir, pattern = "\\.R$", full.names = TRUE)) {
  source(.f, local = TRUE)
}

ui <- bslib::page_navbar(
  title = "libscanR", id = "workspace",
  theme = bslib::bs_theme(
    version = 5,
    bootswatch = "flatly",
    primary = "#086D73",
    secondary = "#A23B72",
    "font-scale" = 0.9
  ),
  header = shiny::tags$head(
    shiny::tags$link(rel = "stylesheet", href = "custom.css")
  ),
  bslib::nav_panel("Import", mod_import_ui("import")),
  bslib::nav_panel("Discovery", mod_discovery_ui("discovery")),
  bslib::nav_panel("Scans", mod_scans_ui("scans")),
  bslib::nav_panel("Preprocess", mod_preprocess_ui("preprocess")),
  bslib::nav_panel("Peaks", mod_peaks_ui("peaks")),
  bslib::nav_panel("Calibration", mod_calibration_ui("calibration")),
  bslib::nav_panel("Chemometrics", mod_chemometrics_ui("chemometrics")),
  bslib::nav_panel("Export", mod_export_ui("export")),
  bslib::nav_spacer(),
  bslib::nav_item(
    shiny::tags$a(
      utils::getFromNamespace(".cttir_brand_logo", "libscanR")(height = 42, mode = "dark"),
      href = "https://github.com/CTTIR/libscanR",
      target = "_blank", rel = "noopener noreferrer",
      title = "Open the libscanR repository"
    )
  )
)

server <- function(input, output, session) {
  preload_error <- NULL
  initial <- tryCatch(libscanR:::.ls_app_data(
    shiny::getShinyOption("libscanR.data", default = NULL)),
    error = function(e) {
      preload_error <<- conditionMessage(e)
      NULL
    })
  rv <- shiny::reactiveValues(
    raw_data = initial,
    import_error = preload_error,
    processed_data = NULL,
    discovery = NULL,
    probe = NULL,
    peaks = NULL,
    calibrations = list(),
    pca_result = NULL,
    plsda_result = NULL,
    cluster_result = NULL
  )

  shiny::observeEvent(rv$raw_data, {
    rv$processed_data <- NULL
    .ls_app_clear_results(rv)
  }, ignoreInit = TRUE, ignoreNULL = FALSE, priority = 100)
  shiny::observeEvent(rv$processed_data, {
    .ls_app_clear_results(rv)
  }, ignoreInit = TRUE, ignoreNULL = FALSE, priority = 100)

  mod_import_server("import", rv)
  mod_discovery_server("discovery", rv)
  shiny::observeEvent(input[["import-discovery"]], {
    shiny::updateNavbarPage(session, "workspace", selected = "Discovery")
  })
  mod_scans_server("scans", rv)
  shiny::observeEvent(input[["import-load_scans"]], {
    if (is.null(rv$import_error)) {
      shiny::updateNavbarPage(session, "workspace", selected = "Scans")
    }
  }, priority = -10)
  mod_preprocess_server("preprocess", rv)
  mod_peaks_server("peaks", rv)
  mod_calibration_server("calibration", rv)
  mod_chemometrics_server("chemometrics", rv)
  mod_export_server("export", rv)
}

shiny::shinyApp(ui, server)
