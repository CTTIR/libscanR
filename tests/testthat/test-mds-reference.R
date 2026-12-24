test_that("matched starts agree with independent ratio SMACOF fits", {
  skip_if_not_installed("smacof")
  x <- ls_simulate_scans(42)
  for (mode in c("raw", "shape")) {
    d <- ls_discover(x, unit = "scan", mode = mode)
    delta <- d$distances
    n <- attr(delta, "Size")
    expect_true(all(delta > 0))
    for (seed in c(42L, 73L, 101L)) {
      fit <- ls_embed(d, "mds", seed = seed)
      start <- withr::with_seed(seed, matrix(runif(2 * n, -0.5, 0.5), ncol = 2))
      ref <- smacof::mds(delta, type = "ratio", init = start, itmax = 4000, eps = 1e-8)
      expect_true(fit$diagnostics$converged)
      expect_equal(fit$diagnostics$iterations, ref$niter)
      expect_equal(fit$diagnostics$stress, ref$stress, tolerance = 1e-8)
      observed <- as.numeric(stats::dist(fit$scores[c("x", "y")]))
      target <- as.numeric(stats::dist(ref$conf)) * sqrt(mean(delta^2))
      expect_lt(max(abs(target - observed)) / max(delta), 1e-7)
    }
  }
})
