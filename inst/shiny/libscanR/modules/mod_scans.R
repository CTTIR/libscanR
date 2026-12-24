# Repeated scans use explicit acquisition labels. Browser file order cannot
# establish a scan design, even when every input contains exactly one shot.
.ls_has_scans <- function(x) {
  inherits(x, "libs_dataset") &&
    all(c("series", "scan", "position", "included") %in% names(x$sample_info)) &&
    all(vapply(x$spectra, function(s) s$n_shots == 1, logical(1)))
}

.ls_is_scan_demo <- function(x) {
  .ls_has_scans(x) && identical(.ls_app_teaching_origin(x), "explicit_synthetic_peaks") &&
    all(c("level", "pass", "floor_added", "interference_added") %in% names(x$sample_info)) &&
    identical(x$range_nm, c(410, 416))
}

.ls_scan_preset <- function(offset = 0) {
  paste(sprintf("%.2f", c(411.50, 411.75, 411.90, 412.10, 412.25, 412.50) + offset),
        collapse = " ")
}

.ls_app_band <- function(x, windows, gap) {
  limits <- suppressWarnings(as.numeric(strsplit(trimws(windows), "[[:space:]]+")[[1]]))
  if (length(limits) != 6 || any(!is.finite(limits))) {
    cli::cli_abort("Enter six wavelengths separated by spaces. Use a decimal point.")
  }
  gap <- if (nzchar(trimws(gap))) suppressWarnings(as.numeric(gap)) else NULL
  data <- libscanR::ls_scan_bands(x, list(Contrast = limits), max_gap_nm = gap)
  qc <- libscanR::ls_scan_qc(x, range_nm = limits[1:2])
  stopifnot(identical(qc$sample_id, data$sample_id))
  data$left_at_min <- qc$at_min
  data$left_negative <- qc$negative
  for (i in seq_along(limits)) {
    field <- c("left_min", "left_max", "signal_min", "signal_max", "right_min", "right_max")[i]
    data[[paste0(field, "_nm")]] <- limits[i]
  }
  data$max_gap_nm <- gap %||% NA_real_
  origin <- .ls_app_teaching_origin(x)
  if (!is.null(origin)) data$data_origin <- origin
  data
}

mod_scans_ui <- function(id) {
  ns <- shiny::NS(id)
  bslib::layout_sidebar(
    fillable = FALSE,
    sidebar = bslib::sidebar(
      title = "Repeated scans", width = 300,
      shiny::selectInput(ns("series"), "Series", choices = character()),
      shiny::conditionalPanel("output.demo === 'yes'", ns = ns,
        shiny::div(class = "ls-preset",
          shiny::actionButton(ns("first"), "412 nm", class = "btn-outline-primary"),
          shiny::actionButton(ns("second"), "414 nm", class = "btn-outline-primary")
        )
      ),
      shiny::textAreaInput(ns("windows"), "Band limits (nm)", rows = 2,
        placeholder = "Left pair, signal pair, right pair"),
      shiny::helpText("Enter six numbers separated by spaces. Each pair includes both limits. The signal mean minus the average of both flank means gives the signed contrast."),
      shiny::textInput(ns("gap"), "Maximum channel step (nm)", placeholder = "Optional"),
      shiny::helpText("Set a positive limit to reject windows crossing gaps. A blank field leaves this check off."),
      shiny::conditionalPanel("output.valid === 'yes'", ns = ns,
        shiny::downloadButton(ns("csv"), "Series contrasts (CSV)", class = "btn-primary w-100")
      ),
      shiny::helpText("The CSV includes flagged positions and all window limits. Summaries use included positions only.")
    ),
    shiny::uiOutput(ns("status")),
    shiny::conditionalPanel("output.valid === 'yes'", ns = ns,
      shiny::uiOutput(ns("metrics")),
      shiny::div(class = "ls-charts",
        bslib::card(fill = FALSE,
          bslib::card_header("Signed contrast by position"),
          shiny::plotOutput(ns("map"), height = "320px"),
          shiny::p(class = "ls-note", "Grey cells mark excluded positions. The colour scale follows the selected series.")
        ),
        bslib::card(fill = FALSE,
          bslib::card_header("Variation within each scan"),
          plotly::plotlyOutput(ns("spread"), height = "320px"),
          shiny::p(class = "ls-note", "Each dot represents one included position. Orange diamonds mark scan medians.")
        )
      ),
      bslib::card(fill = FALSE,
        bslib::card_header("Technical summaries"),
        DT::DTOutput(ns("summary")),
        shiny::uiOutput(ns("qc")),
        shiny::p(class = "ls-note", "Repeated positions describe technical variation. They do not establish independent replication or elemental identity.")
      )
    )
  )
}

