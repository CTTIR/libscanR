#' Compare candidate reference lines across discovered clusters
#'
#' Probe a preselected list of lines after [ls_discover()]. No shifts are
#' fitted. A usable target is evaluated even if no ranked discovery region
#' is nearby. Neither a nearby region nor a positive contrast identifies
#' an element. The same acquisitions contributed to discovery and to these
#' descriptive comparisons, so differences are not independent validation.
#'
#' For the nearest recorded channel j and half-width h, the signal spans
#' offsets -h to h. The two flanks use offsets 2h+1 through 3h+1 on either
#' side. Thus h = 1 averages channels -1, 0, 1 and uses flanks -4, -3 and
#' 3, 4, skipping offsets -2 and 2. Connect the two flank means by a straight
#' line at their actual mean wavelengths. Subtract its value at the mean
#' signal wavelength from the signal mean. This gives a signed contrast in
#' input intensity units even on an irregular grid. Multiple shots within
#' one acquisition are averaged first.
#'
#' @param x The [ls_dataset()] used for discovery.
#' @param discovery A matching result from [ls_discover()].
#' @param lines A nonempty reference table, for example from [ls_element_db()].
#'   Supply `element` and positive `wavelength_nm`. Optional `observed_nm`
#'   specifies independently mapped instrument wavelengths. Missing values
#'   use the nominal wavelength. Optional `ionization` gives positive integer
#'   stages. Ensure that reference medium and instrument coordinates agree.
#'   No air-to-vacuum conversion is applied.
#' @param elements Optional character vector of target labels present in
#'   `lines`. Other supplied lines still count when checking ambiguity.
#' @param half_width Nonnegative integer signal half-width in channels.
#' @param max_gap_nm Largest allowed spacing anywhere across both flanks
#'   and the signal. By default five times the median grid step.
#' @param tolerance_nm Nonnegative maximum distance in nm from a target to
#'   its recorded channel and, separately, to a discovery region.
#' @param probe A result from `ls_probe_elements()`.
#' @return A list with the following components.
#'   * `lines` reports one row per selected target. `line_id` is the input
#'     row number. `observed_nm` is the effective target. `channel_error_nm`
#'     is recorded minus target wavelength. Channel ties choose the lower
#'     wavelength. `region_rank` and `region_distance_nm` describe the nearest
#'     ranked region even when distant. Region ties choose the higher rank.
#'     `region_hit` requires `status == "ok"` and at least one region within
#'     tolerance. `adjacent` marks another supplied target within tolerance.
#'     `flank_overlap` flags a supplied target centre on a background
#'     channel, even if its own full window is unavailable.
#'     `ambiguous` includes this flag and also flags a channel tie, overlapping signal windows,
#'     multiple nearby regions, or a region near multiple supplied targets.
#'   * `values` gives each supported line's signed contrast in each included
#'     acquisition. Unsupported lines appear only in `lines` with a reason.
#'   * `summary` gives counts, medians, quartiles and interquartile ranges
#'     per line and cluster. Each acquisition counts once regardless of
#'     clustering unit. Repeated acquisitions need not be independent.
#'   * `discovery_key` is a fingerprint of the fitted data and
#'     representation for alignment checks in [ls_heatmap_data()].
#'   * `probe_key` links the reference lines, settings, values and summaries.
#'     Row reordering is allowed. Refit after editing a reference or setting.
#'   * `settings` records the width, gap threshold and tolerance used.
#'
#'   `ls_plot_elements()` returns a ggplot showing medians and quartiles.
#' @examples
#' x <- ls_simulate_scans()
#' groups <- ls_discover(x)
#' targets <- data.frame(element = c("Fictional A", "Fictional B"),
#'                       wavelength_nm = c(412, 414))
#' probe <- ls_probe_elements(x, groups, targets)
#' probe$lines
#' ls_plot_elements(probe)
#' @export
ls_probe_elements <- function(x, discovery, lines, elements = NULL,
                              half_width = 1L, max_gap_nm = NULL,
                              tolerance_nm = 0.15) {
  rows <- .ls_check_discovery(x, discovery)
  wl <- x$wavelength
  .check_number(half_width, "half_width", min = 0, max = length(wl), integer = TRUE)
  .check_number(tolerance_nm, "tolerance_nm", min = 0)
  if (is.null(max_gap_nm)) max_gap_nm <- 5 * stats::median(diff(wl))
  .check_number(max_gap_nm, "max_gap_nm", min = .Machine$double.eps)
  info <- .probe_targets(lines, elements)
  info <- .probe_support(info, wl, discovery$regions$wavelength_nm,
                         half_width, max_gap_nm, tolerance_nm)
  if (!is.null(elements)) info <- info[info$element %in% elements, ]
  supported <- info[info$status == "ok", ]
  cluster <- discovery$assignments$cluster
  by_group <- split(seq_along(rows), cluster, drop = TRUE)
  offsets <- seq.int(2 * half_width + 1, 3 * half_width + 1)
  contrasts <- vapply(supported$channel, function(j) {
    left <- j - offsets
    right <- j + offsets
    centre <- seq.int(j - half_width, j + half_width)
    origin <- mean(wl[left])
    weight <- (mean(wl[centre]) - origin) / (mean(wl[right]) - origin)
    level <- function(k) rowMeans(x$intensity_matrix[rows, k, drop = FALSE])
    level(centre) - ((1 - weight) * level(left) + weight * level(right))
  }, numeric(length(rows)))
  if (any(!is.finite(contrasts))) {
    cli::cli_abort("Non-finite local contrast. Check intensity scale and grid spacing.")
  }
  dim(contrasts) <- c(length(rows), nrow(supported))
  ids <- c("line_id", "element", "ionization", "wavelength_nm", "observed_nm")
  repeat_rows <- function(n) supported[rep(seq_len(nrow(supported)), each = n), ids]
  values <- tibble::add_column(repeat_rows(length(rows)),
    sample_id = rep(x$sample_info$sample_id[rows], nrow(supported)),
    cluster = rep(cluster, nrow(supported)), contrast = as.vector(contrasts))
  quartiles <- vapply(seq_len(nrow(supported)), function(i) {
    as.vector(vapply(by_group, function(g) {
      stats::quantile(contrasts[g, i], c(.25, .5, .75), names = FALSE)
    }, numeric(3)))
  }, numeric(3L * length(by_group)))
  dim(quartiles) <- c(3L, length(by_group) * nrow(supported))
  first <- vapply(by_group, function(g) g[1], integer(1))
  summary <- tibble::add_column(repeat_rows(length(by_group)),
    cluster = rep(cluster[first], nrow(supported)),
    n = rep(unname(lengths(by_group)), nrow(supported)),
    q25 = quartiles[1, ], median = quartiles[2, ], q75 = quartiles[3, ],
    iqr = quartiles[3, ] - quartiles[1, ])
  out <- list(lines = info, values = values, summary = summary,
       discovery_key = .heatmap_key(discovery),
       settings = list(half_width = half_width, max_gap_nm = max_gap_nm,
                       tolerance_nm = tolerance_nm))
  out$probe_key <- .probe_key(out)
  out
}

