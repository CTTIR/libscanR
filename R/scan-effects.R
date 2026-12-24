#' Decompose balanced repeated scans by source and pass
#'
#' Apply analysis of variance simultaneous component analysis (ASCA) to
#' scan-level spectra after [ls_discover()]. Source and pass labels are
#' supplied only here. They do not change discovery or cluster membership.
#'
#' @param discovery An unchanged [ls_discover()] result with `unit = "scan"`.
#' @param source,pass Vectors of source and pass labels, one per scan in
#'   `discovery$scores` order. If named, names must match the scan sample IDs
#'   exactly in that order. Both factors require at least two observed levels
#'   and exactly one scan per source and pass combination. A source must
#'   identify the same unit across passes. Check labels within each scan.
#' @return A list including `design` in scan order, `shares` giving each
#'   effect's share of total centred sum of squares, numerical rank and the
#'   first two fractions within the effect, `scores` and `loadings` of those
#'   axes, `residualized` (spectra minus pass means), `comparison` (separate
#'   PCA scores before and after that subtraction), and `omissions` (shares
#'   after leaving out one level at a time while retaining at least two levels
#'   per factor). A constant subset has undefined shares (`NA`).
#' @details
#' Each scan is weighted equally, regardless of the number of retained
#' positions. The analysis uses the same representation as discovery,
#' including any preprocessing. Omissions hold this representation fixed.
#' In the grand-mean-centred matrix the two main effects are the respective
#' group means repeated at each observation. The residual contains both the
#' interaction and measurement error, which are inseparable here. These
#' matrices are orthogonal for the complete balanced design. Shares describe
#' the Euclidean variation of the represented spectra, even if discovery
#' used angles for clustering. They do not establish causal effects.
#'
#' PCA is fitted separately to each effect. Its loading of largest absolute
#' magnitude on each axis is oriented positively. Missing axes have zero
#' scores and loadings. Within-effect fractions are undefined for a zero
#' effect. Removing pass means eliminates their contribution by construction
#' and can remove signal of interest. The remaining structure can still
#' reflect acquisition order. No significance tests are performed.
#' @examples
#' x <- ls_simulate_scans()
#' d <- ls_discover(x, unit = "scan")
#' first <- !duplicated(d$assignments$unit_id)
#' i <- match(d$assignments$sample_id[first], x$sample_info$sample_id)
#' m <- x$sample_info[i, ]
#' f <- ls_scan_effects(d, interaction(m$series, m$level), m$pass)
#' f$shares
#' ls_plot_effects(f, "adjusted")
#' @export
ls_scan_effects <- function(discovery, source, pass) {
  d <- discovery
  .check_discovery_state(d)
  if (!identical(d$unit, "scan")) {
    cli::cli_abort("Use {.fn ls_discover} with {.code unit = 'scan'} for repeated scans.")
  }
  ids <- d$scores$sample_id
  source <- .effect_factor(source, ids, "source")
  pass <- .effect_factor(pass, ids, "pass")
  if (as.double(nlevels(source)) * nlevels(pass) != length(ids) ||
      anyDuplicated(data.frame(source, pass))) {
    cli::cli_abort("Use a balanced design with exactly one scan per source and pass combination.")
  }
  design <- d$scores[c("sample_id", "unit_id", "n")]
  design$source <- source
  design$pass <- pass
  y <- .discovery_matrix(d$input, d$mode)
  wavelength <- d$channels$wavelength_nm
  if (nrow(y) != length(ids) || ncol(y) != length(wavelength) || any(!is.finite(y))) {
    cli::cli_abort("Expected one finite spectrum per scan on the discovery grid.")
  }
  # Remove a common scale before centring and squaring to avoid overflow.
  size <- max(abs(y))
  if (size == 0) cli::cli_abort("No variation among scans.")
  z <- y / size
  z <- sweep(z, 2L, colMeans(z))
  total <- sum(z^2)
  if (total == 0) cli::cli_abort("No variation among scans.")
  terms <- .effect_matrices(z, source, pass)
  after <- z - terms$pass
  rownames(after) <- ids
  fits <- lapply(terms, .effect_pca, size = size, total = total)
  shares <- tibble::tibble(
    effect = names(terms),
    share = unname(vapply(terms, function(x) sum(x^2) / total, numeric(1))),
    rank = unname(vapply(fits, function(x) x$rank, integer(1))),
    pc1_fraction = unname(vapply(fits, function(x) x$fraction[1], numeric(1))),
    pc2_fraction = unname(vapply(fits, function(x) x$fraction[2], numeric(1)))
  )
  if (abs(sum(shares$share) - 1) > 1e-8) {
    cli::cli_abort("Unstable sum of squares. Check the scan design and input scale.")
  }
  scores <- do.call(rbind, lapply(names(fits), function(key) {
    tibble::add_column(design, effect = key, PC1 = fits[[key]]$score[, 1],
                       PC2 = fits[[key]]$score[, 2])
  }))
  loadings <- do.call(rbind, lapply(names(fits), function(key) {
    tibble::tibble(wavelength_nm = wavelength, effect = key,
                   PC1 = fits[[key]]$loading[, 1], PC2 = fits[[key]]$loading[, 2])
  }))
  before <- .effect_pca(z, size, total)
  adjusted <- .effect_pca(after, size, total)
  comparison <- rbind(
    tibble::add_column(design, stage = "Original", PC1 = before$score[, 1],
                       PC2 = before$score[, 2]),
    tibble::add_column(design, stage = "Pass means removed", PC1 = adjusted$score[, 1],
                       PC2 = adjusted$score[, 2])
  )
  residualized <- after * size
  if (any(!is.finite(residualized))) cli::cli_abort("Rescale intensities before subtracting pass means.")
  list(design = design, shares = shares, scores = scores, loadings = loadings,
       residualized = residualized, comparison = comparison, mode = d$mode,
       omissions = .effect_omissions(z, source, pass))
}

