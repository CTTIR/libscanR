#' Build an annotated ComplexHeatmap from spectral discovery
#'
#' @param x Data prepared by [ls_heatmap_data()].
#' @param view Choose the ranked regions with any supported element lines
#'   below them, only the ranked channels, only candidate line contrasts,
#'   pairwise full-spectrum distances, or a gap-aware overview of all bins.
#' @param show_names Show column IDs. The default displays at most 40 units.
#' @param labels Optional named character vector of display labels keyed by
#'   unit IDs from `x$metadata$sample_id`. Applied on both axes for distances.
#' @param clip Positive symmetric limit for the row z-score colour scale.
#'   This affects display only. Distances retain their original units.
#' @return An undrawn `Heatmap` or `HeatmapList`. Use `ComplexHeatmap::draw()`
#'   to display it on a graphics device. Requires ComplexHeatmap and circlize.
#' @details
#' Each spectral row is centred and divided by its sample standard deviation.
#' Constant rows have zero display values. Warm colours indicate values above
#' that row's mean. They cannot establish the sign of a local contrast.
#' Region bars show each channel's share of total spectral variation explained
#' by the partition. Brackets give the nearest matched rank from the full
#' discovery result, even if the upper panel is shortened. An asterisk
#' marks ambiguous line assignments. Line
#' numbers are recorded channel wavelengths in nm. Unsupported targets
#' remain in `x$lines` and are absent from the plot.
#'
#' The original full-spectrum tree controls column order in clustered views.
#' Acquisition order omits the tree. Distances use the same order on both
#' axes. The overview keeps detector blocks separate. Bin widths in nm may
#' differ and the plot does not interpolate over gaps.
#' @examplesIf requireNamespace("ComplexHeatmap", quietly = TRUE) && requireNamespace("circlize", quietly = TRUE)
#' x <- ls_simulate_scans()
#' d <- ls_discover(x, unit = "scan")
#' h <- ls_heatmap_data(d, annotations = x$sample_info[c("sample_id", "series")])
#' ComplexHeatmap::draw(ls_plot_heatmap(h, "regions"))
#' @export
ls_plot_heatmap <- function(x, view = c("combined", "regions", "elements", "distance", "overview"),
                            show_names = NULL, clip = 2.5, labels = NULL) {
  view <- match.arg(view)
  if (!requireNamespace("ComplexHeatmap", quietly = TRUE) ||
      !requireNamespace("circlize", quietly = TRUE)) {
    cli::cli_abort("Install ComplexHeatmap and circlize with BiocManager to draw heatmaps.")
  }
  .check_number(clip, "clip", min = .Machine$double.eps)
  if (!is.list(x) || !is.data.frame(x$metadata) || !inherits(x$tree, "hclust") ||
      !is.matrix(x$regions) || !is.matrix(x$overview) || !is.matrix(x$distance) ||
      !identical(x$metadata$sample_id, x$tree$labels[x$metadata$unit_id]) ||
      !identical(rownames(x$distance), x$metadata$sample_id)) {
    cli::cli_abort("Supply aligned data from {.fn ls_heatmap_data}.")
  }
  if (view == "elements" && is.null(x$elements)) {
    cli::cli_abort("Supply a probe with at least one supported line.")
  }
  if (view == "combined" && is.null(x$elements)) view <- "regions"
  n <- nrow(x$metadata)
  if (is.null(show_names)) show_names <- n <= 40L
  .check_flag(show_names, "show_names")
  ids <- x$metadata$sample_id
  if (is.null(labels)) {
    display <- ids
  } else {
    if (!is.character(labels) || is.null(names(labels)) || anyDuplicated(names(labels)) ||
        anyNA(labels[ids]) || any(!nzchar(labels[ids]))) {
      cli::cli_abort("Supply display labels named by each unit sample_id.")
    }
    display <- unname(labels[ids])
  }
  clustered <- x$order == "cluster"
  positions <- if (clustered) x$tree$order else seq_len(n)
  if (!identical(positions, x$metadata$unit_id)) {
    cli::cli_abort("Heatmap order changed. Repeat {.fn ls_heatmap_data}.")
  }
  # Hand original input columns back to the fitted tree exactly once.
  back <- order(positions)
  col_tree <- if (clustered) x$tree else FALSE
  top <- .heatmap_tracks(x$metadata[back, ], x$annotations)
  ramp <- circlize::colorRamp2(c(-clip, 0, clip), c("#245898", "#F8F7F1", "#B33927"))
  key <- "Row z"
  ink <- "#15394D"
  style <- grid::gpar(fontsize = 9, col = ink)
  promin <- grid::gpar(fontsize = 10, fontface = "bold", col = ink)
  spatial <- paste(if (x$mode == "shape") "Shape" else "Raw",
                   if (x$unit == "scan") "scan means" else "spectra", sep = " / ")
  if (!is.null(x$baseline) && x$baseline != "none") {
    spatial <- paste(spatial, x$baseline, sep = " / ")
  }
  heading <- paste(spatial, if (clustered) "full-spectrum tree" else "acquisition order", sep = " / ")
  if (view == "overview") heading <- paste(heading, "channel bins (nm)", sep = " / ")
  panels <- if (view == "combined") c("regions", "elements") else view
  panel <- function(type) {
    mat <- x[[type]]
    if (!is.matrix(mat) || !nrow(mat) || !identical(colnames(mat), x$metadata$sample_id)) {
      cli::cli_abort("Heatmap rows or columns are missing or out of order.")
    }
    upper <- type == panels[1L]
    ticks <- c(-clip, -clip/2, 0, clip/2, clip)
    lower <- type == panels[length(panels)]
    split <- NULL
    side <- NULL
    text <- rownames(mat)
    if (type == "distance") {
      ramp <- circlize::colorRamp2(max(mat) * c(0, .45, 1),
                                  c("#F7FAF6", "#65B6BB", "#122E55"))
      key <- if (x$mode == "shape") "Angle (rad)" else "Euclidean"
      ticks <- signif(max(mat) * (0:4) / 4, 3)
      title <- "Pairwise distances"
      text <- display
    } else {
      mat <- .heatmap_z(mat)
      if (type == "regions") {
        title <- "Ranked channels (nm)"
        text <- paste0(x$ranking$rank, "   /   ", format(x$ranking$wavelength_nm, digits = 9))
        side <- ComplexHeatmap::rowAnnotation(
          "Share (%)" = ComplexHeatmap::anno_barplot(100 * x$ranking$importance,
            which = "row", gp = grid::gpar(fill = "#087971", col = NA),
            border = FALSE, width = grid::unit(20, "mm"),
            axis_param = list(gp = grid::gpar(fontsize = 7))),
          annotation_name_gp = style, annotation_name_rot = 0)
      } else if (type == "elements") {
        info <- x$lines[x$lines$status == "ok", ]
        title <- "Line contrasts (nm)"
        stage <- ifelse(is.na(info$ionization), "", paste0(" ", as.character(utils::as.roman(info$ionization))))
        text <- paste0(info$element, stage, "   ", format(info$channel_nm, digits = 9),
                       ifelse(info$region_hit, paste0(" [", info$region_rank, "]"), ""),
                       ifelse(info$ambiguous, " *", ""))
      } else {
        title <- NULL
        text <- rep("", nrow(mat))
        at <- unique(round(seq(1, nrow(mat), length.out = min(nrow(mat), 10L))))
        text[at] <- format(round((x$bins$lower_nm[at] + x$bins$upper_nm[at]) / 2, 2))
        if (length(unique(x$bins$segment)) > 1L) {
          split <- factor(x$bins$segment, levels = unique(x$bins$segment))
          title <- NULL
        }
      }
    }
    if (nrow(mat) > 60L && type %in% c("regions", "elements")) {
      text[setdiff(seq_len(nrow(mat)), round(seq(1, nrow(mat), length.out = 30)))] <- ""
    }
    ComplexHeatmap::Heatmap(mat[, back, drop = FALSE],
      name = if (upper) key else "Line z", col = ramp,
      cluster_columns = if (upper) col_tree else FALSE, column_dend_reorder = FALSE,
      show_column_dend = upper && clustered, column_dend_height = grid::unit(15, "mm"),
      cluster_rows = FALSE, cluster_row_slices = FALSE, row_split = split,
      row_gap = grid::unit(2, "mm"), row_labels = text,
      row_names_side = "left", row_names_gp = style,
      show_row_names = type != "distance" || show_names,
      column_labels = display[back],
      column_names_gp = grid::gpar(fontsize = 8, col = ink),
      show_column_names = lower && show_names, column_names_rot = 60,
      column_title = if (upper) heading else NULL, column_title_gp = promin,
      row_title = title, row_title_gp = promin,
      top_annotation = if (upper) top else NULL, right_annotation = side,
      height = if (length(panels) == 2L) grid::unit(max(nrow(mat), 5L), "null") else NULL,
      use_raster = nrow(mat) * ncol(mat) >= 50000, raster_by_magick = FALSE,
      raster_device = "png", show_heatmap_legend = upper,
      heatmap_legend_param = list(title_gp = promin, labels_gp = style,
        at = ticks))
  }
  first <- panel(panels[1L])
  if (length(panels) == 1L) return(first)
  ComplexHeatmap::`%v%`(first, panel("elements"))
}

