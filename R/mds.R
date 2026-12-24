# Metric SMACOF for a complete, equally weighted dissimilarity matrix.
# A common normalising factor cancels from the fit and the stopping rule.
.metric_mds <- function(distance, max_iter, tol) {
  n <- attr(distance, "Size")
  factor <- max(distance)
  target <- as.matrix(distance / factor)
  total <- sum(target^2)

  # Equal spectra have identical rows of dissimilarities. Start them
  # together and keep them together without downweighting repeated units.
  tied <- NULL
  if (any(distance == 0)) {
    tied <- max.col(target == 0, ties.method = "first")
  }
  z <- matrix(stats::runif(2 * n, -0.5, 0.5), ncol = 2L)
  if (!is.null(tied)) z <- z[tied, , drop = FALSE]
  z <- scale(z, center = TRUE, scale = FALSE)
  projected <- as.matrix(stats::dist(z))
  loss <- sum((target - projected)^2) / total
  converged <- FALSE
  for (iter in seq_len(max_iter)) {
    # The complete-graph Laplacian inverse on centred scores is I / n.
    # A zero fitted distance contributes no direction to the majoriser.
    coincident <- projected == 0
    projected[coincident] <- 1
    b <- -target / projected
    b[coincident] <- 0
    diag(b) <- -rowSums(b)
    z <- (b %*% z) / n
    if (!is.null(tied)) z <- z[tied, , drop = FALSE]
    projected <- as.matrix(stats::dist(z))
    previous <- loss
    loss <- sum((target - projected)^2) / total
    if (!is.finite(loss) || loss > previous + 1e-10) {
      cli::cli_abort("Metric MDS did not decrease stress. Check the distance scale.")
    }
    if (previous - loss <= tol) {
      converged <- TRUE
      break
    }
  }
  xy <- z * factor
  if (any(!is.finite(xy)) || max(abs(xy)) == 0) {
    cli::cli_abort("Metric MDS produced degenerate coordinates. Rescale input or change seed.")
  }
  list(coordinates = xy, stress = sqrt(loss), iterations = iter, converged = converged,
       settings = paste("Metric SMACOF, max iterations", max_iter, "tolerance", tol))
}

# Each column represents one focal unit. With a tied block occupying
# ranks lo:hi, average the positive part of rank - k over all tie orders.
.map_penalty <- function(distance, k) {
  a <- as.matrix(distance)
  diag(a) <- Inf
  cost <- function(rank) {
    r <- pmax(rank - k, 0)
    r * (r + 1) / 2
  }
  out <- apply(a, 2L, function(v) {
    lo <- rank(v, ties.method = "min")
    hi <- rank(v, ties.method = "max")
    (cost(hi) - cost(lo - 1)) / (hi - lo + 1)
  })
  diag(out) <- 0
  out
}

.map_rank_score <- function(penalty, selected, k) {
  n <- as.double(nrow(selected))
  if (k >= n / 2) return(NA_real_)
  1 - 2 * sum(penalty * selected) / (n * k * (2 * n - 3 * k - 1))
}

.embedding_key <- function(e) {
  digest::digest(list(e$scores, e$diagnostics, e$mode, e$unit, e$seed,
                      e$discovery_key), algo = "xxhash64", serializeVersion = 2L)
}

.check_embedding <- function(e) {
  if (!is.list(e) || !is.data.frame(e$scores) || !is.data.frame(e$diagnostics) ||
      !identical(e$map_key, .embedding_key(e))) {
    cli::cli_abort("Supply an unchanged result from the current {.fn ls_embed}.")
  }
}
