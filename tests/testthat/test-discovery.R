test_that("discovery is independent of annotations and ignores excluded observations", {
  x <- ls_simulate_scans()
  d <- ls_discover(x, unit = "scan")
  expect_equal(nrow(d$scores), 18)
  expect_equal(nrow(d$assignments), 216)
  expect_true(all(d$scores$n == 12))
  expect_identical(d$assignments$sample_id, x$sample_info$sample_id[x$sample_info$included])
  expect_equal(d$regions$wavelength_nm[1:2], c(412, 414), tolerance = .001)
  expect_true(all(diff(sort(d$regions$wavelength_nm)) >= .3 - 1e-10))
  expect_false(any(names(d$assignments) %in% c("level", "pass", "truth")))
  expect_equal(d$k, 3)
  expect_gt(max(d$diagnostics$silhouette), .6)
  x$sample_info$level <- rev(x$sample_info$level)
  x$sample_info$truth <- NULL
  x$sample_info$element <- "unused"
  expect_identical(ls_discover(x, unit = "scan"), d)
  x$spectra[[1]]$intensity[,] <- 1e8
  x$intensity_matrix[1, ] <- 1e8
  expect_identical(ls_discover(x, unit = "scan"), d)
  for (type in c("scores", "regions", "spectra", "silhouette")) {
    expect_silent(ggplot2::ggplot_build(ls_plot_discovery(d, type)))
  }
  expect_error(ls_plot_discovery(list()), "Supply")
})

test_that("full angular distances and raw PCA are independently recoverable", {
  x <- ls_simulate_scans()[c(2, 4, 17, 47, 49, 51, 101, 106, 107)]
  z <- x$intensity_matrix
  raw <- ls_discover(x, mode = "raw")
  expect_equal(as.numeric(raw$distances), as.numeric(stats::dist(z)))
  pc <- stats::prcomp(z)
  expect_equal(raw$variance_explained, unname((pc$sdev^2/sum(pc$sdev^2))[1:2]))
  expect_equal(abs(raw$scores$PC1), unname(abs(pc$x[, 1])))
  expect_equal(sum(raw$channels$variance_share), 1)
  group <- raw$scores$cluster
  within <- sum((z - raw$centres[as.integer(group), ])^2)
  expect_equal(sum(raw$channels$importance), 1 - within / sum(scale(z, scale = FALSE)^2))
  pair <- as.matrix(stats::dist(z))
  silhouette <- vapply(seq_len(nrow(z)), function(i) {
    own <- group == group[i]
    if (sum(own) == 1) return(0)
    a <- mean(pair[i, setdiff(which(own), i)])
    b <- min(tapply(pair[i, !own], droplevels(group[!own]), mean))
    (b - a) / max(a, b)
  }, numeric(1))
  expect_equal(raw$scores$silhouette, silhouette)
  shape <- ls_discover(x)
  a <- z[1, ] - median(z[1, ])
  b <- z[2, ] - median(z[2, ])
  expect_equal(as.numeric(shape$distances)[1],
               acos(sum(a*b)/sqrt(sum(a*a)*sum(b*b))))
  y <- ls_dataset(lapply(seq_len(nrow(z)), function(i) {
    ls_spectrum(x$wavelength, i * z[i, ] + 4*i)
  }))
  expect_equal(as.numeric(ls_discover(y)$distances), as.numeric(shape$distances))
  expect_false(isTRUE(all.equal(as.numeric(ls_discover(y,mode="raw")$distances),
                                as.numeric(raw$distances))))
})

test_that("repeated units, degenerate geometries and stale assignments are explicit", {
  x <- ls_dataset(lapply(c(1,1,1,2,2,2),function(i) ls_spectrum(1:5, i*(1:5))))
  expect_error(ls_discover(x), "variation")
  d <- ls_discover(x, mode = "raw")
  expect_equal(d$diagnostics$k, 2)
  expect_equal(d$diagnostics$silhouette, 1)
  expect_equal(d$variance_explained, c(1,0))
  expect_error(ls_discover(x, k = 3, mode = "raw"), "distinct")
  expect_error(ls_discover(x, k = 6), "smaller")
  expect_error(ls_discover(x, k = 1.5), "integer")
  expect_error(ls_discover(x, unit = "scan"), "series")
  x$sample_info$included <- FALSE
  expect_error(ls_discover(x), "included")
  x$sample_info$included <- NA
  expect_error(ls_discover(x), "logical")
  constant <- ls_dataset(lapply(1:4, function(i) ls_spectrum(1:5, rep(i,5))))
  expect_error(ls_discover(constant), "Constant")
  expect_equal(ls_discover(constant, mode="raw", k=2)$k, 2)
  x <- ls_simulate_scans()
  d <- ls_discover(x,unit="scan")
  expect_error(.ls_check_discovery(x[2:234],d), "changed")
  x$sample_info$included[2] <- FALSE
  expect_error(.ls_check_discovery(x,d), "changed")
  d$assignments$cluster[1] <- NA
  expect_error(.ls_check_discovery(x,d), "unchanged")
})

test_that("channel maxima and spectra respect detector gaps", {
  x <- ls_dataset(lapply(c(1,1,2,2), function(i) {
    ls_spectrum(c(390:393, 457:460), i*c(1,2,3,7,5,4,3,1))
  }))
  d <- ls_discover(x, k = 2, mode = "raw")
  expect_equal(d$regions$wavelength_nm, c(393, 457))
  expect_equal(length(unique(ls_plot_discovery(d, "spectra")$data$segment)), 2)
})
