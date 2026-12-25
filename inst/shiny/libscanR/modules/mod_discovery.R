# Stage one only sees the spectra and acquisition structure. Reference
# selection is evaluated exclusively on an explicit second-stage request.
.ls_probe_input <- function(x, source, csv, symbols, medium, demo) {
  if (identical(source, "demo")) {
    if (!demo) cli::cli_abort("Fictional lines require the repeated scan simulation.")
    return(list(lines = data.frame(element = c("Fictional A", "Fictional B"),
                                    wavelength_nm = c(412, 414))))
  }
  if (identical(source, "db")) {
    targets <- unique(strsplit(trimws(symbols %||% ""), "[,[:space:]]+")[[1]])
    if (!length(targets)) cli::cli_abort("Enter element symbols for the configured reference.")
    # Keep neighbouring lines during ambiguity checks, even for elements
    # outside the requested set. Only report the requested elements.
    lines <- libscanR::ls_element_db(range_nm = x$range_nm, ionization = NULL)
    if (nzchar(medium %||% "")) lines <- lines[lines$wavelength_medium == medium, ]
    missing <- setdiff(targets, lines$element)
    if (length(missing)) cli::cli_abort("No matching reference lines in range for {.val {missing}}.")
    if (length(unique(lines$wavelength_medium)) > 1L) {
      cli::cli_abort("This reference mixes air and vacuum wavelengths. Choose one medium.")
    }
    return(list(lines = lines, targets = targets))
  }
  if (!identical(source, "manual") || !nzchar(trimws(csv %||% ""))) {
    cli::cli_abort("Paste a CSV table with element and wavelength_nm columns.")
  }
  lines <- utils::read.csv(text = csv, check.names = FALSE, row.names = NULL,
                           stringsAsFactors = FALSE, fill = FALSE)
  if (anyDuplicated(names(lines)) || !all(c("element", "wavelength_nm") %in% names(lines)) ||
      !nrow(lines) || "row.names" %in% names(lines)) {
    cli::cli_abort("Supply a CSV header with element and wavelength_nm, then one row per line.")
  }
  list(lines = lines)
}

# Checking the search path keeps optional mapping engines unloaded until use.
.ls_map_methods <- function(available = function(pkg) length(find.package(pkg, quiet = TRUE)) > 0L) {
  engines <- c("t-SNE" = "Rtsne", "UMAP" = "uwot", "SONG" = "songR", "SOREN" = "sorenR")
  found <- vapply(engines, available, logical(1))
  methods <- c("t-SNE" = "tsne", "UMAP" = "umap", "SONG" = "song", "SOREN" = "soren")
  list(choices = c("PCA" = "pca", methods[found]), missing = engines[!found])
}

# Join labels by acquisition ID, then require a single value per discovery unit.
# Checking before filtering keeps a source choice from cutting through a scan.
.ls_unit_metadata <- function(x, d, fields) {
  m <- x$sample_info
  if (!all(fields %in% names(m))) cli::cli_abort("Select available metadata fields.")
  rows <- match(d$assignments$sample_id, m$sample_id)
  if (anyNA(rows)) cli::cli_abort("Acquisitions have changed. Repeat discovery.")
  info <- m[rows, fields, drop = FALSE]
  units <- d$assignments$unit_id
  first <- match(d$scores$unit_id, units)
  for (field in fields) {
    value <- info[[field]]
    if (!is.atomic(value) || !is.null(dim(value)) || anyNA(value) ||
        (is.numeric(value) && any(!is.finite(value))) ||
        any(!nzchar(trimws(as.character(value)))) ||
        any(value != value[first][units])) {
      cli::cli_abort("Field {.val {field}} must be complete and constant within each included scan.")
    }
  }
  info[first, , drop = FALSE]
}

.ls_effect_fields <- function(info) {
  fields <- names(info)[vapply(info, function(x) is.atomic(x) && is.null(dim(x)), logical(1))]
  setdiff(fields, c("sample_id", "scan", "position", "included"))
}

.ls_effect_fit <- function(x, d, source, pass, by_series, levels) {
  if (!identical(d$unit, "scan")) cli::cli_abort("Choose Scan mean before computing scan effects.")
  fields <- .ls_effect_fields(x$sample_info)
  if (!isTRUE(source %in% fields) || !isTRUE(pass %in% fields) || identical(source, pass)) {
    cli::cli_abort("Select two different metadata fields for source and pass.")
  }
  info <- .ls_unit_metadata(x, d, unique(c(source, pass, if (by_series) "series")))
  src <- info[[source]]
  visit <- info[[pass]]
  keep <- rep(TRUE, nrow(info))
  if (length(levels)) {
    if (!all(levels %in% as.character(src))) cli::cli_abort("Select source values present in these scans.")
    keep <- as.character(src) %in% levels
  }
  if (by_series) {
    # Use integer keys so literal separators in source names cannot merge levels.
    id <- interaction(match(info$series, unique(info$series)), match(src, unique(src)), drop = TRUE)
    labels <- paste(as.character(info$series), as.character(src), sep = " / ")
    key <- match(id, unique(id))
    src <- make.unique(labels[!duplicated(key)])[key]
  }
  if (!all(keep)) {
    if (sum(keep) < 4L) cli::cli_abort("Select at least four scans spanning two sources and two passes.")
    ids <- d$assignments$sample_id[keep[d$assignments$unit_id]]
    sub <- x[match(ids, x$sample_info$sample_id)]
    # Only the effect analysis is refitted. Maps and probes keep their original units.
    d <- libscanR::ls_discover(sub, unit = "scan", mode = d$mode, baseline = d$baseline)
    if (!identical(ids, d$assignments$sample_id)) cli::cli_abort("The scan order changed during subsetting.")
  }
  libscanR::ls_scan_effects(d, as.character(src[keep]), as.character(visit[keep]))
}