.probe_key <- function(p) {
  ordered <- function(tbl, secondary) {
    idx <- order(tbl$line_id, secondary, method = "radix")
    lapply(tbl, function(v) v[idx])
  }
  digest::digest(list(p$discovery_key, p$settings,
                      ordered(p$lines, p$lines$line_id),
                      ordered(p$values, p$values$sample_id),
                      ordered(p$summary, as.character(p$summary$cluster))),
                 algo = "xxhash64", serializeVersion = 2L)
}

.check_probe_key <- function(p) {
  if (is.null(p$probe_key) || !identical(p$probe_key, .probe_key(p))) {
    cli::cli_abort("Probe lines, values, summaries and settings must be consistent. Refit the probe.")
  }
}

.probe_targets <- function(lines, elements) {
  if (!is.data.frame(lines) || !nrow(lines) || anyDuplicated(names(lines)) ||
      !all(c("element", "wavelength_nm") %in% names(lines))) {
    cli::cli_abort("Supply a nonempty reference table with element and wavelength_nm.")
  }
  label <- lines$element
  if (!(is.character(label) || is.factor(label)) || !is.null(dim(label)) ||
      anyNA(label) || any(!nzchar(trimws(as.character(label))))) {
    cli::cli_abort("Each element must have a nonempty text label.")
  }
  if (!is.null(elements) && (!is.character(elements) || !is.null(dim(elements)) ||
      !length(elements) || anyNA(elements) || any(!elements %in% label))) {
    cli::cli_abort("Select one or more elements present in the reference table.")
  }
  .check_numeric_vector(lines$wavelength_nm, "wavelength_nm")
  if (any(lines$wavelength_nm <= 0)) cli::cli_abort("wavelength_nm must be positive.")
  optional <- function(key) {
    v <- lines[[key]]
    if (is.null(v) || (is.logical(v) && is.null(dim(v)) && all(is.na(v)))) {
      return(rep(NA_real_, nrow(lines)))
    }
    if (!is.numeric(v) || is.complex(v) || !is.null(dim(v)) || any(is.nan(v)) ||
        any(!is.na(v) & (!is.finite(v) | v <= 0))) {
      cli::cli_abort("{.arg {key}} must contain positive finite numbers or NA.")
    }
    v
  }
  target <- optional("observed_nm")
  target[is.na(target)] <- lines$wavelength_nm[is.na(target)]
  stage <- optional("ionization")
  if (any(stage != trunc(stage), na.rm = TRUE)) {
    cli::cli_abort("Non-missing ionization stages must be whole numbers.")
  }
  info <- tibble::tibble(line_id = seq_len(nrow(lines)), element = as.character(label),
    ionization = stage, wavelength_nm = lines$wavelength_nm, observed_nm = target)
  for (key in intersect(c("source", "wavelength_medium"), names(lines))) {
    info[[key]] <- lines[[key]]
  }
  info
}

