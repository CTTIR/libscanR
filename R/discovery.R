#' Discover differences across complete spectra before choosing elements
#'
#' Groups spectra without using sample classes, concentrations, reference
#' lines or wavelength windows. The first step is exploratory. Clustering
#' always partitions varying data, including noise. Inspect silhouettes,
#' cluster sizes, acquisition order and robustness to scaling before
#' interpreting any split. Use [ls_probe_elements()] as a separate step.
#'
#' @param x A [ls_dataset()]. Each spectrum contributes its shot mean.
#'   A logical `included` column, if present, excludes FALSE rows from both
#'   steps. All retained spectra need the same preprocessing history.
#' @param k Candidate numbers of groups, integers of at least two. Only
#'   cuts below the number of units and above the distance noise floor
#'   are evaluated. The highest mean silhouette wins, ties favour fewer groups.
#' @param mode Use `"shape"` for median subtraction and L2 normalisation
#'   within each unit followed by angular distance in radians. Constant
#'   spectra have no direction. Use `"raw"` for Euclidean distances in
#'   input intensity units. Shape suppresses additive offsets and positive
#'   gain changes, but cannot remove all measurement effects.
#' @param unit Use `"spectrum"` for individual readings. With `"scan"`,
#'   average included positions within each (series, scan) before any
#'   transformation. Only acquisition keys and the inclusion flag are read
#'   from the sample table. Each unit contributes equally to fitting.
#' @param n_regions Maximum number of separated local maxima to return.
#' @param separation_nm Minimum spacing between selected maxima in nm.
#' @param baseline Optional correction applied to each unit after aggregation,
#'   before shape normalisation or Euclidean comparison. The default leaves
#'   intensities unchanged. `"median"` subtracts a running median with radius
#'   20 channels and reflected edges. `"asls"` uses asymmetric least squares
#'   with a curvature penalty on actual wavelengths, lambda 1e5, asymmetry
#'   0.01 and up to ten iterations. Segments are processed independently.
#'   This setting does not change the input used for line contrasts.
#' @return A list with selected `k`, candidate `diagnostics`, `scores` per
#'   unit, `assignments` per included acquisition, two PCA variance fractions,
#'   distances, the fitted average-linkage `tree`, transformed cluster means, a per-channel `channels` table
#'   and its ranked subset `regions`. The `basis` holds centred scores along
#'   all numerically resolved axes for [ls_embed()]. The input is retained for
#'   alignment checks. Sample IDs in scan scores refer to scan units.
#' @details
#' Average-linkage clustering uses full distances. PCA is a centred
#' two-dimensional display, with a zero second axis for rank-one data.
#' Silhouette is (b - a) / max(a, b) for mean within-group distance a
#' and smallest mean distance to any other group b. Singletons score zero.
#' The algorithm requires quadratic storage in the number of units.
#'
#' Channel importance is the between-group sum of squares for that
#' channel divided by the total centred sum of squares across all channels.
#' Its sum is the fraction explained by the selected partition. The
#' within-channel fraction is `eta2`. Maxima can reflect continuum or
#' artefacts as well as emission features. The ranking is descriptive,
#' computed on the same observations as the groups, with no p-values.
#' A step larger than five times the median grid spacing breaks a region.
#' No resampling or interpolation of the wavelength axis is performed.
#' @examples
#' x <- ls_simulate_scans()
#' d <- ls_discover(x, unit = "scan")
#' d$diagnostics
#' head(d$regions)
#' ls_plot_discovery(d)
#' @export
ls_discover <- function(x, k = 2:5, mode = c("shape", "raw"),
                        unit = c("spectrum", "scan"), n_regions = 12L,
                        separation_nm = 0.3, baseline = c("none", "median", "asls")) {
  baseline <- match.arg(baseline)
  mode <- match.arg(mode)
  unit <- match.arg(unit)
  .check_number(n_regions, "n_regions", min = 1, integer = TRUE)
  .check_number(separation_nm, "separation_nm", min = 0)
  .check_numeric_vector(k, "k")
  if (any(k < 2 | k != floor(k))) cli::cli_abort("Use integer cluster counts of at least two.")
  input <- .discovery_input(x, unit)
  input$baseline <- baseline
  map <- input$map
  freq <- tabulate(map$unit_id)
  n <- length(freq)
  k <- sort(unique(k[k < n]))
  if (!length(k)) cli::cli_abort("Choose a cluster count smaller than the number of included units.")
  y <- .discovery_matrix(input, mode)
  # Stable chord distances avoid rounding tiny angles to zero via acos.
  scale <- if (mode == "raw") max(abs(y)) else 1
  if (scale == 0) cli::cli_abort("No spectral variation.")
  delta <- stats::dist(y / scale)
  if (mode == "shape") {
    delta[] <- 2 * asin(pmin(1, as.numeric(delta) / 2))
  }
  if (any(!is.finite(delta)) || max(delta) <= 64 * .Machine$double.eps) {
    cli::cli_abort("No resolvable spectral variation in this representation.")
  }
  tree <- stats::hclust(delta, method = "average")
  k <- k[tree$height[n - k + 1L] > 64 * .Machine$double.eps]
  if (!length(k)) cli::cli_abort("Too few distinct units for the requested partitions.")
  dist_matrix <- as.matrix(delta)
  candidates <- lapply(k, function(count) {
    g <- unname(stats::cutree(tree, k = count))
    sizes <- tabulate(g)
    means <- rowsum(dist_matrix, g, reorder = TRUE) / sizes
    idx <- cbind(g, seq_along(g))
    a <- means[idx] * sizes[g] / pmax(1, sizes[g] - 1L)
    means[idx] <- Inf
    b <- apply(means, 2L, min)
    sw <- ifelse(sizes[g] == 1L | pmax(a, b) == 0, 0, (b - a) / pmax(a, b))
    list(group = g, sw = unname(sw), smallest = min(sizes))
  })
  diagnostic <- tibble::tibble(k = k,
    silhouette = vapply(candidates, function(z) mean(z$sw), numeric(1)),
    smallest = vapply(candidates, function(z) z$smallest, integer(1)))
  best <- which.max(diagnostic$silhouette)
  g <- candidates[[best]]$group
  centre <- rowsum(y, g) / tabulate(g)
  if (any(!is.finite(centre))) cli::cli_abort("Group means overflowed. Rescale intensities.")
  # Diagonalise the smaller Gram matrix for spectra with very many channels.
  centred <- scale(y / scale, center = TRUE, scale = FALSE)
  eig <- eigen(tcrossprod(centred), symmetric = TRUE)
  eigenvalues <- pmax(eig$values, 0)
  eigenvalues[eigenvalues <= eigenvalues[1L] * .Machine$double.eps * max(dim(centred))] <- 0
  axes <- eigenvalues[1:2]
  keep <- seq_len(max(2L, sum(eigenvalues > 0)))
  basis <- sweep(eig$vectors[, keep, drop = FALSE], 2L,
                 sqrt(eigenvalues[keep]) * scale, "*")
  pc <- basis[, 1:2, drop = FALSE]
  if (any(!is.finite(pc)) || any(!is.finite(delta * scale))) {
    cli::cli_abort("Non-finite distances or scores. Rescale the input.")
  }
  ss <- colSums(centred^2)
  between <- colSums(rowsum(centred, g)^2 / tabulate(g))
  channels <- tibble::tibble(wavelength_nm = x$wavelength,
    importance = unname(between / sum(ss)),
    variance_share = unname(ss / sum(ss)),
    eta2 = ifelse(ss > 0, pmin(1, between / ss), NA_real_))
  regions <- .discovery_regions(channels, n_regions, separation_nm)
  unit_ids <- if (unit == "scan") paste0("scan_", seq_len(n)) else map$sample_id
  scores <- tibble::tibble(sample_id = unit_ids, unit_id = seq_len(n), n = freq,
    PC1 = pc[, 1], PC2 = pc[, 2], cluster = factor(g), silhouette = candidates[[best]]$sw)
  assignments <- map
  assignments$cluster <- scores$cluster[map$unit_id]
  input$assignments <- assignments
  input$regions <- regions
  tree$labels <- unit_ids
  tree$height <- tree$height * scale
  attr(delta, "Labels") <- unit_ids
  attr(delta, "method") <- if (mode == "shape") "spectral angle" else "euclidean"
  result <- list(mode = mode, unit = unit, baseline = baseline, k = k[best], diagnostics = diagnostic, scores = scores,
       assignments = assignments, variance_explained = axes / sum(ss),
       distances = delta * scale, tree = tree, basis = basis, centres = centre, channels = channels,
       regions = regions, input = input)
  result$state_key <- .discovery_key(result)
  result
}

