#' Align heatmap panels to one full-spectrum partition
#'
#' Prepare unscaled matrices and a common column order. The order follows
#' the original average-linkage tree or the first appearance of each unit
#' in the input. No annotation or candidate line enters the fit.
#'
#' @param discovery A result of [ls_discover()].
#' @param probe Optional result of [ls_probe_elements()] for the same fit.
#' @param annotations Optional data frame keyed by acquisition `sample_id`.
#'   Include one to four additional columns. IDs must be unique and cover
#'   all included acquisitions. Values must be constant within each scan
#'   when the fit uses scan means. Extra rows are ignored. Use numeric
#'   vectors for continuous data and factors for categories.
#' @param order Use the fitted `"cluster"` order or `"acquisition"` order.
#' @param n_regions Maximum number of previously ranked maxima to show.
#' @param n_bins Target number of contiguous channel bins for the overview.
#'   Bins split at detector gaps even if this increases their count.
#' @return A list with ordered `metadata`, unscaled `regions` (ranked
#'   channels), `overview` (within-bin means), `elements` (signed contrasts
#'   or `NULL`), and the original `distance` matrix in the same order.
#'   The first two panels use the representation chosen in discovery.
#'   Each column is a unit. Line contrasts use input intensities and are
#'   averaged over included acquisitions per unit. `bins` records inclusive
#'   one-based channel ranges, `ranking` the displayed regions and `lines`
#'   all targets including unsupported lines. Use [ls_plot_heatmap()] to draw.
#' @examples
#' x <- ls_simulate_scans()
#' d <- ls_discover(x, unit = "scan")
#' h <- ls_heatmap_data(d, annotations = x$sample_info[c("sample_id", "series")])
#' head(h$metadata)
#' dim(h$regions)
#' @export
ls_heatmap_data <- function(discovery, probe = NULL, annotations = NULL,
                            order = c("cluster", "acquisition"),
                            n_regions = 12L, n_bins = 160L) {
  order <- match.arg(order)
  .check_number(n_regions, "n_regions", min = 1, integer = TRUE)
  .check_number(n_bins, "n_bins", min = 1, integer = TRUE)
  d <- discovery
  if (!is.list(d) || !inherits(d$tree, "hclust") || !inherits(d$distances, "dist") ||
      !identical(d$tree$labels, d$scores$sample_id) ||
      !identical(attr(d$distances, "Labels"), d$scores$sample_id) ||
      !identical(d$input$assignments, d$assignments) ||
      !identical(d$input$regions, d$regions) ||
      !identical(d$scores$cluster[d$assignments$unit_id], d$assignments$cluster) ||
      !identical(d$unit, d$input$unit) || !isTRUE(d$mode %in% c("shape", "raw")) ||
      !identical(d$channels$wavelength_nm, d$input$contract$wavelength)) {
    cli::cli_abort("Supply an unchanged result from the current {.fn ls_discover}.")
  }
  .check_discovery_state(d)
  meta <- d$scores[c("sample_id", "unit_id", "n", "cluster", "silhouette")]
  ix <- if (order == "cluster") d$tree$order else seq_len(nrow(meta))
  extra <- .heatmap_annotations(annotations, d$assignments, names(meta))
  for (name in names(extra)) meta[[name]] <- extra[[name]]
  wl <- d$channels$wavelength_nm
  z <- .discovery_matrix(d$input, d$mode)
  rownames(z) <- meta$sample_id
  ranking <- utils::head(d$regions, n_regions)
  j <- match(ranking$wavelength_nm, wl)
  regions <- t(z[ix, j, drop = FALSE])
  rownames(regions) <- as.character(ranking$wavelength_nm)
  segment <- .axis_segment(wl)
  target <- floor((seq_along(wl) - 1) * min(n_bins, length(wl)) / length(wl))
  first <- c(1L, which(diff(target) != 0 | diff(segment) != 0) + 1L)
  last <- c(first[-1L] - 1L, length(wl))
  bins <- data.frame(first = first, last = last, lower_nm = wl[first],
                     upper_nm = wl[last], segment = segment[first])
  bin <- rep(seq_along(first), last - first + 1L)
  overview <- rowsum(t(z), bin, reorder = FALSE) / tabulate(bin)
  elements <- if (!is.null(probe)) .heatmap_contrasts(d, probe, ix)
  list(metadata = meta[ix, ], regions = regions, ranking = ranking,
       overview = overview[, ix, drop = FALSE], bins = bins,
       elements = elements, lines = probe$lines, distance = as.matrix(d$distances)[ix, ix],
       tree = d$tree, order = order, mode = d$mode, unit = d$unit,
       annotations = names(extra), baseline = d$baseline)
}

.heatmap_key <- function(d) {
  d$state_key
}

.heatmap_annotations <- function(a, map, reserved) {
  if (is.null(a)) return(list())
  if (!is.data.frame(a) || !("sample_id" %in% names(a)) ||
      ncol(a) < 2L || ncol(a) > 5L || anyDuplicated(names(a)) ||
      anyNA(names(a)) || any(!nzchar(names(a))) ||
      any(names(a) %in% c(setdiff(reserved, "sample_id"), "Group", "Silhouette")) ||
      anyNA(a$sample_id) || anyDuplicated(a$sample_id)) {
    cli::cli_abort("Use unique sample_id keys and one to four additional annotation columns with distinct names.")
  }
  pos <- match(map$sample_id, a$sample_id)
  if (anyNA(pos)) cli::cli_abort("Missing annotation keys for included acquisitions.")
  first <- !duplicated(map$unit_id)
  lapply(a[setdiff(names(a), "sample_id")], function(v) {
    if (!is.null(dim(v)) || !(is.character(v) || is.factor(v) || is.logical(v) ||
        (is.numeric(v) && !is.complex(v)))) {
      cli::cli_abort("Use simple numeric, logical, character or factor annotations.")
    }
    u <- v[pos]
    if (is.numeric(u) && any(is.infinite(u))) cli::cli_abort("Infinite annotation values.")
    if (!identical(unname(u), unname(u[first][map$unit_id]))) {
      cli::cli_abort("Annotation values must be constant within each unit.")
    }
    u[first]
  })
}

.heatmap_contrasts <- function(d, probe, ix) {
  if (!is.list(probe) || !identical(probe$discovery_key, .heatmap_key(d)) ||
      !is.data.frame(probe$values) || !is.data.frame(probe$lines)) {
    cli::cli_abort("Use a probe from the same discovery fit.")
  }
  info <- probe$lines[probe$lines$status == "ok", ]
  a <- d$assignments
  v <- probe$values
  row <- match(v$sample_id, a$sample_id)
  col <- match(v$line_id, info$line_id)
  k <- row + (col - 1) * nrow(a)
  if (nrow(v) != nrow(a) * nrow(info) || anyNA(k) || anyDuplicated(k) ||
      anyDuplicated(info$line_id) || any(!is.finite(v$contrast)) ||
      !identical(v$cluster, a$cluster[row])) {
    cli::cli_abort("Require one aligned, finite contrast per included acquisition and supported line.")
  }
  .check_probe_key(probe)
  if (!nrow(info)) return(NULL)
  mat <- matrix(v$contrast[order(k)], nrow(a), nrow(info))
  out <- rowsum(mat, a$unit_id, reorder = FALSE) / tabulate(a$unit_id)
  dimnames(out) <- list(d$scores$sample_id, as.character(info$line_id))
  t(out[ix, , drop = FALSE])
}