.effect_factor <- function(v, ids, label) {
  if (!is.null(dim(v)) || length(v) != length(ids) ||
      !(is.factor(v) || is.character(v) || is.logical(v) ||
        (is.numeric(v) && !is.complex(v))) ||
      anyNA(v) || (is.numeric(v) && any(!is.finite(v))) ||
      anyNA(as.character(v)) || any(!nzchar(trimws(as.character(v))))) {
    cli::cli_abort("Supply one non-missing {.arg {label}} label per scan.")
  }
  if (!is.null(names(v)) && !identical(names(v), ids)) {
    cli::cli_abort("Named {.arg {label}} labels must match scan sample IDs in scores order.")
  }
  out <- if (is.factor(v)) droplevels(v) else factor(v, levels = unique(v))
  if (nlevels(out) < 2L || nlevels(out) != length(unique(v))) {
    cli::cli_abort("Supply at least two distinct, unambiguous {.arg {label}} levels.")
  }
  unname(out)
}

.effect_matrices <- function(z, source, pass) {
  group_mean <- function(g) {
    id <- match(g, unique(g))
    mu <- rowsum(z, id, reorder = FALSE) / tabulate(id)
    mu[id, , drop = FALSE]
  }
  a <- group_mean(source)
  b <- group_mean(pass)
  list(source = a, pass = b, residual = z - a - b)
}

.effect_pca <- function(z, size, total) {
  score <- matrix(0, nrow(z), 2)
  loading <- matrix(0, ncol(z), 2)
  rank <- 0L
  fraction <- rep(NA_real_, 2)
  ss <- sum(z^2)
  if (ss > total * (64 * .Machine$double.eps)^2) {
    fit <- svd(z, nu = 2L, nv = 2L)
    rank <- as.integer(sum(fit$d > fit$d[1] * .Machine$double.eps * max(dim(z))))
    ix <- seq_len(min(2L, rank))
    fraction <- c(0, 0)
    for (j in ix) {
      v <- fit$v[, j]
      direction <- sign(v[which.max(abs(v))])
      loading[, j] <- v * direction
      score[, j] <- fit$u[, j] * direction * fit$d[j] * size
      fraction[j] <- fit$d[j]^2 / ss
    }
    if (any(!is.finite(score))) cli::cli_abort("Rescale intensities before calculating scores.")
  }
  list(rank = rank, score = score, loading = loading, fraction = fraction)
}

.effect_omissions <- function(z, source, pass) {
  out <- tibble::tibble(factor = character(), omitted = character(), source = numeric(),
                        pass = numeric(), residual = numeric())
  factors <- list(source = source, pass = pass)
  for (key in names(factors)) {
    g <- factors[[key]]
    if (nlevels(g) < 3L) next
    for (level in levels(g)) {
      keep <- g != level
      y <- z[keep, , drop = FALSE]
      y <- sweep(y, 2L, colMeans(y))
      ss <- sum(y^2)
      values <- if (ss > 0) {
        terms <- .effect_matrices(y, source[keep], pass[keep])
        unname(vapply(terms, function(m) sum(m^2) / ss, numeric(1)))
      } else {
        rep(NA_real_, 3L)
      }
      out <- tibble::add_row(out, factor = key, omitted = level, source = values[1],
                              pass = values[2], residual = values[3])
    }
  }
  out
}
