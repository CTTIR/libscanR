#' Fit and reuse a local spectral reference profile
#'
#' For each centre, remove a local polynomial by least squares on the
#' recorded wavelengths. Concatenate the residuals and take the difference
#' of their means in two disjoint sets of acquisitions as the template T.
#' For residual vector X, the signed amplitude is 100 times the dot product
#' of X and T divided by the squared length of T. Thus the mean difference
#' between fitting groups is 100 by construction. The background mean need
#' not be zero. Net scores subtract the fitted background mean.
#'
#' Use independent acquisitions to assess transfer. Check that the selected
#' centres, grid, instrument response and references are appropriate.
#' Scores reflect amplitude on a chosen scale. They cannot establish
#' chemical identity, concentration, specificity or a detection limit.
#' Acquisitions receive equal weight. Repeated positions are technical
#' observations. Choose reference IDs before inspecting the test scores.
#'
#' @param x A [ls_dataset()] of single-shot acquisitions.
#' @param reference,background Non-empty character vectors of unique sample
#'   IDs in `x`. Excluded acquisitions cannot contribute to fitting.
#' @param centres Distinct channel wavelengths in nm, exactly on the grid.
#' @param half_width Number of channels on either side of each centre.
#'   The resulting windows must be complete and disjoint.
#' @param degree Degree of local polynomial, 0 to 2. At least one residual
#'   degree of freedom must remain in each window.
#' @param max_gap_nm Optional maximum adjacent channel spacing inside any
#'   window in nm. By default no spacing threshold is imposed.
#' @param profile A result from `ls_fit_profile()`.
#' @return `ls_fit_profile()` returns a list containing a template table,
#'   fitting IDs, baseline settings, spectral contract and background score.
#'   `ls_score_profile()` returns a tibble with the sample ID, raw projection
#'   (`score`), background-centred projection (`net`), and cosine similarity
#'   of X and T (`NA` for negligible residuals). All rows are returned,
#'   including flagged acquisitions, in input order. The wavelength axis
#'   and preprocessing history must match the fitting data.
#'   `ls_plot_profile()` returns a ggplot of the profile in intensity units.
#' @examples
#' x <- ls_simulate_scans()
#' m <- x$sample_info
#' train <- m$included & m$series == "Run A"
#' fit <- ls_fit_profile(x, m$sample_id[train & m$level == "Strong"],
#'                       m$sample_id[train & m$level == "Blank"], c(412, 414))
#' ls_plot_profile(fit)
#' head(ls_score_profile(x[m$series == "Run B"], fit))
#' @export
ls_fit_profile <- function(x, reference, background, centres,
                           half_width = 6L, degree = 1L, max_gap_nm = NULL) {
  contract <- .spectral_feature_contract(x)
  ids <- x$sample_info$sample_id
  if ("included" %in% names(x$sample_info)) {
    keep <- x$sample_info$included
    if (!is.logical(keep) || anyNA(keep) || !is.null(dim(keep))) {
      cli::cli_abort("Expected one logical inclusion flag per acquisition.")
    }
    ids <- ids[keep]
  }
  valid <- function(g) is.character(g) && is.null(dim(g)) && length(g) > 0L &&
    !anyNA(g) && !anyDuplicated(g) && all(g %in% ids)
  if (!valid(reference) || !valid(background) || length(intersect(reference, background))) {
    cli::cli_abort("Use two disjoint sets of unique, included sample IDs.")
  }
  plan <- .profile_plan(x$wavelength, centres, half_width, degree, max_gap_nm)
  y <- .profile_residuals(x, plan)
  ref <- match(reference, x$sample_info$sample_id)
  bg <- match(background, x$sample_info$sample_id)
  origin <- colMeans(y$values[bg, , drop = FALSE])
  template <- colMeans(y$values[ref, , drop = FALSE]) - origin
  scale <- sum(template^2)
  if (!is.finite(scale) || sqrt(scale) <= max(y$tol[c(ref, bg)])) {
    cli::cli_abort("No numerically stable reference difference remains after baseline removal.")
  }
  recipe <- list(reference = reference, background = background,
       centres = centres, half_width = half_width, degree = degree, max_gap_nm = max_gap_nm,
       template = tibble::tibble(centre = rep(centres, each = 2L * half_width + 1L),
         wavelength_nm = x$wavelength[unlist(plan$index)], value = unname(template)),
       background_score = 100 * sum(origin * template) / scale)
  .check_number(recipe$background_score, "background_score")
  contract$recipe <- recipe
  c(list(contract = contract), recipe)
}