.ls_pair_choices <- function(fit) {
  labels <- fit$scores$sample_id
  if (fit$unit == "scan") {
    a <- fit$assignments
    first <- match(fit$scores$unit_id, a$unit_id)
    labels <- paste0(a$series[first], " / ", a$scan[first])
  }
  stats::setNames(as.character(fit$scores$unit_id), paste(fit$scores$unit_id, labels, sep = " - "))
}

.ls_line_choices <- function(probe) {
  choices <- c("Full spectrum" = "full")
  if (is.null(probe)) return(choices)
  ok <- probe$lines[probe$lines$status == "ok", ]
  if (!nrow(ok)) return(choices)
  labels <- paste(ok$element, format(ok$channel_nm, digits = 8, trim = TRUE), "nm")
  if (anyDuplicated(labels)) labels <- paste0(labels, " [", ok$line_id, "]")
  labels[ok$ambiguous] <- paste(labels[ok$ambiguous], "*")
  c(choices, stats::setNames(as.character(ok$line_id), labels))
}

.ls_pair_ui <- function(ns) {
  bslib::navset_tab(id = ns("inspect"),
    bslib::nav_panel("Compare observations", value = "pair",
      bslib::card(fill = FALSE,
        shiny::div(class = "ls-heat-controls",
          shiny::selectInput(ns("pair_a"), "Observation A", choices = character(), selectize = FALSE),
          shiny::selectInput(ns("pair_b"), "Observation B", choices = character(), selectize = FALSE),
          shiny::selectInput(ns("pair_line"), "Wavelength range", choices = .ls_line_choices(NULL), selectize = FALSE)
        ),
        shiny::p(class = "ls-note", "Compare input intensities before discovery baseline correction and scaling. Probe lines to zoom to a local window. An asterisk flags ambiguous or overlapping windows."),
        shiny::div(class = "ls-heat-scroll", tabindex = 0, role = "region",
          `aria-label` = "Input spectra, scroll horizontally for details",
          shiny::plotOutput(ns("pair"), height = "350px"))
      )
    ),
    bslib::nav_panel("ASCA", value = "effects",
      bslib::card(fill = FALSE, bslib::card_header("Source and pass effects"),
        shiny::conditionalPanel("input.unit !== 'scan'", ns = ns,
          shiny::p(class = "ls-note", "Choose Scan mean and repeat discovery to inspect effects.")),
        shiny::conditionalPanel("input.unit === 'scan'", ns = ns,
          shiny::p(class = "ls-note", "Use one scan per source and pass combination. The two metadata fields must each be constant within scans. The optional subset affects only this analysis."),
          shiny::div(class = "ls-heat-controls",
            shiny::selectInput(ns("effect_source"), "Source field", choices = character(), selectize = FALSE),
            shiny::selectInput(ns("effect_pass"), "Pass field", choices = character(), selectize = FALSE),
            shiny::checkboxInput(ns("effect_series"), "Separate sources by series", FALSE)
          ),
          shiny::div(class = "ls-heat-controls",
            shiny::selectizeInput(ns("effect_levels"), "Source values", choices = character(), multiple = TRUE,
              options = list(placeholder = "All source values")),
            shiny::actionButton(ns("effect_run"), "Estimate effects", class = "btn-outline-primary")
          ),
          shiny::uiOutput(ns("effect_state")),
          shiny::conditionalPanel("output.effect_ready === 'yes'", ns = ns,
            shiny::selectInput(ns("effect_view"), "Effect view", selectize = FALSE,
              choices = c("Variation by effect" = "shares", "Effect scores" = "scores",
                          "Spectral loadings" = "loadings", "After pass subtraction" = "adjusted")),
            shiny::div(class = "ls-heat-scroll", tabindex = 0, role = "region",
              `aria-label` = "Scan effects, scroll horizontally for details",
              shiny::plotOutput(ns("effects"), height = "455px")),
            shiny::p(class = "ls-note", "Interaction and measurement error share the residual. Pass subtraction removes the mean pass pattern by construction. The remaining variation can still reflect acquisition order.")
          )
        )
      )
    )
  )
}