mod_scans_server <- function(id, rv) {
  shiny::moduleServer(id, function(input, output, session) {
    current <- shiny::reactive(rv$processed_data %||% rv$raw_data)
    demo <- shiny::reactive(.ls_is_scan_demo(rv$raw_data))
    output$demo <- shiny::renderText(if (demo()) "yes" else "no")
    shiny::outputOptions(output, "demo", suspendWhenHidden = FALSE)
    shiny::observeEvent(rv$raw_data, {
      x <- rv$raw_data
      series <- if (.ls_has_scans(x)) unique(as.character(x$sample_info$series)) else character()
      shiny::updateSelectInput(session, "series", choices = series)
      shiny::updateTextAreaInput(session, "windows", value = if (demo()) .ls_scan_preset() else "")
      shiny::updateTextInput(session, "gap", value = "")
    }, ignoreNULL = FALSE)
    shiny::observeEvent(input$first, {
      if (demo()) shiny::updateTextAreaInput(session, "windows", value = .ls_scan_preset())
    })
    shiny::observeEvent(input$second, {
      if (demo()) shiny::updateTextAreaInput(session, "windows", value = .ls_scan_preset(2))
    })

    band <- shiny::reactive({
      x <- current()
      if (!.ls_has_scans(x)) {
        return("Choose Explore repeated scans under Import or preload a single-shot dataset from ls_read_scans().")
      }
      if (!nzchar(trimws(input$windows %||% ""))) {
        return(sprintf("Enter the left, signal and right limits within %g to %g nm.", min(x$wavelength), max(x$wavelength)))
      }
      tryCatch(.ls_app_band(x, input$windows, input$gap %||% ""),
               error = function(e) conditionMessage(e))
    })
    selected <- shiny::reactive({
      values <- band()
      if (is.character(values)) return(values)
      i <- as.character(values$series) == (input$series %||% "")
      if (!any(i)) return("Choose a series.")
      values[i, ]
    })
    output$valid <- shiny::renderText(if (is.data.frame(selected())) "yes" else "no")
    shiny::outputOptions(output, "valid", suspendWhenHidden = FALSE)
    output$status <- shiny::renderUI({
      values <- selected()
      if (is.character(values)) return(.ls_app_status(values))
      source <- if (is.null(rv$processed_data)) "Raw data" else "Applied preprocessing"
      note <- if (demo()) {
        "Fictional scans. In Run B, inspect positions 8 to 10 at 414 nm for added interference."
      } else .ls_app_teaching_note(current())
      .ls_app_status(paste(c(paste0(source, " / ", input$series, "."),
        sprintf("The left, signal and right windows contain %d, %d and %d channels.",
          values$n_left[1], values$n_signal[1], values$n_right[1]), note), collapse = " "))
    })
    rows <- shiny::reactive({
      values <- selected()
      shiny::req(is.data.frame(values))
      values
    })
    by_scan <- shiny::reactive(libscanR::ls_scan_summary(rows()))
    output$metrics <- shiny::renderUI({
      data <- rows()
      y <- data$contrast[data$included]
      metric <- function(label, value) shiny::div(shiny::span(label), shiny::strong(value))
      shiny::div(class = "ls-metrics",
        metric("Scans", nrow(by_scan())),
        metric("Included", length(y)),
        metric("Excluded", sum(!data$included)),
        metric("Pooled median", if (length(y)) sprintf("%.3g", stats::median(y)) else "Unavailable"))
    })
    output$map <- shiny::renderPlot({
      libscanR::ls_plot_scans(rows()) +
        ggplot2::labs(caption = NULL) +
        ggplot2::guides(y = ggplot2::guide_axis(check.overlap = TRUE)) +
        ggplot2::theme(legend.position = "bottom", strip.text = ggplot2::element_blank(),
                       axis.text = ggplot2::element_text(size = 9))
    }, res = 96, alt = "Signed contrast by scan and position. Grey tiles show excluded readings.")
    output$spread <- plotly::renderPlotly({
      data <- rows()
      data <- data[data$included, ]
      shiny::validate(shiny::need(nrow(data) > 0, "No included positions."))
      med <- by_scan()
      med <- med[med$n > 0, ]
      p <- plotly::plot_ly(x = data$scan, y = data$contrast, text = data$position,
        type = "scatter", mode = "markers", name = "Position",
        marker = list(color = "#086D73", size = 7, opacity = 0.6),
        hovertemplate = "Scan %{x} / position %{text}<br>Contrast %{y:.5g}<extra></extra>")
      p <- plotly::add_trace(p, inherit = FALSE, x = med$scan, y = med$median,
        type = "scatter", mode = "markers", name = "Median",
        marker = list(symbol = "diamond", size = 10, color = "#C35319",
                      line = list(color = "white", width = 1)),
        hovertemplate = "Scan %{x}<br>Median %{y:.5g}<extra></extra>")
      scans <- sort(unique(data$scan))
      labels <- scans[round(seq(1, length(scans), length.out = min(10L, length(scans))))]
      p <- plotly::layout(p, showlegend = FALSE, hovermode = "closest",
        xaxis = list(title = "Scan", tickmode = "array", tickvals = labels),
        yaxis = list(title = "Signed contrast", zerolinecolor = "#78939A"),
        margin = list(l = 60, r = 12, t = 14, b = 58))
      plotly::config(p, displaylogo = FALSE)
    })
    output$qc <- shiny::renderUI({
      data <- rows()
      ok <- data$included
      flat <- if (data$n_left[1] > 1) {
        sprintf("%d included readings have identical values across the left window.",
                sum(data$left_at_min[ok] == data$n_left[ok]))
      } else "A single left channel cannot reveal a flat window."
      .ls_app_status(paste("Left background check.", flat,
        sprintf("%d of %d included left-window values are negative.",
                sum(data$left_negative[ok]), sum(data$n_left[ok])),
        "Inspect the raw traces before changing exclusions."))
    })
    output$summary <- DT::renderDT({
      data <- by_scan()[c("scan", "n", "excluded", "mean", "sd", "median", "iqr")]
      for (key in c("mean", "sd", "median", "iqr")) data[[key]] <- signif(data[[key]], 5)
      if (demo()) {
        info <- current()$sample_info
        info <- info[as.character(info$series) == input$series, ]
        key <- match(data$scan, info$scan)
        data <- data.frame(scan = data$scan, level = info$level[key], pass = info$pass[key], data[-1])
      }
      DT::datatable(data, rownames = FALSE, options = list(pageLength = 10, dom = "tip", scrollX = TRUE))
    })
    output$csv <- shiny::downloadHandler(
      filename = function() "libscanR_scan_contrasts.csv",
      content = function(file) {
        data <- rows()
        data$processing <- if (is.null(rv$processed_data)) "raw" else "processed"
        utils::write.csv(data, file, row.names = FALSE)
      }
    )
  })
}
