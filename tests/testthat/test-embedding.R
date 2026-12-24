test_that("PCA and full score geometry survive both discovery modes", {
  x <- ls_simulate_scans()
  for (mode in c("raw", "shape")) {
    d <- ls_discover(x, mode = mode, unit = "scan")
    v <- as.numeric(d$distances)
    if (mode == "shape") v <- 2 * sin(v / 2)
    expect_equal(as.numeric(dist(d$basis)), v, tolerance = 1e-10)
    u <- .balanced_axes(d$basis)
    expect_equal(as.numeric(dist(u)), v, tolerance = 1e-10)
    expect_lt(diff(range(apply(u, 2, sd))), 1e-9)
    e <- ls_embed(d, "pca")
    expect_identical(e$scores$x, d$scores$PC1)
    expect_identical(e$scores$y, d$scores$PC2)
    expect_identical(e$scores$cluster, d$scores$cluster)
    xy <- cbind(e$scores$x, e$scores$y)
    expect_equal(e$diagnostics$distance_rho,
      cor(as.numeric(dist(xy)), v, method = "spearman"))
    expect_silent(ggplot2::ggplot_build(ls_plot_embedding(e)))
  }
})

test_that("ties share boundary weights without self votes", {
  m <- .map_weights(dist(matrix(c(0, 0, 0, 3), ncol = 1L)), 1L)
  expect_equal(unname(m[,1]), c(0, .5, .5, 0))
  expect_equal(unname(m[,4]), c(1/3, 1/3, 1/3, 0))
  expect_equal(unname(colSums(m)), rep(1,4))
  expect_equal(unname(diag(m)), rep(0,4))
  rank_one <- ls_dataset(lapply(c(1, 1, 2, 3), function(i) ls_spectrum(1:5, i*(1:5))))
  d <- ls_discover(rank_one, mode = "raw")
  e <- ls_embed(d, "pca")
  expect_equal(e$scores$y, rep(0,4))
  expect_lt(e$diagnostics$unique_positions, 5)
  expect_error(ls_embed(d, "tsne"), "six units")
  expect_error(ls_embed(d, c("pca", "pca")), "distinct")
  expect_error(ls_embed(d, "tsme"), "distinct")
  expect_error(ls_embed(d, "pca", seed = -1), "seed")
  expect_error(ls_embed(d, "pca", neighbors = 3), "neighbors")
  expect_error(ls_plot_embedding(e, ncol = 0), "ncol")
  expect_error(ls_plot_embedding(list()), "ls_embed")
  d$scores$PC1[1] <- -100
  expect_error(ls_embed(d, "pca"), "unchanged")
})

test_that("the five engines preserve keys, partition, RNG and method independence", {
  for (pkg in c("Rtsne", "uwot", "songR", "sorenR")) skip_if_not_installed(pkg)
  x <- ls_simulate_scans()
  d <- ls_discover(x, unit = "scan")
  set.seed(231)
  before <- .Random.seed
  a <- ls_embed(d, seed = 47)
  expect_identical(.Random.seed, before)
  b <- ls_embed(d, rev(a$diagnostics$method), seed = 47)
  expect_identical(.Random.seed, before)
  expect_identical(a$diagnostics$method, c("pca","tsne","umap","song","soren"))
  expect_true(all(a$diagnostics$unique_positions <= 18L))
  expect_true(all(a$diagnostics$neighborhood_recall >= 0 &
                    a$diagnostics$neighborhood_recall <= 1))
  expect_true(all(is.finite(a$diagnostics$distance_rho)))
  expect_silent(ggplot2::ggplot_build(ls_plot_embedding(a, 3L)))
  for (method in a$diagnostics$method) {
    u <- a$scores[a$scores$method == method, ]
    expect_equal(u, b$scores[b$scores$method == method, ], tolerance = 1e-10)
    expect_identical(u$sample_id, d$scores$sample_id)
    expect_identical(u$cluster, d$scores$cluster)
  }
  p <- ls_probe_elements(x, d, data.frame(element = "Demo", wavelength_nm = 412))
  expect_identical(p$values$cluster, d$assignments$cluster)
})

test_that("standalone nonlinear engines work without the other optional views", {
  x <- ls_simulate_scans()[seq_len(117L)]
  d <- ls_discover(x, unit = "scan")
  for (m in c(tsne = "Rtsne", umap = "uwot", song = "songR", soren = "sorenR")) {
    if (!requireNamespace(m, quietly = TRUE)) next
    method <- switch(m, Rtsne = "tsne", uwot = "umap", songR = "song", sorenR = "soren")
    e <- ls_embed(d, method)
    expect_equal(nrow(e$scores), 9L)
    expect_true(all(is.finite(e$scores$x)))
    expect_identical(e$diagnostics$engine, m)
  }
})