.ls_heat_views <- function(probe = NULL) {
  views <- c("Ranked regions" = "regions", "Spectral overview" = "overview",
             "Pairwise distances" = "distance")
  if (!is.null(probe) && any(probe$lines$status == "ok")) {
    views <- c(views, "Regions and lines" = "combined", "Line contrasts" = "elements")
  }
  views
}

.ls_heat_annotations <- function(data, fit) {
  info <- data$sample_info
  fields <- intersect(c("series", "pass", "material", "level"), names(info))
  if (!length(fields)) cli::cli_abort("No series, pass, material or level annotations are available.")
  rows <- match(fit$assignments$sample_id, info$sample_id)
  info <- info[rows, c("sample_id", fields), drop = FALSE]
  # The shared heatmap preparation checks agreement within each unit.
  for (field in fields) {
    info[[field]] <- factor(info[[field]])
    if (nlevels(info[[field]]) > 20L) {
      cli::cli_abort("Annotation {.val {field}} has over 20 categories. Clear Add sample annotations.")
    }
  }
  info
}

.ls_heat_card <- function(ns) {
  bslib::card(fill = FALSE, bslib::card_header("Heatmaps"),
    shiny::div(class = "ls-heat-controls",
      shiny::selectInput(ns("heat_view"), "View", choices = .ls_heat_views(), selectize = FALSE),
      shiny::selectInput(ns("heat_order"), "Column order", selectize = FALSE,
        choices = c("Full-spectrum tree" = "cluster", "Acquisition order" = "acquisition")),
      shiny::checkboxInput(ns("heat_annotations"), "Add sample annotations", FALSE),
      shiny::actionButton(ns("heat_run"), "Draw heatmap", class = "btn-outline-primary")
    ),
    shiny::p(class = "ls-note", "After probing supported lines, choose Regions and lines or Line contrasts. Optional annotations use available series, pass, material and level labels only for display."),
    shiny::uiOutput(ns("heat_state")),
    shiny::conditionalPanel("output.heat_ready === 'yes'", ns = ns,
      shiny::div(class = "ls-heat-scroll", tabindex = 0, role = "region",
        `aria-label` = "Heatmap, scroll horizontally for details",
        shiny::plotOutput(ns("heatmap"), height = "auto")
      ),
      shiny::downloadButton(ns("heat_pdf"), "Download heatmap PDF")
    )
  )
}

