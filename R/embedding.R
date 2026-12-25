#' Compare unsupervised views of a full-spectrum discovery
#'
#' Display the same observations with PCA, metric multidimensional
#' scaling (MDS), t-SNE, UMAP, SONG and SOREN.
#' The original groups supply plot colours only. These views never change
#' the selected partition or the channels passed to [ls_probe_elements()].
#'
#' @param discovery A current result from [ls_discover()].
#' @param methods A nonempty vector of distinct names from `"pca"`, `"tsne"`,
#'   `"umap"`, `"song"`, `"soren"` and `"mds"`. The default runs the first
#'   five for backwards compatibility. PCA and MDS use
#'   base R. Other views require Rtsne, uwot, songR and sorenR respectively.
#'   An unavailable requested engine raises an error.
#' @param seed Nonnegative integer seed, reset separately for each method.
#' @param neighbors Number of neighbours to compare when evaluating each
#'   view. Defaults to the smaller of five and one third of the unit count
#'   rounded down. This does not control any fitting algorithm.
#' @param mds_max_iter Positive integer limit on SMACOF updates for MDS.
#' @param mds_tol Positive tolerance for the decrease in squared stress
#'   relative to the sum of squared target distances.
#' @return A list with `scores` (one row per unit and method), `diagnostics`
#'   (overlap of local neighbourhoods, global rank correlation of distances,
#'   trustworthiness, continuity, MDS fit diagnostics, number of unique
#'   coordinates, engine, version and settings), `seed`,
#'   `mode` and `unit`. Coordinate units and orientations vary across methods.
#' @details
#' Metric MDS uses the discovery distances directly, including angular
#' distances in shape mode. A single random start is followed by iterative
#' stress majorisation (SMACOF) with equal weights on all distinct pairs.
#' Fitted coordinates are returned in the original distance units. The
#' reported `stress` is the root sum of squared residuals divided by the
#' root sum of squared target distances. Smaller values indicate closer
#' agreement. Check `iterations` and `converged` before using a solution.
#' These three fields are missing for the other methods. A converged
#' solution may be a local minimum. Compare several seeds.
#'
#' PCA reuses the first two scores. The remaining four methods use all numerically
#' resolved principal axes with one global rescaling. This preserves relative
#' Euclidean distances for raw input and chord distances for unit vectors.
#' Chords and angles have the same ordering. SOREN receives an additional
#' orthogonal rotation with zero padding to equalise column variances, so
#' its internal standardisation acts as a single multiplier. It fits all
#' units without a calibration split and transforms every observation.
#' SONG uses its native prototype map with optional dispersion disabled.
#' Several units can share exactly the same position.
#'
#' For each unit the k nearest neighbours are compared with those in the
#' original full-spectrum distances, excluding self. Ties at each cutoff
#' divide the remaining weight equally. The dot product of the two weight
#' vectors divided by k gives expected overlap under independent tie breaking.
#' `neighborhood_recall` averages this over units. `distance_rho` is Spearman
#' correlation over all distinct pairs, or `NA` for constant distances.
#' `trustworthiness` penalises neighbours introduced by the map according
#' to their original ranks. `continuity` penalises lost neighbours according
#' to their projected ranks. Both scores range from zero to one and use
#' expected rank penalties under independent tie breaking. Both are `NA`
#' when k is at least half the unit count. Ties can reduce the scores even
#' for unchanged distances. See also [ls_plot_shepard()].
#'
#' These measures do not establish group validity. All engines except
#' PCA and metric MDS require at least six units. Full distance comparisons
#' require quadratic memory.
#' @examples
#' d <- ls_discover(ls_simulate_scans(), unit = "scan")
#' e <- ls_embed(d, methods = c("pca", "mds"), seed = 42)
#' e$diagnostics
#' ls_plot_embedding(e)
#' @export
ls_embed <- function(discovery, methods = c("pca", "tsne", "umap", "song", "soren"),
                     seed = 42L, neighbors = NULL,
                     mds_max_iter = 4000L, mds_tol = 1e-8) {
  engines <- c(pca = "stats", tsne = "Rtsne", umap = "uwot",
               song = "songR", soren = "sorenR", mds = "libscanR")
  if (!is.character(methods) || !length(methods) || !is.null(dim(methods)) ||
      anyDuplicated(methods) || !all(methods %in% names(engines))) {
    cli::cli_abort("Choose distinct methods from pca, tsne, umap, song, soren and mds.")
  }
  .check_number(seed, "seed", min = 0, max = .Machine$integer.max, integer = TRUE)
  .check_number(mds_max_iter, "mds_max_iter", min = 1, max = .Machine$integer.max, integer = TRUE)
  .check_number(mds_tol, "mds_tol", min = .Machine$double.xmin)
  d <- discovery
  if (!is.list(d) || !is.matrix(d$basis) || ncol(d$basis) < 2L ||
      !inherits(d$distances, "dist") || !is.data.frame(d$scores) ||
      !isTRUE(d$mode %in% c("shape", "raw")) ||
      !identical(d$input$assignments, d$assignments) ||
      !identical(d$scores$sample_id, attr(d$distances, "Labels")) ||
      !identical(d$scores$unit_id, seq_len(nrow(d$basis))) ||
      !identical(d$scores$cluster[d$assignments$unit_id], d$assignments$cluster) ||
      !identical(d$scores$PC1, d$basis[, 1]) || !identical(d$scores$PC2, d$basis[, 2]) ||
      any(!is.finite(d$basis)) || any(!is.finite(d$distances))) {
    cli::cli_abort("Supply an unchanged result from the current {.fn ls_discover}.")
  }
  .check_discovery_state(d)
  n <- nrow(d$basis)
  if (n < 6L && any(!methods %in% c("pca", "mds"))) {
    cli::cli_abort("Use at least six units for nonlinear views or select PCA and/or MDS.")
  }
  if (is.null(neighbors)) neighbors <- min(5L, n %/% 3L)
  .check_number(neighbors, "neighbors", min = 1, max = n - 2L, integer = TRUE)
  restore <- .seed_scope(seed)
  on.exit(restore(), add = TRUE)
  required <- unname(engines[setdiff(methods, "mds")])
  missing <- required[!vapply(required, requireNamespace, logical(1), quietly = TRUE)]
  if (length(missing)) {
    cli::cli_abort("Install the requested optional packages ({paste(missing, collapse = ', ')}) or choose fewer methods.")
  }

  z <- d$basis / max(abs(d$basis))
  z <- z / sqrt(mean(rowSums(z^2)))
  ref <- as.numeric(d$distances)
  expected <- if (d$mode == "shape") 2 * sin(ref / 2) else ref
  actual <- as.numeric(stats::dist(z))
  if (length(ref) != length(actual) || max(expected) <= 0 ||
      max(abs(expected / max(expected) - actual / max(actual))) > 1e-5) {
    cli::cli_abort("The score basis and distances disagree. Repeat {.fn ls_discover}.")
  }
  target <- .map_weights(d$distances, neighbors)
  if (neighbors < n / 2) target_penalty <- .map_penalty(d$distances, neighbors)
  reference_rank <- rank(ref)
  result <- lapply(unname(methods), function(method) {
    set.seed(seed)
    engine <- unname(engines[method])
    fit <- if (method == "mds") {
      .metric_mds(d$distances, mds_max_iter, mds_tol)
    } else {
      .fit_embedding(method, z, d$basis[, 1:2, drop = FALSE], seed)
    }
    xy <- fit$coordinates
    if (!is.matrix(xy) || !identical(dim(xy), c(n, 2L)) || any(!is.finite(xy))) {
      cli::cli_abort("Invalid coordinates returned by {.pkg {engine}}.")
    }
    mapped <- stats::dist(xy / max(abs(xy), .Machine$double.xmin))
    r <- rank(as.numeric(mapped))
    rho <- if (diff(range(r)) && diff(range(reference_rank))) {
      stats::cor(reference_rank, r)
    } else NA_real_
    selected <- .map_weights(mapped, neighbors)
    overlap <- sum(target * selected) / (as.double(n) * neighbors)
    trust <- continuity <- NA_real_
    if (neighbors < n / 2) {
      trust <- .map_rank_score(target_penalty, selected, neighbors)
      continuity <- .map_rank_score(.map_penalty(mapped, neighbors), target, neighbors)
    }
    engine_version <- if (method == "mds") getNamespaceVersion("libscanR") else utils::packageVersion(engine)
    scores <- d$scores[c("sample_id", "unit_id", "cluster")]
    scores$method <- method
    scores$x <- unname(xy[, 1L])
    scores$y <- unname(xy[, 2L])
    diagnostics <- tibble::tibble(method = method, neighbors = neighbors,
      neighborhood_recall = overlap, distance_rho = rho,
      unique_positions = nrow(unique(xy)), n = n, engine = engine,
      version = as.character(engine_version), settings = fit$settings,
      trustworthiness = trust, continuity = continuity,
      stress = if (method == "mds") fit$stress else NA_real_,
      iterations = if (method == "mds") fit$iterations else NA_integer_,
      converged = if (method == "mds") fit$converged else NA)
    list(scores = scores, diagnostics = diagnostics)
  })
  bind <- function(name) do.call(rbind, lapply(result, "[[", name))
  out <- list(scores = bind("scores"), diagnostics = bind("diagnostics"),
              seed = seed, mode = d$mode, unit = d$unit, discovery_key = d$state_key)
  out$map_key <- .embedding_key(out)
  out
}

