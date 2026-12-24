# Import module
mod_import_ui <- function(id) {
  ns <- shiny::NS(id)
  bslib::layout_sidebar(
    fillable = FALSE,
    sidebar = bslib::sidebar(
      title = "Data import", width = 280,
      shiny::selectInput(ns("format"), "Format",
                         choices = c("Auto-detect" = "auto",
                                     "Generic CSV/TSV" = "generic",
                                     "SciAps" = "sciaps",
                                     "ESAWIN ASCII" = "esawin",
                                     "Applied Spectra" = "aurora")),
      shiny::fileInput(ns("file"), "Upload spectrum (CSV/TSV/TXT/SPA)",
                       accept = c(".csv", ".tsv", ".txt", ".spa"),
                       multiple = TRUE),
      shiny::helpText("Files must share a wavelength axis and have distinct sample IDs. A failed batch leaves the previous data loaded."),
      shiny::conditionalPanel("output.loaded === 'yes'", ns = ns,
        shiny::actionButton(ns("discovery"), "Open Discovery", class = "btn-primary w-100")
      ),
      shiny::hr(),
      shiny::strong("Simulated datasets"),
      shiny::actionButton(ns("load_scans"), "Explore repeated scans",
                          class = "btn-primary w-100"),
      shiny::actionButton(ns("load_tissue"), "Tissue dataset",
                          class = "btn-outline-primary w-100"),
      shiny::actionButton(ns("load_cal"), "Calibration dataset",
                          class = "btn-outline-primary w-100"),
      shiny::actionButton(ns("load_spatial"), "Spatial dataset",
                          class = "btn-outline-primary w-100")
    ),
    shiny::uiOutput(ns("status")),
    shiny::conditionalPanel("output.loaded !== 'yes'", ns = ns,
      shiny::div(class = "ls-welcome",
        shiny::div(class = "ls-eyebrow", "Spectrum explorer"),
        shiny::h2("Explore patterns across spectra"),
        shiny::p("Upload files or choose a simulation. The repeated scan example opens a map of signed band contrasts."),
        shiny::tags$ol(
          shiny::tags$li(shiny::strong("Inspect the signal"), "Compare the raw spectra and check their sample IDs."),
          shiny::tags$li(shiny::strong("Discover clusters"), "Group observations by their spectra before supplying any element or reference lines."),
          shiny::tags$li(shiny::strong("Probe candidate lines"), "Compare local signals across the clusters and check ambiguous matches.")
        ),
        shiny::p("For your own repeated scans, load files in verified acquisition order with ",
          shiny::code("ls_read_scans()"), " and open ", shiny::code("ls_run_app(data = x)"),
          ". Browser uploads keep spectra separate without inferring scan order.")
      )
    ),
    shiny::conditionalPanel("output.loaded === 'yes'", ns = ns,
      bslib::card(
        fill = FALSE,
        bslib::card_header("Raw spectra", shiny::textOutput(ns("scope"), inline = TRUE)),
        plotly::plotlyOutput(ns("preview"), height = "320px")
      ),
      bslib::card(
        fill = FALSE,
        bslib::card_header("Sample information"),
        DT::DTOutput(ns("info"))
      )
    )
  )
}