mod_discovery_ui <- function(id) {
  ns <- shiny::NS(id)
  maps <- .ls_map_methods()
  maps$choices <- append(maps$choices, c("Metric MDS" = "mds"), after = 1L)
  chart <- function(title, output, height = "345px") {
    bslib::card(fill = FALSE, bslib::card_header(title),
                shiny::plotOutput(ns(output), height = height))
  }
  table <- function(title, output) {
    bslib::card(fill = FALSE, bslib::card_header(title), DT::DTOutput(ns(output)))
  }
  bslib::layout_sidebar(
    fillable = FALSE,
    sidebar = bslib::sidebar(
      title = "Discovery", width = 300,
      shiny::div(class = "ls-stage",
        shiny::div(class = "ls-eyebrow", "01 / Discover patterns"),
        shiny::selectInput(ns("mode"), "Spectral distance",
          choices = c("Shape / angular" = "shape", "Intensity / Euclidean" = "raw")),
        shiny::selectInput(ns("baseline"), "Baseline after aggregation",
          choices = c("No correction" = "none", "Running median" = "median",
                      "Asymmetric least squares" = "asls")),
        shiny::selectInput(ns("unit"), "One observation per",
          choices = c("Spectrum" = "spectrum", "Scan mean" = "scan")),
        shiny::textInput(ns("k"), "Cluster counts to compare", value = "2 3 4 5"),
        shiny::numericInput(ns("n_regions"), "Ranked regions", value = 12, min = 1, step = 1),
        shiny::actionButton(ns("run"), "Discover clusters", class = "btn-primary w-100")
      ),
      shiny::conditionalPanel("output.ready === 'yes'", ns = ns,
        shiny::div(class = "ls-stage",
          shiny::div(class = "ls-eyebrow", "Compare projections"),
          shiny::checkboxGroupInput(ns("methods"), "Optional views", choices = maps$choices,
                                    selected = unname(maps$choices), inline = TRUE),
          if (length(maps$missing)) shiny::helpText(paste("For more views, install",
            paste(maps$missing, collapse = ", "), "and restart the app.")),
          shiny::numericInput(ns("seed"), "Random seed", value = 42, min = 0, step = 1),
          shiny::actionButton(ns("embed"), "Compare projections", class = "btn-outline-primary w-100"),
          shiny::div(class = "ls-eyebrow", "02 / Probe elements"),
          shiny::selectInput(ns("source"), "Line source", choices = character()),
          shiny::conditionalPanel("input.source === 'manual'", ns = ns,
            shiny::textAreaInput(ns("csv"), "Line table (CSV)", rows = 4,
              placeholder = "element,wavelength_nm"),
            shiny::helpText("Include column names. Optional observed_nm sets an adjusted line centre.")
          ),
          shiny::conditionalPanel("input.source === 'db'", ns = ns,
            shiny::textInput(ns("symbols"), "Element symbols", placeholder = "Space separated"),
            shiny::selectInput(ns("medium"), "Reference medium",
              choices = c("Use single medium in file" = "", "Air" = "air", "Vacuum" = "vacuum")),
            shiny::helpText("Reads the configured local reference. Match the instrument wavelength medium.")
          ),
          shiny::numericInput(ns("width"), "Half-width (channels)", value = 1, min = 0, step = 1),
          shiny::numericInput(ns("tolerance"), "Channel / region tolerance (nm)", value = 0.15, min = 0, step = 0.01),
          shiny::actionButton(ns("probe"), "Probe selected lines", class = "btn-primary w-100")
        )
      )
    ),
    shiny::uiOutput(ns("state")),
    shiny::conditionalPanel("output.ready !== 'yes'", ns = ns,
      shiny::div(class = "ls-welcome",
        shiny::div(class = "ls-eyebrow", "Unsupervised analysis"),
        shiny::h2("Discover first, then probe"),
        shiny::p("Use the full recorded spectrum of each included observation. Discovery uses no class labels or element list."),
        shiny::tags$ol(
          shiny::tags$li(shiny::strong("Choose the unit"), "Use scan means for repeated positions with explicit series and scan labels."),
          shiny::tags$li(shiny::strong("Compare projections"), "View the same clusters in PCA, metric MDS and other available maps. Shape reduces offset and scale effects."),
          shiny::tags$li(shiny::strong("Check candidate lines"), "Only after discovery, supply wavelengths and check how their contrasts vary across clusters.")
        ),
        shiny::p("Inspect acquisition effects and background variation before interpreting clusters. Reusing the same spectra for probing is exploratory.")
      )
    ),
    shiny::conditionalPanel("output.ready === 'yes'", ns = ns,
      shiny::uiOutput(ns("embed_state")),
      shiny::conditionalPanel("output.mapped === 'yes'", ns = ns,
        bslib::card(fill = FALSE, bslib::card_header("Projections of the same observations"),
          shiny::plotOutput(ns("embedding"), height = "auto", click = ns("map_click")),
          shiny::p(class = "ls-note", "Click a point to select A (square). Click a shared point again to cycle through observations. B (diamond) can be changed below."),
          shiny::p(class = "ls-note", "Colours show the original full-spectrum groups. Labels give distinct positions / observations. Rings mark shared positions, for example when several observations map to one SONG prototype. Separation alone does not validate groups.")
        ),
        bslib::card(fill = FALSE, bslib::card_header("Projection diagnostics"),
          DT::DTOutput(ns("embed_diagnostics")),
          shiny::p(class = "ls-note", "Neighbour recall measures how many original nearest neighbours remain close on the map. Rank correlation compares pairwise distances across the two spaces. Trustworthiness penalises unexpected neighbours. Continuity penalises missing neighbours."),
          shiny::checkboxInput(ns("shepard_on"), "Compare distances in Shepard diagrams", FALSE),
          shiny::conditionalPanel("input.shepard_on", ns = ns,
            shiny::plotOutput(ns("shepard"), height = "auto"),
            shiny::p(class = "ls-note", "Dashed lines indicate proportional distances. The display uses up to 20,000 pairs per method. Diagnostics use all pairs.")
          )
        )
      ),
      .ls_pair_ui(ns),
      .ls_heat_card(ns),
      shiny::uiOutput(ns("line_state")),
      shiny::conditionalPanel("output.probed === 'yes'", ns = ns,
        shiny::conditionalPanel("output.plottable === 'yes'", ns = ns,
          bslib::card(fill = FALSE, bslib::card_header("Line contrasts by cluster"),
            shiny::plotOutput(ns("elements"), height = "400px"),
            shiny::p(class = "ls-note", "Points show medians and bars show interquartile ranges across included acquisitions. Asterisks mark ambiguous matches or overlapping windows.")
          )
        ),
        table("Candidate lines and ambiguity checks", "lines"),
        table("Cluster summaries by line", "summary")
      ),
      shiny::div(class = "ls-charts",
        chart("Spectral scores", "scores"),
        chart("Regions separating clusters", "regions")
      ),
      chart("Cluster spectra", "spectra"),
      shiny::div(class = "ls-charts",
        chart("Mean silhouette by cluster count", "silhouette", "270px"),
        table("Cluster count comparison", "diagnostics")
      ),
      table("Acquisition assignments", "assignments")
    )
  )
}

