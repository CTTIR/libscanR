#' Simulate two series of repeated scans with known signal levels
#'
#' In each series three materials are scanned three times at positions 0 to
#' 12. Position 0 is retained as an excluded leading reading. Two fictional
#' peaks share a pass-dependent gain. Run B has a different baseline and
#' a narrow interference near the second peak. A few readings have a flat
#' lower tail in the first background window. Negative values are retained.
#' These synthetic traces illustrate measurement effects without assuming
#' any particular detector, element or concentration scale.
#'
#' @param seed Integer random seed. Use `NULL` to advance the current RNG.
#' @return A [ls_dataset()] of 234 single shots on a 410 to 416 nm grid.
#'   In `sample_info`, `truth` is the nominal first peak amplitude before
#'   gain and noise, `pass` is the visit within material, and `floor_added`
#'   and `interference_added` mark the deliberately perturbed acquisitions.
#' @examples
#' demo <- ls_simulate_scans()
#' with(demo$sample_info, table(series, level, included))
#' @export
ls_simulate_scans <- function(seed = 42) {
  restore <- .seed_scope(seed)
  on.exit(restore(), add = TRUE)
  wl <- (16400:16640) / 40
  shape <- function(mu, sigma) exp(-0.5 * ((wl - mu) / sigma)^2)
  pattern <- shape(412, 0.06) + 0.62 * shape(414, 0.08)
  extra <- shape(414.075, 0.029)
  idx <- seq_len(234L)
  scan <- ((idx - 1L) %/% 13L) %% 9L + 1L
  position <- (idx - 1L) %% 13L
  second <- idx > 117L
  level <- (scan - 1L) %/% 3L + 1L
  pass <- (scan - 1L) %% 3L + 1L
  truth <- ifelse(position == 0L, 0, c(0, 14, 40)[level])
  info <- tibble::tibble(
    sample_id = sprintf("demo_%03d", idx),
    series = ifelse(second, "Run B", "Run A"),
    scan = scan, position = position, included = position > 0L,
    level = c("Blank", "Check", "Strong")[level], pass = pass, truth = truth,
    floor_added = second & pass == 1L & position %in% 5:7,
    interference_added = second & position %in% 8:10
  )
  source <- list(kind = "explicit_synthetic_peaks",
                 description = "Fictional scan series with two target peaks and interference.")
  spectra <- lapply(idx, function(i) {
    gain <- c(1.20, 1, 0.84)[pass[i]] * (1 + 0.13 * sin(position[i] / 2))
    amplitude <- truth[i] * gain * stats::rnorm(1, 1, 0.06)
    drift <- 0.45 * scan[i] + 4 * second[i] + 1.5 * (wl - 413)
    y <- drift + amplitude * pattern + stats::rnorm(length(wl), sd = 1.2)
    if (info$interference_added[i]) y <- y + 18 * extra
    if (info$floor_added[i]) {
      flank <- wl >= 411.50 & wl <= 411.75
      y[flank] <- min(y[flank])
    }
    ls_spectrum(wl, y, metadata = list(sample_id = info$sample_id[i],
      material = "synthetic", simulated = TRUE, line_source = source, seed = seed))
  })
  ls_dataset(spectra, info)
}
