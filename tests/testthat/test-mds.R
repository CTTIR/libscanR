test_that("MDS fits the original angles or raw distances, with reproducible stress", {
  x <- ls_simulate_scans()
  for (mode in c("shape", "raw")) {
    d <- ls_discover(x, unit = "scan", mode = mode)
    set.seed(912)
    before <- .Random.seed
    e <- ls_embed(d, c("pca", "mds"), seed = 41L)
    expect_identical(before, .Random.seed)
    single <- ls_embed(d, "mds", seed = 41L)
    expect_equal(single$scores, e$scores[e$scores$method == "mds", ])
    expect_equal(single$diagnostics, e$diagnostics[2L, ])
    expect_identical(single$scores$sample_id, d$scores$sample_id)
    expect_identical(single$scores$cluster, d$scores$cluster)
    expect_identical(single$discovery_key, d$state_key)
    expect_true(is.na(e$diagnostics$stress[1]))
    expect_true(single$diagnostics$converged)
    expect_true(single$diagnostics$iterations > 1)
    target <- as.numeric(d$distances)
    obs <- as.numeric(dist(single$scores[c("x", "y")]))
    expect_equal(single$diagnostics$stress, sqrt(sum((target - obs)^2) / sum(target^2)))
    one <- ls_embed(d, "mds", seed = 41L, mds_max_iter = 1L)
    expect_false(one$diagnostics$converged)
    expect_identical(one$diagnostics$iterations, 1L)
    expect_gt(one$diagnostics$stress, single$diagnostics$stress)
    plot <- ls_plot_embedding(e)
    layout <- ggplot2::ggplot_build(plot)$layout$layout
    expect_identical(as.integer(layout$ROW), c(1L, 1L))
    expect_identical(as.integer(layout$COL), c(1L, 2L))
    expect_match(as.character(layout$panel[1]), "^PCA ")
    expect_match(as.character(layout$panel[2]), "^Metric MDS ")
    expect_identical(plot$data$unit_id, rep(d$scores$unit_id, 2))
    expect_identical(plot$data$cluster, rep(d$scores$cluster, 2))
  }
})

test_that("metric majorisation keeps coincident units and handles extreme scales", {
  build <- function(scale) {
    ds <- ls_dataset(lapply(c(1, 1, 2, 4), function(i) ls_spectrum(1:5, scale * i * (1:5))))
    ls_embed(ls_discover(ds, mode = "raw"), "mds", neighbors = 2L)
  }
  e <- build(1)
  expect_identical(e$scores$x[1], e$scores$x[2])
  expect_identical(e$scores$y[1], e$scores$y[2])
  expect_identical(e$diagnostics$unique_positions, 3L)
  expect_true(is.na(e$diagnostics$trustworthiness))
  expect_true(is.na(e$diagnostics$continuity))
  for (f in c(1e-200, 1e200)) {
    v <- build(f)
    expect_equal(v$diagnostics$stress, e$diagnostics$stress, tolerance = 1e-8)
    expect_equal(v$scores$x / f, e$scores$x, tolerance = 1e-8)
    expect_equal(v$scores$y / f, e$scores$y, tolerance = 1e-8)
  }
})

test_that("normalised rank scores use expected loss at ties, excluding self", {
  d <- dist(matrix(c(0, 0, 0, 3), ncol = 1L))
  v <- .map_penalty(d, 1)
  expect_equal(unname(v[, 1]), c(0, 0.5, 0.5, 2))
  expect_equal(unname(v[, 4]), c(1, 1, 1, 0))
  expect_equal(.map_rank_score(v, .map_weights(d, 1L), 1L), 1 - 2.5/8)
  x <- ls_simulate_scans()
  d <- ls_discover(x, unit = "scan", mode = "raw")
  e <- ls_embed(d, "pca", neighbors = 2L)
  rank_error <- function(a, b) {
    D <- as.matrix(a)
    F <- as.matrix(b)
    diag(D) <- diag(F) <- Inf
    loss <- 0
    n <- nrow(D)
    for (i in seq_len(n)) {
      predicted <- order(F[i, ])[1:2]
      original <- rank(D[i, ])[predicted]
      loss <- loss + sum(pmax(original - 2, 0))
    }
    1 - loss / (n * (2 * n - 7))
  }
  p <- dist(e$scores[c("x", "y")])
  expect_equal(e$diagnostics$trustworthiness, rank_error(d$distances, p))
  expect_equal(e$diagnostics$continuity, rank_error(p, d$distances))
})

test_that("Shepard comparisons preserve pair identities and reject changed inputs", {
  x <- ls_simulate_scans()
  d <- ls_discover(x, unit = "scan")
  e <- ls_embed(d, c("mds", "pca"))
  p <- ls_plot_shepard(d, e)
  expect_silent(ggplot2::ggplot_build(p))
  n <- nrow(d$scores)
  expect_equal(nrow(p$data), n * (n - 1))
  expect_equal(p$data$reference, as.matrix(d$distances)[cbind(p$data$i, p$data$j)] /
               max(d$distances))
  short <- ls_plot_shepard(d, e, max_pairs = 11L)$data
  expect_identical(nrow(short), 22L)
  expect_identical(short$i[1:11], short$i[12:22])
  expect_identical(short$j[1:11], short$j[12:22])
  for (method in unique(short$method)) {
    z <- as.matrix(dist(e$scores[e$scores$method == method, c("x", "y")]))
    q <- short[short$method == method, ]
    expect_equal(q$mapped, z[cbind(q$i, q$j)] / max(z))
  }
  expect_error(ls_plot_shepard(d, e, max_pairs = 1.1), "max_pairs")
  expect_error(ls_plot_shepard(d, e, ncol = 0), "ncol")
  expect_error(ls_embed(d, "mds", mds_max_iter = 0), "mds_max_iter")
  expect_error(ls_embed(d, "mds", mds_tol = 0), "mds_tol")
  other <- ls_discover(ls_simulate_scans(777), unit = "scan")
  expect_error(ls_plot_shepard(other, e), "this discovery")
  changed <- d
  changed$distances <- changed$distances * 2
  expect_error(ls_embed(changed, "mds"), "ls_discover")
  expect_error(ls_plot_shepard(changed, e), "ls_discover")
  e$scores$x <- rev(e$scores$x)
  expect_error(ls_plot_shepard(d, e), "ls_embed")
  expect_error(ls_plot_embedding(e), "ls_embed")
})