.probe_support <- function(info, wl, regions, h, gap, tolerance) {
  target <- info$observed_nm
  lower <- findInterval(target, wl)
  upper <- pmin(lower + 1L, length(wl))
  lower <- pmax(lower, 1L)
  slack <- 8 * .Machine$double.eps * target
  d <- abs(wl[lower] - target) - abs(wl[upper] - target)
  tie <- lower != upper & abs(d) <= slack
  j <- ifelse(d > slack, upper, lower)
  info$channel <- j
  info$channel_nm <- wl[j]
  info$channel_error_nm <- wl[j] - target
  info$channel_tie <- tie
  status <- rep("ok", length(j))
  radius <- 3 * h + 1
  complete <- j > radius & j <= length(wl) - radius
  gaps <- cumsum(c(FALSE, diff(wl) > gap + 8 * .Machine$double.eps * wl[-1]))
  centre <- j[complete]
  crosses <- gaps[centre + radius] != gaps[centre - radius]
  status[which(complete)[crosses]] <- "wavelength_gap"
  status[!complete] <- "incomplete_window"
  status[abs(info$channel_error_nm) > tolerance + slack] <- "no_channel_in_tolerance"
  status[target < min(wl) | target > max(wl)] <- "outside_range"
  info$status <- status

  # Consider all supplied targets before filtering to the requested labels.
  sorted <- sort(target)
  neighbours <- findInterval(target + tolerance + slack, sorted) -
    findInterval(target - tolerance - slack, sorted, left.open = TRUE)
  info$adjacent <- neighbours > 1L
  # A second centre on a background channel can invert the signed signal.
  # Count supplied centres before subsetting to the requested element.
  centres <- sort(j[status %in% c("ok", "incomplete_window", "wavelength_gap")])
  overlaps <- findInterval(j + 2 * h, centres) - findInterval(j - 2 * h - 1, centres)
  info$overlap <- status == "ok" & overlaps > 1L
  occupied <- function(a, b) findInterval(b, centres) > findInterval(a - 1, centres)
  info$flank_overlap <- status == "ok" &
    (occupied(j - radius, j - 2 * h - 1) | occupied(j + 2 * h + 1, j + radius))
  rank <- rep(NA_integer_, length(j))
  best <- rep(Inf, length(j))
  hits <- integer(length(j))
  shared <- rep(FALSE, length(j))
  for (r in seq_along(regions)) {
    distance <- abs(regions[r] - target)
    nearer <- distance + slack < best
    best[nearer] <- distance[nearer]
    rank[nearer] <- r
    nearby <- distance <= tolerance + slack
    hits <- hits + nearby
    if (sum(nearby) > 1L) shared[nearby] <- TRUE
  }
  info$region_rank <- rank
  info$region_nm <- regions[rank]
  info$region_distance_nm <- abs(info$region_nm - target)
  info$n_regions <- hits
  info$region_hit <- status == "ok" & hits > 0L
  info$shared_region <- shared
  info$ambiguous <- info$adjacent | tie | info$overlap | info$flank_overlap | hits > 1L | shared
  info
}