.map_weights <- function(distance, k) {
  a <- as.matrix(distance)
  diag(a) <- Inf
  apply(a, 2L, function(v) {
    boundary <- sort.int(v, partial = k)[k]
    lower <- v < boundary
    tied <- v == boundary
    lower + tied * ((k - sum(lower)) / sum(tied))
  })
}

# A normalized Hadamard matrix is orthogonal. Orthogonal score columns
# make every output variance equal to the sum of input variances / m.
.balanced_axes <- function(z) {
  h <- matrix(1)
  while (nrow(h) < ncol(z)) h <- rbind(cbind(h, h), cbind(h, -h))
  z %*% h[seq_len(ncol(z)), , drop = FALSE] / sqrt(nrow(h))
}

.fit_embedding <- function(method, z, pc, seed) {
  n <- nrow(z)
  if (method == "pca") {
    xy <- pc
    settings <- "Centred PC1 and PC2"
  } else if (method == "tsne") {
    perplexity <- min(30L, (n - 2L) %/% 3L)
    xy <- Rtsne::Rtsne(z, pca = FALSE, theta = 0, perplexity = perplexity,
      check_duplicates = FALSE, num_threads = 1L, verbose = FALSE)$Y
    settings <- paste("Exact, perplexity", perplexity)
  } else if (method == "umap") {
    k <- min(15L, max(3L, n %/% 3L))
    dist <- as.matrix(stats::dist(z))
    # Supply self first, including when another unit has the same spectrum.
    diag(dist) <- -1
    idx <- t(apply(dist, 2L, order))[, seq_len(k), drop = FALSE]
    diag(dist) <- 0
    nn <- list(idx = idx, dist = matrix(dist[cbind(c(row(idx)), c(idx))], n))
    xy <- uwot::umap(z, n_neighbors = k, nn_method = nn, init = "random",
      min_dist = 0.1, n_threads = 1L, n_sgd_threads = 1L, verbose = FALSE)
    settings <- paste("Exact neighbours", k, "including self, min_dist 0.1")
  } else if (method == "song") {
    cap <- min(100L, n)
    xy <- songR::song(z, d = 2L, k = 3L, seed = seed, verbose = FALSE,
                      dispersion = FALSE, max_prototypes = cap)$embedding
    settings <- paste("Native, k 3, prototype cap", cap)
  } else {
    k <- min(5L, n - 1L)
    u <- .balanced_axes(z)
    control <- sorenR::soren_control(calibration_size = 0L, neighbors = k,
      initial_prototypes = min(n, 64L), seed = seed)
    model <- sorenR::soren_fit(u, control = control)
    xy <- sorenR::soren_transform(model, u)
    settings <- paste("Balanced axes, neighbours", k, "prototypes", nrow(model$prototypes))
  }
  list(coordinates = xy, settings = settings)
}