.heatmap_z <- function(a) {
  s <- apply(abs(a), 1, max)
  a <- a / ifelse(s == 0, 1, s)
  a <- a - rowMeans(a)
  spread <- sqrt(rowSums(a^2) / (ncol(a) - 1L))
  a / ifelse(spread == 0, 1, spread)
}

.heatmap_tracks <- function(meta, fields) {
  tracks <- data.frame(Group = as.character(meta$cluster), Silhouette = meta$silhouette)
  for (name in fields) tracks[[name]] <- meta[[name]]
  shades <- list(Silhouette = circlize::colorRamp2(c(-1, 0, 1),
                  c("#BA462E", "#F3F4EC", "#116D65")))
  for (name in c("Group", fields)) {
    v <- tracks[[name]]
    if (is.numeric(v) && length(unique(v[is.finite(v)])) > 1L) {
      shades[[name]] <- circlize::colorRamp2(range(v, na.rm = TRUE), c("#E9EDF7", "#493A80"))
    } else {
      values <- unique(as.character(v[!is.na(v)]))
      if (length(values) > 20L && name != "Group") {
        cli::cli_abort("Use at most 20 categories per annotation or supply a continuous numeric column.")
      }
      if (!length(values)) {
        values <- "Missing"
        v <- rep("Missing", length(v))
      }
      if (name == "Group") values <- levels(meta$cluster)
      domain <- if (is.factor(v) && nlevels(v) <= 20L &&
                    all(values %in% levels(v))) levels(v) else values
      values <- intersect(domain, values)
      tracks[[name]] <- factor(as.character(v), levels = values)
      palette <- if (name == "Group" && length(values) <= 8L) {
        grDevices::palette.colors(9L, "Okabe-Ito")[c(2, 3, 4, 6, 7, 8, 5, 1)][seq_along(values)]
      } else {
        grDevices::hcl.colors(length(domain), "Dark 3")[match(values, domain)]
      }
      shades[[name]] <- stats::setNames(palette, values)
    }
  }
  ComplexHeatmap::HeatmapAnnotation(df = tracks, col = shades, na_col = "#CBD3D6",
    simple_anno_size = grid::unit(3.6, "mm"), annotation_name_side = "left",
    annotation_name_gp = grid::gpar(fontsize = 9, col = "#15394D"))
}