#' @rdname ls_probe_elements
#' @export
ls_plot_elements <- function(probe) {
  d <- probe$summary
  lines <- probe$lines
  if (!is.data.frame(d) || !nrow(d) || !is.data.frame(lines) ||
      !all(c("line_id", "cluster", "q25", "median", "q75") %in% names(d)) ||
      !all(c("line_id", "element", "observed_nm", "ambiguous", "status") %in% names(lines))) {
    cli::cli_abort("Supply a probe with at least one supported line.")
  }
  idx <- match(d$line_id, lines$line_id)
  if (anyNA(idx) || anyDuplicated(lines$line_id) || any(lines$status[idx] != "ok") ||
      anyDuplicated(d[c("line_id", "cluster")]) || anyNA(d$cluster) ||
      any(!is.finite(c(d$q25, d$median, d$q75))) ||
      any(d$q25 > d$median | d$median > d$q75)) {
    cli::cli_abort("Probe line labels and cluster summaries must be consistent.")
  }
  .check_probe_key(probe)
  label <- paste(lines$element, format(lines$observed_nm, trim = TRUE, digits = 8), "nm")
  label <- paste0(label, ifelse(lines$ambiguous, " *", ""))
  if (anyDuplicated(label)) label <- paste0(label, " [", lines$line_id, "]")
  d$target <- factor(label[idx], levels = rev(unique(label[idx])))
  d$cluster <- factor(d$cluster)
  notes <- "Medians and interquartile ranges by cluster. Candidate lines only."
  if (any(lines$ambiguous[idx])) notes <- paste(notes, "\n* Ambiguous match or overlapping windows.")
  ggplot2::ggplot(d, ggplot2::aes(x = .data$target, y = .data$median,
                                  colour = .data$cluster)) +
    ggplot2::geom_hline(yintercept = 0, colour = "#8097A1", linetype = 2) +
    ggplot2::geom_pointrange(ggplot2::aes(ymin = .data$q25, ymax = .data$q75),
      position = ggplot2::position_dodge(width = .68), linewidth = .8) +
    ggplot2::coord_flip() +
    .libs_discrete_colour(nlevels(d$cluster), name = "Cluster") +
    ggplot2::labs(x = NULL, y = "Signed local contrast", caption = notes) +
    theme_libs(11) + ggplot2::theme(legend.position = "bottom")
}
