#' Plot comparable two-dimensional views of the same observations
#'
#' Each panel uses a single scale for both axes. Coordinates are centred
#' and scaled to the display area independently for each method. The
#' original values are available in `embedding$scores`. Labels report the
#' number of distinct positions. Rings indicate coincident observations,
#' which can include members of different groups. No jitter is applied.
#'
#' @param embedding A result from [ls_embed()].
#' @param ncol Number of panels per row.
#' @return A ggplot with group colours inherited from full-spectrum discovery.
#' @examples
#' d <- ls_discover(ls_simulate_scans(), unit = "scan")
#' e <- ls_embed(d, methods = c("pca", "mds"), seed = 42)
#' ls_plot_embedding(e, ncol = 2)
#' @export
ls_plot_embedding <- function(embedding, ncol = 2L) {
  .check_number(ncol, "ncol", min = 1, max = .Machine$integer.max, integer = TRUE)
  .check_embedding(embedding)
  d <- embedding$scores
  info <- embedding$diagnostics
  labels <- .map_labels()
  caption <- sprintf("%s    %d / %d", labels[info$method], info$unique_positions, info$n)
  d$panel <- factor(d$method, levels = info$method, labels = caption)
  d$shared <- FALSE
  for (method in info$method) {
    ix <- which(d$method == method)
    xy <- as.matrix(d[ix, c("x", "y")])
    d$shared[ix] <- duplicated(xy) | duplicated(xy, fromLast = TRUE)
    mid <- apply(xy, 2, function(x) sum(range(x) / 2))
    xy <- sweep(xy, 2, mid)
    xy <- xy / max(abs(xy), .Machine$double.xmin)
    d$x[ix] <- xy[, 1L]
    d$y[ix] <- xy[, 2L]
  }
  ggplot2::ggplot(d, ggplot2::aes(.data$x, .data$y)) +
    ggplot2::geom_point(ggplot2::aes(colour = .data$cluster),
                        size = if (max(info$n) < 100) 2.5 else 1.5, alpha = 0.8) +
    ggplot2::geom_point(data = d[d$shared, ], shape = 1, size = 3.8, colour = "#244961") +
    ggplot2::coord_fixed(xlim = c(-1.06, 1.06), ylim = c(-1.06, 1.06), expand = FALSE) +
    ggplot2::facet_wrap(ggplot2::vars(.data$panel), ncol = min(ncol, nrow(info))) +
    .libs_discrete_colour(nlevels(d$cluster), name = "Group") +
    ggplot2::labs(title = "Full-spectrum groups in two dimensions",
                  subtitle = "Distinct positions / units in each view",
                  caption = if (any(d$shared)) "Rings mark shared positions.") +
    ggplot2::theme_void(base_size = 11) +
    ggplot2::theme(legend.position = "bottom",
      plot.title = ggplot2::element_text(face = "bold", colour = "#12354B"),
      strip.text = ggplot2::element_text(face = "bold", colour = "#12354B", margin = ggplot2::margin(6, 0, 6, 0)),
      panel.background = ggplot2::element_rect(fill = "#F0F5F6", colour = NA),
      plot.margin = ggplot2::margin(8, 10, 8, 10))
}

.map_labels <- function() {
  c(pca = "PCA", mds = "Metric MDS", tsne = "t-SNE", umap = "UMAP",
    song = "SONG", soren = "SOREN")
}

#' Inspect distortions of full-spectrum distances in projection maps
#'
#' A Shepard diagram compares the distance between two units in the
#' discovery with their separation on the map. Each axis is divided by
#' its own maximum. Points on the diagonal indicate proportional distances.
#' A collapsed map is shown at zero. Interpreting apparent clusters requires
#' checking both small and large distances. Axis rescaling cannot measure
#' absolute MDS stress, which is given in the embedding diagnostics.
#'
#' @param discovery An unchanged result from [ls_discover()].
#' @param embedding The corresponding result from [ls_embed()].
#' @param ncol Number of panels per row.
#' @param max_pairs Optional positive integer limit on displayed pairs per
#'   panel. If needed, use equally spaced indices in the original distance
#'   vector. The same indices are used for every method. Normalisation and
#'   diagnostics use all pairs. The default `NULL` displays every pair.
#' @return A ggplot. Its data contain one row per displayed pair and method,
#'   including the original unit indices `i` and `j` in discovery score order.
#' @examples
#' d <- ls_discover(ls_simulate_scans(), unit = "scan")
#' e <- ls_embed(d, c("pca", "mds"))
#' ls_plot_shepard(d, e)
#' @export
ls_plot_shepard <- function(discovery, embedding, ncol = 2L, max_pairs = NULL) {
  .check_number(ncol, "ncol", min = 1, max = .Machine$integer.max, integer = TRUE)
  .check_discovery_state(discovery)
  .check_embedding(embedding)
  if (!identical(embedding$discovery_key, discovery$state_key)) {
    cli::cli_abort("Supply the embedding from this discovery fit.")
  }
  info <- embedding$diagnostics
  d <- embedding$scores
  ref <- as.numeric(discovery$distances)
  ix <- seq_along(ref)
  if (!is.null(max_pairs)) {
    .check_number(max_pairs, "max_pairs", min = 1, max = .Machine$integer.max, integer = TRUE)
    if (max_pairs < length(ref)) ix <- round(seq(1, length(ref), length.out = max_pairs))
  }
  n <- nrow(discovery$scores)
  # Invert the packed lower triangle without allocating an n by n array.
  last <- c(0, cumsum((n - 1):1))
  j <- findInterval(ix - 1, last)
  i <- j + (ix - last[j])
  comparison <- ref[ix] / max(ref)
  pairs <- lapply(info$method, function(method) {
    u <- d[d$method == method, ]
    if (!identical(u$sample_id, discovery$scores$sample_id) ||
        !identical(u$unit_id, discovery$scores$unit_id)) {
      cli::cli_abort("Embedding units must match the discovery in order.")
    }
    xy <- as.matrix(u[c("x", "y")])
    v <- as.numeric(stats::dist(xy / max(abs(xy), .Machine$double.xmin)))
    data.frame(i = i, j = j, reference = comparison,
               mapped = v[ix] / max(v, .Machine$double.xmin), method = method)
  })
  frame <- do.call(rbind, pairs)
  frame$panel <- factor(frame$method, levels = info$method,
                        labels = .map_labels()[info$method])
  ggplot2::ggplot(frame, ggplot2::aes(.data$reference, .data$mapped)) +
    ggplot2::geom_abline(slope = 1, intercept = 0, linetype = 2, colour = "#AD4F19") +
    ggplot2::geom_point(size = if (length(ix) < 500) 1.6 else 0.8,
                        alpha = if (length(ix) < 500) 0.65 else 0.25, colour = "#00766F") +
    ggplot2::coord_fixed(xlim = c(0, 1), ylim = c(0, 1)) +
    ggplot2::facet_wrap(ggplot2::vars(.data$panel), ncol = min(ncol, nrow(info))) +
    ggplot2::labs(x = "Full-spectrum distance / maximum",
                  y = "Map distance / maximum",
                  title = "Pairwise distances before and after projection",
                  subtitle = sprintf("%d of %d pairs per panel", length(ix), length(ref))) +
    theme_libs() +
    ggplot2::theme(strip.text = ggplot2::element_text(face = "bold", colour = "#12354B"),
                   panel.grid.major = ggplot2::element_line(colour = "#E8F0F1"))
}