mod_import_server <- function(id, rv) {
  shiny::moduleServer(id, function(input, output, session) {
    shiny::observeEvent(input$file, {
      shiny::req(input$file)
      result <- .ls_app_attempt(.ls_app_upload(input$file, input$format),
        function(text) rv$import_error <- text)
      if (result$ok) {
        .ls_app_admit(rv, result$value)
      }
    })

    load_example <- function(data) {
      result <- .ls_app_attempt(data, function(text) rv$import_error <- text)
      if (result$ok) .ls_app_admit(rv, result$value)
    }
    shiny::observeEvent(input$load_scans, load_example(libscanR::ls_simulate_scans()))
    shiny::observeEvent(input$load_tissue, load_example(libscanR::ls_example_data("tissue")))
    shiny::observeEvent(input$load_cal, load_example(libscanR::ls_example_data("calibration")))
    shiny::observeEvent(input$load_spatial, load_example(libscanR::ls_example_data("spatial")))

    output$loaded <- shiny::renderText(if (is.null(rv$raw_data)) "no" else "yes")
    shiny::outputOptions(output, "loaded", suspendWhenHidden = FALSE)
    preview_rows <- shiny::reactive({
      x <- shiny::req(rv$raw_data)
      if (!inherits(x, "libs_dataset")) return(1L)
      chosen <- input$info_rows_selected
      if (length(chosen) && is.numeric(chosen) && all(chosen %in% seq_len(x$n_spectra))) {
        return(utils::head(chosen, 10))
      }
      round(seq(1, x$n_spectra, length.out = min(10L, x$n_spectra)))
    })
    output$scope <- shiny::renderText({
      x <- shiny::req(rv$raw_data)
      if (!inherits(x, "libs_dataset")) return("Average over shots")
      how <- if (length(input$info_rows_selected)) "selected" else "evenly spaced"
      sprintf("Shot means for %d %s rows. Select up to 10 rows below to compare.", length(preview_rows()), how)
    })
    axis_breaks <- shiny::reactive({
      step <- diff(shiny::req(rv$raw_data)$wavelength)
      which(step > 5 * stats::median(step))
    })
    output$status <- shiny::renderUI({
      error <- if (!is.null(rv$import_error)) {
        paste(rv$import_error, if (is.null(rv$raw_data)) "No data are loaded."
              else "The previously loaded data are retained.")
      } else NULL
      if (is.null(rv$raw_data)) {
        return(.ls_app_status(error %||%
          "No data loaded yet. Upload a spectrum or load an example."))
      }
      if (inherits(rv$raw_data, "libs_spectrum")) {
        txt <- sprintf("Spectrum loaded: %d channels, %d shots, range %.1f-%.1f nm.",
                       rv$raw_data$n_channels, rv$raw_data$n_shots,
                       rv$raw_data$range_nm[1], rv$raw_data$range_nm[2])
      } else {
        txt <- sprintf("Dataset loaded: %d spectra, %d channels, range %.1f-%.1f nm.",
                       rv$raw_data$n_spectra, rv$raw_data$n_channels,
                       rv$raw_data$range_nm[1], rv$raw_data$range_nm[2])
      }
      gaps <- axis_breaks()
      gap_note <- if (length(gaps)) sprintf("Preview breaks at %d axis steps above five times the median spacing.", length(gaps))
      scan_note <- if (.ls_has_scans(rv$raw_data)) {
        "Calibration and Chemometrics use included positions. Peaks always uses the first spectrum, even if excluded."
      }
      .ls_app_status(paste(c(error, txt, gap_note, scan_note, .ls_app_teaching_note(rv$raw_data)), collapse = " "))
    })

    output$preview <- plotly::renderPlotly({
      x <- shiny::req(rv$raw_data)
      # Keep the payload numeric for long detector axes. Separating large
      # axis jumps avoids drawing a continuous trace over missing channels.
      wl <- x$wavelength
      gaps <- axis_breaks()
      idx <- seq_along(wl)
      if (length(gaps)) {
        idx <- append(idx, rep(NA_integer_, length(gaps)))
        idx <- idx[order(c(seq_along(wl), gaps + 0.5))]
      }
      intensity <- if (inherits(x, "libs_spectrum")) {
        matrix(colMeans(x$intensity), nrow = 1L)
      } else x$intensity_matrix[preview_rows(), , drop = FALSE]
      p <- plotly::plot_ly()
      for (i in seq_len(nrow(intensity))) {
        p <- plotly::add_lines(p, x = wl[idx], y = intensity[i, idx],
          line = list(color = "#086D73", width = 1.2), opacity = if (nrow(intensity) > 1) 0.6 else 1,
          connectgaps = FALSE, name = paste("Row", preview_rows()[i]),
          hovertemplate = "%{x} nm<br>%{y:.5g} a.u.")
      }
      p <- plotly::layout(p, showlegend = FALSE, hovermode = "closest",
        xaxis = list(title = "Wavelength (nm)"), yaxis = list(title = "Intensity (a.u.)"),
        margin = list(l = 65, r = 15, t = 10, b = 50))
      plotly::config(p, displaylogo = FALSE)
    })

    output$info <- DT::renderDT({
      shiny::req(rv$raw_data)
      if (inherits(rv$raw_data, "libs_spectrum")) {
        df <- data.frame(
          key = names(rv$raw_data$metadata),
          value = vapply(rv$raw_data$metadata, function(v) {
            paste(as.character(v), collapse = ", ")
          }, character(1)),
          stringsAsFactors = FALSE
        )
      } else {
        df <- as.data.frame(rv$raw_data$sample_info)
      }
      DT::datatable(df, selection = if (inherits(rv$raw_data, "libs_dataset")) "multiple" else "none",
        options = list(pageLength = 6, dom = "tip", scrollX = TRUE))
    })
  })
}