# Commit all components that determine a displayed or analysed measurement
# to one identity. Serialization version 2 materialises compact vectors.
.discovery_key <- function(d) {
  d[["state_key"]] <- NULL
  digest::digest(d, algo = "xxhash64", serializeVersion = 2L)
}

.check_discovery_state <- function(discovery) {
  if (!is.list(discovery) || anyDuplicated(names(discovery)) ||
      !is.character(discovery[["state_key"]]) ||
      !identical(discovery[["state_key"]], .discovery_key(discovery))) {
    cli::cli_abort("Supply an unchanged fit from the current {.fn ls_discover}.")
  }
  invisible(TRUE)
}

.discovery_matrix <- function(input, mode) {
  map <- input$map
  freq <- tabulate(map$unit_id)
  y <- input$intensity
  if (input$unit == "scan") y <- rowsum(y, map$unit_id, reorder = FALSE) / freq
  if (any(!is.finite(y))) cli::cli_abort("Scan means overflowed. Rescale input intensities.")
  if (!is.null(input$baseline) && input$baseline != "none") {
    y <- .remove_unit_baseline(y, input$contract$wavelength, input$baseline)
  }
  if (mode == "shape") {
    size <- apply(abs(y), 1L, max)
    y <- y / ifelse(size > 0, size, 1)
    y <- y - apply(y, 1L, stats::median)
    size <- sqrt(rowSums(y^2))
    if (any(size == 0)) {
      cli::cli_abort("Constant units have no spectral direction. Inspect the data or use raw mode.")
    }
    y <- y / size
  }
  y
}