.profile_plan <- function(wl, centres, half_width, degree, max_gap_nm) {
  .check_numeric_vector(centres, "centres")
  .check_number(half_width, "half_width", min = 1, max = length(wl), integer = TRUE)
  .check_number(degree, "degree", min = 0, max = 2, integer = TRUE)
  if (!is.null(max_gap_nm)) .check_number(max_gap_nm, "max_gap_nm", min = .Machine$double.eps)
  j <- match(centres, wl)
  if (anyNA(j) || any(j <= half_width | j > length(wl) - half_width) ||
      any(diff(sort(j)) <= 2 * half_width) || 2 * half_width <= degree) {
    cli::cli_abort("Use exact channels with complete, disjoint windows and residual degrees of freedom.")
  }
  index <- lapply(j, function(i) i + seq.int(-half_width, half_width))
  basis <- lapply(index, function(k) {
    w <- wl[k]
    if (!is.null(max_gap_nm) && any(diff(w) > max_gap_nm + 4 * .Machine$double.eps * max(abs(w)))) {
      cli::cli_abort("A profile window crosses a gap larger than {.arg max_gap_nm}.")
    }
    w <- (w - mean(w)) / diff(range(w))
    fit <- qr(outer(w, 0:degree, "^"))
    if (fit$rank <= degree) cli::cli_abort("Ill-conditioned profile wavelength grid.")
    qr.Q(fit)
  })
  list(index = index, basis = basis)
}

.profile_residuals <- function(x, plan) {
  if (any(vapply(x$spectra, function(s) s$n_shots != 1L, logical(1)))) {
    cli::cli_abort("Use single-shot acquisitions for profile analysis.")
  }
  y <- x$intensity_matrix[, unlist(plan$index), drop = FALSE]
  tol <- 64 * .Machine$double.eps * sqrt(rowSums(y^2))
  parts <- Map(function(k, q) {
    z <- x$intensity_matrix[, k, drop = FALSE]
    z - tcrossprod(z %*% q, q)
  }, plan$index, plan$basis)
  list(values = do.call(cbind, parts), tol = tol)
}

.validate_profile <- function(profile) {
  if (!is.list(profile) || is.data.frame(profile) || anyDuplicated(names(profile)) ||
      !is.list(profile$contract) || is.null(profile$contract$recipe) ||
      !identical(profile$contract$recipe, profile[names(profile) != "contract"])) {
    cli::cli_abort("The fitted template or settings have changed. Refit with {.fn ls_fit_profile}.")
  }
  tpl <- profile$template
  if (!is.data.frame(tpl) || !is.numeric(tpl$value) || is.complex(tpl$value) ||
      !is.null(dim(tpl$value)) || any(!is.finite(tpl$value)) ||
      !is.finite(sum(tpl$value^2)) || sum(tpl$value^2) <= 0) {
    cli::cli_abort("Supply a finite, non-zero fitted template from {.fn ls_fit_profile}.")
  }
  .check_number(profile$background_score, "background_score")
  wl <- profile$contract$wavelength
  .check_wavelength(wl)
  plan <- .profile_plan(wl, profile$centres, profile$half_width,
                        profile$degree, profile$max_gap_nm)
  if (!identical(tpl$wavelength_nm, wl[unlist(plan$index)]) ||
      !identical(tpl$centre, rep(profile$centres, each = 2L * profile$half_width + 1L))) {
    cli::cli_abort("Profile channels have changed. Refit the template.")
  }
  plan
}

#' @rdname ls_fit_profile
#' @export
ls_score_profile <- function(x, profile) {
  plan <- .validate_profile(profile)
  .assert_spectral_contract(profile$contract, x)
  y <- .profile_residuals(x, plan)
  t <- profile$template$value
  dot <- drop(y$values %*% t)
  size <- sqrt(rowSums(y$values^2))
  score <- 100 * dot / sum(t^2)
  if (any(!is.finite(c(score, size, score - profile$background_score)))) {
    cli::cli_abort("Non-finite profile result. Check the intensity scale.")
  }
  cosine <- ifelse(size <= y$tol, NA_real_, dot / size / sqrt(sum(t^2)))
  tibble::tibble(sample_id = x$sample_info$sample_id, score = unname(score),
                 net = unname(score - profile$background_score),
                 cosine = pmin(1, pmax(-1, cosine)))
}

#' @rdname ls_fit_profile
#' @export
ls_plot_profile <- function(profile) {
  .validate_profile(profile)
  tab <- profile$template
  tab$window <- factor(paste(tab$centre, "nm"), levels = paste(profile$centres, "nm"))
  ggplot2::ggplot(tab, ggplot2::aes(.data$wavelength_nm, .data$value)) +
    ggplot2::geom_hline(yintercept = 0, colour = "#93A3B4", linetype = 2) +
    ggplot2::geom_segment(ggplot2::aes(xend = .data$wavelength_nm, yend = 0),
                          linewidth = 0.9, colour = "#9FCBC5") +
    ggplot2::geom_line(linewidth = 0.7, colour = "#154765") +
    ggplot2::geom_point(size = 2, colour = "#006E69") +
    ggplot2::facet_wrap(~window, scales = "free_x") +
    ggplot2::labs(x = "Wavelength (nm)", y = "Reference minus background",
                  subtitle = sprintf("Local polynomial degree %d   |   %d reference and %d background readings",
                                     profile$degree, length(profile$reference), length(profile$background))) +
    theme_libs(11)
}