mod_discovery_server <- function(id, rv) {
  shiny::moduleServer(id, function(input, output, session) {
    current <- shiny::reactive(rv$processed_data %||% rv$raw_data)
    start <- "Choose settings and run discovery. No element list is used."
    next_step <- "Clusters are fixed. Choose a line source and probe selected lines."
    status <- shiny::reactiveVal(start)
    line_status <- shiny::reactiveVal(next_step)
    embedding <- shiny::reactiveVal(NULL)
    embed_status <- shiny::reactiveVal(NULL)
    heat_result <- shiny::reactiveVal(NULL)
    heat_status <- shiny::reactiveVal(NULL)
    reset_heat <- function() {
      heat_result(NULL)
      heat_status(NULL)
    }
    reset_embedding <- function() {
      embedding(NULL)
      embed_status(NULL)
    }
    reset_probe <- function() {
      rv$probe <- NULL
      line_status(next_step)
      reset_heat()
    }
    reset <- function() {
      rv$discovery <- NULL
      status(start)
      reset_embedding()
      reset_probe()
    }

    shiny::observeEvent(rv$raw_data, {
      choices <- c("Paste line table" = "manual", "Configured reference" = "db")
      if (.ls_is_scan_demo(rv$raw_data)) {
        choices <- c("Fictional scan lines" = "demo", choices)
      }
      shiny::updateSelectInput(session, "source", choices = choices, selected = unname(choices[1]))
    }, ignoreNULL = FALSE)
    shiny::observeEvent(list(rv$raw_data, rv$processed_data, input$mode, input$unit, input$baseline, input$k, input$n_regions),
      reset(), priority = 30)
    # Identical data can be admitted again, clearing discovery without a data change.
    shiny::observeEvent(rv$discovery, {
      if (is.null(rv$discovery)) {
        reset_embedding()
        reset_heat()
      }
    }, priority = 15, ignoreNULL = FALSE)
    shiny::observeEvent(list(input$methods, input$seed), reset_embedding(), priority = 20)
    shiny::observeEvent(list(input$heat_view, input$heat_order, input$heat_annotations),
      reset_heat(), priority = 20)
    shiny::observeEvent(rv$probe, {
      shiny::updateSelectInput(session, "pair_line", choices = .ls_line_choices(rv$probe), selected = "full")
      views <- .ls_heat_views(rv$probe)
      selected <- input$heat_view %||% "regions"
      if (!selected %in% views) selected <- "regions"
      shiny::updateSelectInput(session, "heat_view", choices = views, selected = selected)
      reset_heat()
    }, ignoreNULL = FALSE)
    shiny::observeEvent(list(input$source, input$csv, input$symbols, input$medium,
                             input$width, input$tolerance), reset_probe(), priority = 20)

    effects <- shiny::reactiveVal(NULL)
    effect_status <- shiny::reactiveVal(NULL)
    reset_effects <- function() {
      effects(NULL)
      effect_status(NULL)
    }
    shiny::observeEvent(list(input$effect_source, input$effect_pass, input$effect_series,
                             input$effect_levels), reset_effects(), priority = 20)
    shiny::observeEvent(rv$discovery, {
      reset_effects()
      fit <- rv$discovery
      if (is.null(fit)) return()
      choices <- .ls_pair_choices(fit)
      shiny::updateSelectInput(session, "pair_a", choices = choices, selected = "1")
      shiny::updateSelectInput(session, "pair_b", choices = choices, selected = "2")
      if (fit$unit == "scan") {
        fields <- .ls_effect_fields(current()$sample_info)
        source <- intersect(c("source", "level", "nominal", "material", fields), fields)
        pass <- intersect(c("pass", "visit", "repeat", setdiff(fields, source[1])), fields)
        shiny::updateSelectInput(session, "effect_source", choices = fields,
                                selected = utils::head(source, 1))
        shiny::updateSelectInput(session, "effect_pass", choices = fields,
                                selected = utils::head(pass, 1))
        shiny::updateCheckboxInput(session, "effect_series", value = .ls_is_scan_demo(current()))
      }
    }, ignoreNULL = FALSE, priority = 15)
    shiny::observeEvent(list(rv$discovery, input$effect_source), {
      fit <- rv$discovery
      field <- input$effect_source
      if (!identical(fit$unit, "scan") || !isTRUE(field %in% .ls_effect_fields(current()$sample_info))) return()
      info <- current()$sample_info
      rows <- match(fit$assignments$sample_id, info$sample_id)
      values <- unique(as.character(info[[field]][rows]))
      shiny::updateSelectizeInput(session, "effect_levels",
        choices = values[!is.na(values) & nzchar(values)], selected = character())
    })
    shiny::observeEvent(input$effect_run, {
      reset_effects()
      result <- .ls_app_attempt({
        .ls_effect_fit(current(), rv$discovery, input$effect_source, input$effect_pass,
          isTRUE(input$effect_series), input$effect_levels)
      }, effect_status)
      if (result$ok) {
        effects(result$value)
        effect_status(sprintf("Complete. %d scan means. Original groups and probes are unchanged.",
                              nrow(result$value$design)))
      }
    })
    output$effect_state <- shiny::renderUI({
      if (!is.null(effect_status())) .ls_app_status(effect_status())
    })
    output$effect_ready <- shiny::renderText(if (is.null(effects())) "no" else "yes")
    output$effects <- shiny::renderPlot({
      libscanR::ls_plot_effects(shiny::req(effects()), view = input$effect_view %||% "shares")
    }, res = 96, alt = "Source, pass and unresolved variation in a balanced scan design.")
    output$pair <- shiny::renderPlot({
      fit <- shiny::req(rv$discovery)
      a <- match(shiny::req(input$pair_a), as.character(fit$scores$unit_id))
      b <- match(shiny::req(input$pair_b), as.character(fit$scores$unit_id))
      shiny::req(!is.na(a), !is.na(b))
      shiny::validate(shiny::need(a != b, "Choose two different observations."))
      line <- input$pair_line %||% "full"
      if (identical(line, "full")) {
        libscanR::ls_plot_scan_pair(fit, a, b)
      } else {
        probe <- shiny::req(rv$probe)
        j <- match(line, as.character(probe$lines$line_id))
        shiny::req(!is.na(j), probe$lines$status[j] == "ok")
        libscanR::ls_plot_scan_pair(fit, a, b, center_nm = probe$lines$observed_nm[j],
          half_width = probe$settings$half_width, max_gap_nm = probe$settings$max_gap_nm)
      }
    }, res = 96, alt = "Input spectra of the two selected units over the chosen wavelength range.")


    output$state <- shiny::renderUI({
      x <- current()
      if (!inherits(x, "libs_dataset")) {
        return(.ls_app_status("Load multiple spectra in Import. The repeated scan simulation includes fictional candidate lines for stage two."))
      }
      source <- if (is.null(rv$processed_data)) "Raw data" else "Applied preprocessing"
      provenance <- if (!is.null(.ls_app_teaching_origin(x))) "Includes fictional data."
      state <- if (is.null(rv$discovery) && startsWith(status(), "Complete.")) start else status()
      .ls_app_status(paste(c(sprintf("%s / %d spectra / %d channels.", source, x$n_spectra,
                                      x$n_channels), provenance, state), collapse = " "))
    })
    output$embed_state <- shiny::renderUI({
      if (!is.null(embed_status())) .ls_app_status(embed_status())
    })
    output$mapped <- shiny::renderText(if (is.null(embedding())) "no" else "yes")
    output$heat_state <- shiny::renderUI({
      if (!is.null(heat_status())) .ls_app_status(heat_status())
    })
    output$heat_ready <- shiny::renderText(if (is.null(heat_result())) "no" else "yes")
    output$line_state <- shiny::renderUI({
      shiny::req(rv$discovery)
      .ls_app_result_status(line_status(), rv$probe, next_step)
    })
    output$ready <- shiny::renderText(if (is.null(rv$discovery)) "no" else "yes")
    output$probed <- shiny::renderText(if (is.null(rv$probe)) "no" else "yes")
    output$plottable <- shiny::renderText({
      if (!is.null(rv$probe) && any(rv$probe$lines$status == "ok")) "yes" else "no"
    })
    for (name in c("ready", "mapped", "probed", "plottable", "heat_ready", "effect_ready")) {
      shiny::outputOptions(output, name, suspendWhenHidden = FALSE)
    }

    shiny::observeEvent(input$run, {
      reset()
      reset_effects()
      result <- .ls_app_attempt({
        x <- current()
        if (!inherits(x, "libs_dataset")) cli::cli_abort("Import a dataset before discovery.")
        k <- suppressWarnings(as.numeric(strsplit(trimws(input$k %||% ""), "[,[:space:]]+")[[1]]))
        if (!length(k) || any(!is.finite(k)) || any(k != trunc(k)) || any(k < 2)) {
          cli::cli_abort("Enter integer cluster counts of at least two, separated by spaces.")
        }
        libscanR::ls_discover(x, k = k, mode = input$mode, unit = input$unit,
                              n_regions = input$n_regions %||% 12L,
                              baseline = input$baseline %||% "none")
      }, status)
      if (result$ok) {
        fit <- result$value
        rv$discovery <- fit
        status(sprintf(paste("Complete. %d clusters from %d observations covering %d included spectra.",
                             "Baseline: %s. Cluster separation can reflect acquisition effects."),
                       fit$k, nrow(fit$scores), nrow(fit$assignments), fit$baseline))
      }
    })

    shiny::observeEvent(input$embed, {
      reset_embedding()
      result <- .ls_app_attempt({
        if (is.null(rv$discovery)) cli::cli_abort("Discover clusters before comparing projections.")
        if (!length(input$methods)) cli::cli_abort("Select at least one projection.")
        if (length(input$seed) != 1L || !is.numeric(input$seed) || !is.finite(input$seed) ||
            input$seed < 0 || input$seed > .Machine$integer.max || input$seed != trunc(input$seed)) {
          cli::cli_abort("Enter a nonnegative integer seed.")
        }
        shiny::withProgress(message = "Computing spectral projections", value = 0, {
          libscanR::ls_embed(rv$discovery, methods = input$methods, seed = input$seed)
        })
      }, embed_status)
      if (result$ok) {
        embedding(result$value)
        count <- nrow(result$value$diagnostics)
        embed_status(sprintf("Complete. %d %s of %d observations with seed %d.",
                             count, if (count == 1) "projection" else "projections",
                             nrow(rv$discovery$scores), input$seed))
      }
    })

    shiny::observeEvent(input$probe, {
      reset_probe()
      result <- .ls_app_attempt({
        if (is.null(rv$discovery)) cli::cli_abort("Run discovery before probing candidate lines.")
        x <- current()
        lines <- .ls_probe_input(x, input$source, input$csv, input$symbols, input$medium,
                                 .ls_is_scan_demo(rv$raw_data))
        libscanR::ls_probe_elements(x, rv$discovery, lines$lines, elements = lines$targets,
                                    half_width = input$width,
                                    tolerance_nm = input$tolerance)
      }, line_status)
      if (result$ok) {
        probe <- result$value
        rv$probe <- probe
        source <- switch(input$source, demo = "Fictional scan lines",
                         db = "Configured local reference", manual = "User-supplied CSV")
        count <- sum(probe$lines$status == "ok")
        detail <- if (count > 8) "The chart shows the first eight supported lines."
        line_status(paste(c(sprintf("Complete. %s. %d of %d lines have usable windows.",
                                    source, count, nrow(probe$lines)), detail,
                            "Exploratory contrasts do not establish elemental identity."), collapse = " "))
      }
    })

    shiny::observeEvent(input$heat_run, {
      reset_heat()
      result <- .ls_app_attempt({
        if (is.null(rv$discovery)) cli::cli_abort("Discover clusters before drawing a heatmap.")
        if (!requireNamespace("ComplexHeatmap", quietly = TRUE) || !requireNamespace("circlize", quietly = TRUE)) {
          cli::cli_abort("Install ComplexHeatmap and circlize with BiocManager to draw heatmaps.")
        }
        view <- input$heat_view %||% "regions"
        if (!view %in% .ls_heat_views(rv$probe)) {
          cli::cli_abort("Probe supported lines before drawing a line heatmap.")
        }
        annotations <- if (isTRUE(input$heat_annotations)) .ls_heat_annotations(current(), rv$discovery)
        probe <- if (view %in% c("combined", "elements")) rv$probe
        h <- libscanR::ls_heatmap_data(rv$discovery, probe = probe,
          annotations = annotations, order = input$heat_order %||% "cluster",
          n_regions = input$n_regions %||% 12L)
        height <- switch(view, regions = 570, combined = 820, elements = 620, 730)
        rows <- switch(view, regions = nrow(h$regions), elements = nrow(h$elements),
                       combined = nrow(h$elements) + nrow(h$regions), 0)
        list(data = h, view = view, height = max(height, min(3000, 340 + 18 * rows)))
      }, heat_status)
      if (result$ok) {
        heat_result(result$value)
        guide <- if (result$value$view == "distance") {
          "Both axes use the same order. Darker cells represent larger distances."
        } else {
          "Colours compare each row with its own mean. Red can indicate an above-average value even when the contrast is negative."
        }
        heat_status(sprintf("Complete. %d observations in the %s heatmap. %s",
                            nrow(result$value$data$metadata), result$value$view, guide))
      }
    })

    draw_heat <- function(x) {
      chart <- libscanR::ls_plot_heatmap(x$data, view = x$view)
      ComplexHeatmap::draw(chart)
      invisible(NULL)
    }
    output$heatmap <- shiny::renderPlot({
      draw_heat(shiny::req(heat_result()))
    }, height = function() shiny::req(heat_result())$height, res = 96,
    alt = "Spectral heatmap in the selected order with full-spectrum groups.")
    output$heat_pdf <- shiny::downloadHandler(
      filename = function() paste0("libscanR-", shiny::req(heat_result())$view, ".pdf"),
      contentType = "application/pdf",
      content = function(file) {
        x <- shiny::req(heat_result())
        .ls_app_download({
          grDevices::pdf(file, width = 12, height = x$height / 96, useDingbats = FALSE)
          tryCatch(draw_heat(x), finally = grDevices::dev.off())
        })
      }
    )

    chart <- function(type, alt) {
      force(type)
      shiny::renderPlot({
        fit <- shiny::req(rv$discovery)
        libscanR::ls_plot_discovery(fit, type = type) + ggplot2::labs(title = NULL, subtitle = NULL)
      }, res = 96, alt = alt)
    }
    output$scores <- chart("scores", "The first two principal components by discovered cluster.")
    output$regions <- chart("regions", "Wavelength regions ranked by spectral separation.")
    output$spectra <- chart("spectra", "Spectral profiles by discovered cluster.")
    output$silhouette <- chart("silhouette", "Mean silhouette for each candidate cluster count.")
    map_columns <- shiny::reactive({
      width <- session$clientData[[paste0("output_", session$ns("embedding"), "_width")]] %||% 720
      max_cols <- if (width < 560) 1L else if (width < 860) 2L else 3L
      min(max_cols, nrow(shiny::req(embedding())$diagnostics))
    })
    map_base <- shiny::reactive({
      libscanR::ls_plot_embedding(shiny::req(embedding()), ncol = map_columns())
    })
    shiny::observeEvent(input$map_click, {
      shiny::req(embedding(), input$map_click$panelvar1)
      near <- shiny::nearPoints(map_base()$data, input$map_click, xvar = "x", yvar = "y",
                                panelvar1 = "panel", threshold = 12)
      if (!nrow(near)) return()
      ids <- near$unit_id[near$x == near$x[1] & near$y == near$y[1]]
      index <- match(input$pair_a %||% "", as.character(ids), nomatch = 0L)
      chosen <- as.character(ids[index %% length(ids) + 1L])
      if (identical(chosen, input$pair_b)) {
        shiny::updateSelectInput(session, "pair_b", selected = input$pair_a)
      }
      shiny::updateSelectInput(session, "pair_a", selected = chosen)
      bslib::nav_select("inspect", selected = "pair", session = session)
    })
    output$embedding <- shiny::renderPlot({
      p <- map_base()
      selected <- list(input$pair_a, input$pair_b)
      for (i in seq_along(selected)) {
        rows <- as.character(p$data$unit_id) %in% selected[[i]]
        if (any(rows)) {
          p <- p + ggplot2::geom_point(data = p$data[rows, ], colour = "#102D43",
            shape = c(0, 5)[i], size = 5, stroke = 1)
        }
      }
      p + ggplot2::labs(title = NULL, subtitle = NULL, caption = NULL)
    }, height = function() {
      90 + 260 * ceiling(nrow(shiny::req(embedding())$diagnostics) / map_columns())
    }, res = 96, alt = "Selected two-dimensional maps coloured by the same full-spectrum groups.")
    output$shepard <- shiny::renderPlot({
      shiny::req(input$shepard_on)
      libscanR::ls_plot_shepard(shiny::req(rv$discovery), shiny::req(embedding()),
        ncol = map_columns(), max_pairs = 20000L) +
        ggplot2::labs(title = NULL, subtitle = NULL, caption = NULL)
    }, height = function() {
      110 + 270 * ceiling(nrow(shiny::req(embedding())$diagnostics) / map_columns())
    }, res = 96, alt = "Pairwise full-spectrum distances compared with map distances.")

    output$embed_diagnostics <- DT::renderDT({
      d <- shiny::req(embedding())$diagnostics
      labels <- c(pca = "PCA", mds = "Metric MDS", tsne = "t-SNE", umap = "UMAP", song = "SONG", soren = "SOREN")
      d$method <- unname(labels[as.character(d$method)])
      d$neighborhood_recall <- round(d$neighborhood_recall, 3)
      d$distance_rho <- round(d$distance_rho, 3)
      for (key in intersect(c("trustworthiness", "continuity", "stress"), names(d))) {
        d[[key]] <- round(d[[key]], 4)
      }
      more <- c(trustworthiness = "Trustworthiness", continuity = "Continuity", stress = "Stress",
                iterations = "Iterations", converged = "Converged")
      idx <- intersect(names(more), names(d))
      names(d)[match(idx, names(d))] <- unname(more[idx])
      names(d)[match(c("method", "neighbors", "neighborhood_recall", "distance_rho",
                       "unique_positions", "n", "engine", "version", "settings"), names(d))] <-
        c("Method", "Neighbours", "Neighbour recall", "Rank correlation",
          "Unique positions", "Units", "Engine", "Version", "Settings")
      DT::datatable(d, rownames = FALSE, options = list(dom = "t", scrollX = TRUE, ordering = FALSE))
    })
    output$elements <- shiny::renderPlot({
      probe <- shiny::req(rv$probe)
      ids <- probe$lines$line_id[probe$lines$status == "ok"]
      shiny::req(length(ids) > 0L)
      g <- libscanR::ls_plot_elements(probe)
      g$data <- g$data[g$data$line_id %in% utils::head(ids, 8), ]
      g + ggplot2::labs(caption = NULL)
    }, res = 96, alt = "Local contrasts of candidate lines by discovered cluster.")

    table <- function(df) {
      DT::datatable(df, rownames = FALSE, options = list(pageLength = 6, dom = "tip", scrollX = TRUE))
    }
    output$diagnostics <- DT::renderDT(table(shiny::req(rv$discovery)$diagnostics))
    output$assignments <- DT::renderDT(table(shiny::req(rv$discovery)$assignments))
    output$lines <- DT::renderDT({
      lines <- shiny::req(rv$probe)$lines
      first <- c("element", "wavelength_nm", "status", "ambiguous", "region_hit")
      table(lines[c(first, setdiff(names(lines), first))])
    })
    output$summary <- DT::renderDT(table(shiny::req(rv$probe)$summary))
  })
}