.discovery_input <- function(x, unit) {
  contract <- .spectral_feature_contract(x)
  m <- x$sample_info
  take <- seq_len(x$n_spectra)
  if ("included" %in% names(m)) {
    if (!is.logical(m$included) || !is.null(dim(m$included)) || anyNA(m$included)) {
      cli::cli_abort("Provide a complete logical inclusion flag.")
    }
    take <- which(m$included)
  }
  if (!length(take)) cli::cli_abort("No included spectra.")
  map <- tibble::tibble(sample_id = as.character(m$sample_id[take]), unit_id = seq_along(take))
  if (unit == "scan") {
    if (!all(c("series", "scan", "position") %in% names(m))) {
      cli::cli_abort("Scan units require series, scan and position columns.")
    }
    info <- m[take, c("series", "scan", "position"), drop = FALSE]
    info$band <- "all"
    info$included <- TRUE
    info$contrast <- 0
    .check_scan_table(info)
    key <- paste(match(info$series, unique(info$series)), match(info$scan, unique(info$scan)))
    map$unit_id <- match(key, unique(key))
    map$series <- info$series
    map$scan <- info$scan
    map$position <- info$position
  }
  list(contract = contract, unit = unit, map = map, rows = take,
       intensity = x$intensity_matrix[take, , drop = FALSE])
}

.ls_check_discovery <- function(x, discovery) {
  if (!is.list(discovery) || !is.list(discovery$input) ||
      !identical(discovery$assignments, discovery$input$assignments) ||
      !identical(discovery$regions, discovery$input$regions) ||
      !isTRUE(discovery$unit %in% c("spectrum", "scan"))) {
    cli::cli_abort("Expected unchanged assignments and regions from {.fn ls_discover}.")
  }
  .check_discovery_state(discovery)
  input <- .discovery_input(x, discovery$unit)
  if (!identical(input, discovery$input[names(input)])) {
    cli::cli_abort("The dataset or processing changed. Repeat {.fn ls_discover} before probing lines.")
  }
  invisible(input$rows)
}

.discovery_regions <- function(channels, n, spacing) {
  w <- channels$wavelength_nm
  v <- channels$importance
  candidates <- unlist(lapply(.axis_blocks(w), function(ix) {
    x <- v[ix]
    ix[x > 0 & x > c(-Inf, x[-length(x)]) & x >= c(x[-1L], -Inf)]
  }), use.names = FALSE)
  out <- integer()
  for (j in candidates[order(-v[candidates], w[candidates])]) {
    if (all(abs(w[out] - w[j]) + 8 * .Machine$double.eps * max(w) >= spacing)) {
      out <- c(out, j)
      if (length(out) == n) break
    }
  }
  tibble::add_column(channels[out, , drop = FALSE], rank = seq_along(out), .before = 1)
}
