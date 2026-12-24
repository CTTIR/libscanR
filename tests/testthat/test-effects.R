effect_input <- function(rows) {
  x <- ls_dataset(lapply(rows, function(v) ls_spectrum(c(390:393, 457:460), v)))
  x$sample_info$series <- "A"
  x$sample_info$scan <- seq_along(rows)
  x$sample_info$position <- 1
  ls_discover(x, unit = "scan", mode = "raw", k = 2)
}

test_that("balanced effects agree with independent cell means and SVD", {
  x <- ls_simulate_scans()
  d <- ls_discover(x, unit = "scan")
  first <- !duplicated(d$assignments$unit_id)
  m <- x$sample_info[match(d$assignments$sample_id[first], x$sample_info$sample_id), ]
  src <- interaction(m$series, m$level)
  f <- ls_scan_effects(d, src, m$pass)
  a <- which(x$sample_info$included)
  z <- t(vapply(split(a, d$assignments$unit_id), function(i) {
    y <- colMeans(x$intensity_matrix[i, ])
    y <- y - median(y)
    y / sqrt(sum(y^2))
  }, numeric(x$n_channels)))
  z <- scale(z, scale = FALSE)
  group <- function(g) t(vapply(g, function(k) colMeans(z[g == k, ]), numeric(ncol(z))))
  s <- group(as.character(src))
  p <- group(m$pass)
  expect_equal(f$shares$effect, c("source", "pass", "residual"))
  expect_equal(f$design$sample_id, d$scores$sample_id)
  expect_equal(unname(f$residualized), unname(z - p), ignore_attr = TRUE)
  expect_equal(sum(f$shares$share), 1)
  expect_identical(rownames(f$residualized), f$design$sample_id)
  ref <- list(source = s, pass = p, residual = z - s - p)
  for (key in names(ref)) {
    v <- ref[[key]]
    r <- f$shares[f$shares$effect == key, ]
    expect_equal(r$share, sum(v^2) / sum(z^2))
    eig <- eigen(tcrossprod(v), symmetric = TRUE)
    expect_equal(r$pc1_fraction, eig$values[1] / sum(v^2))
    expect_equal(r$pc2_fraction, eig$values[2] / sum(v^2))
    coeff <- as.matrix(f$loadings[f$loadings$effect == key, c("PC1","PC2")])
    expect_equal(unname(crossprod(coeff)), diag(2))
    expect_equal(unname(v %*% coeff),
                 unname(as.matrix(f$scores[f$scores$effect == key, c("PC1","PC2")])))
  }
  expect_equal(nrow(f$omissions), 9)
  expect_equal(rowSums(f$omissions[c("source","pass","residual")]), rep(1,9))
  late <- z[m$pass != 1L, ]
  pc <- scale(late, scale = FALSE)
  effect <- colMeans(pc[m$pass[m$pass != 1L] == 2L, ])
  j <- f$omissions$factor == "pass" & f$omissions$omitted == "1"
  expect_equal(f$omissions$pass[j], nrow(late) * sum(effect^2) / sum(pc^2))
  for (view in c("shares", "scores", "loadings", "adjusted")) {
    expect_silent(ggplot2::ggplot_build(ls_plot_effects(f, view)))
  }
})

test_that("zero effects, rank-one spectra and detector gaps are explicit", {
  d <- effect_input(lapply(c(1,2,3,4), function(i) i * (1:8)))
  src <- c("a","a","b","b")
  pass <- c(1,2,1,2)
  f <- ls_scan_effects(d, src, pass)
  expect_equal(f$shares$share, c(.8,.2,0))
  expect_identical(f$shares$rank, c(1L,1L,0L))
  expect_true(all(is.na(f$shares$pc1_fraction[3])))
  expect_true(all(f$scores$PC2 == 0))
  expect_true(all(f$loadings$PC2 == 0))
  expect_equal(nrow(f$omissions), 0)
  expect_silent(ggplot2::ggplot_build(ls_plot_effects(f)))
  plt <- ls_plot_effects(f, "loadings")
  expect_equal(unique(plt$data$segment), 1:2)
  expect_equal(length(unique(ggplot2::ggplot_build(plt)$data[[2]]$group)), 2)
  names(src) <- names(pass) <- d$scores$sample_id
  expect_identical(f, ls_scan_effects(d, src, pass))
  only <- effect_input(lapply(c(1,2,1,2), function(i) i * (1:8)))
  effect <- ls_scan_effects(only, src, pass)
  expect_equal(effect$shares$share, c(0,1,0))
  expect_equal(effect$comparison$PC1[5:8], rep(0,4))
  expect_equal(effect$residualized[], effect$residualized[] * 0, tolerance = 1e-12)
  perm <- c(3,2,4,1)
  unsorted <- effect_input(lapply(perm, function(i) i * (1:8)))
  expect_equal(ls_scan_effects(unsorted, unname(src[perm]), unname(pass[perm]))$shares, f$shares)
})

test_that("design checks reject missing, unbalanced and misaligned scans", {
  d <- effect_input(lapply(1:4, function(i) i * (1:8)))
  src <- c("a","a","b","b")
  pass <- c(1,2,1,2)
  expect_error(ls_scan_effects(d, src[-1], pass), "per scan")
  expect_error(ls_scan_effects(d, src, c(1, 2, 1, 1)), "balanced")
  expect_error(ls_scan_effects(d, src, c(1, 2, 1, 3)), "balanced")
  expect_error(ls_scan_effects(d, src, c(1, 2, NA, 1)), "per scan")
  expect_error(ls_scan_effects(d, src, c(1, 2, Inf, 1)), "per scan")
  expect_error(ls_scan_effects(d, src, matrix(pass)), "per scan")
  expect_error(ls_scan_effects(d, src, as.list(pass)), "per scan")
  expect_error(ls_scan_effects(d, src, rep(1, 4)), "at least two")
  expect_error(ls_scan_effects(d, c("A","A"," "," "), pass), "per scan")
  expect_error(ls_scan_effects(d, stats::setNames(src, rev(d$scores$sample_id)), pass), "scores order")
  d$scores$unit_id <- rev(d$scores$unit_id)
  expect_error(ls_scan_effects(d, src, pass), "unchanged")
  d <- ls_discover(ls_simulate_scans()[2:9])
  expect_error(ls_scan_effects(d, src, pass), "scan")
  expect_error(ls_plot_effects(list()), "ls_scan_effects")
})

test_that("shares are invariant under extreme rescaling", {
  run <- function(value) {
    d <- effect_input(lapply(1:4, function(i) value * i * (1:8)))
    ls_scan_effects(d, c(1,1,2,2), c(1,2,1,2))
  }
  expect_equal(run(1e160)$shares, run(1e-160)$shares)
  only <- effect_input(lapply(c(1,1,1,1,3,3), function(i) i * (1:8)))
  effect <- ls_scan_effects(only, rep(1:3,each=2), rep(1:2,3))
  expect_true(all(is.na(effect$omissions[3,3:5])))
})
