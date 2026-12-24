#' Convert a Local NIST ASD Line Export
#'
#' Converts a user-downloaded UTF-8 CSV into a reference for [ls_element_db()].
#' The original file is left intact. No data are downloaded or bundled.
#' Request element and spectrum number, observed or Ritz wavelengths in nm
#' with a single medium, transition probabilities in inverse seconds, energies
#' in eV and upper statistical weights. See the README for the download settings.
#'
#' A supplied Ritz wavelength takes precedence over an observed one. Missing
#' optional values stay missing, bracketed upper energies are marked as estimated
#' and no persistence or vacuum wavelength is inferred. The reference keeps
#' source record numbers, the supplied attribution and any bibliographic codes.
#' Check licensing, line assignments and the measurement medium before use.
#'
#' @param input Local path to the original NIST ASD CSV.
#' @param output New local CSV path in an existing directory. Both this path
#'   and the adjacent file ending in `.provenance.json` must be unused.
#' @param retrieved_date Actual download date as a `Date` or `"YYYY-MM-DD"`.
#' @param source_url Actual HTTP or HTTPS query URL, retained only for provenance.
#' @param source_label Nonempty source attribution.
#' @return Invisibly, a list matching the JSON receipt, including `rows`,
#'   `input_sha256` and `output_sha256` for the exact file bytes.
#' @examples
#' # Fictional values for checking the file format.
#' input <- tempfile(fileext = ".csv")
#' output <- tempfile(fileext = ".csv")
#' writeLines(c("element,sp_num,ritz_wl_vac(nm),Aki(s^-1),Ei(eV),Ek(eV),g_k",
#'              "X,1,500.25,2e8,0,[3],4"), input)
#' receipt <- ls_import_nist(input, output, "2026-01-01",
#'                           "https://example.invalid/fixture", "Fictional example")
#' ls_element_db(path = output)
#' unlink(c(input, output, paste0(output, ".provenance.json")))
#' @export
ls_import_nist <- function(input, output, retrieved_date, source_url,
                           source_label = "NIST Atomic Spectra Database; https://doi.org/10.18434/T4W30F") {
  scalar <- function(x) is.character(x) && length(x) == 1L && !is.na(x) &&
    nzchar(trimws(x)) && !grepl("[\r\n]", x)
  if (inherits(retrieved_date, "Date")) retrieved_date <- as.character(retrieved_date)
  if (!scalar(retrieved_date) || !grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", retrieved_date) ||
      !isTRUE(as.character(as.Date(retrieved_date, "%Y-%m-%d")) == retrieved_date)) {
    cli::cli_abort("Supply a valid retrieval date in YYYY-MM-DD format.")
  }
  if (!scalar(source_url) ||
      !grepl("^https?://[^/[:space:]?#]+[^[:space:]]*$", source_url, ignore.case = TRUE)) {
    cli::cli_abort("Supply the actual HTTP or HTTPS query URL.")
  }
  if (!scalar(source_label)) cli::cli_abort("Supply a nonempty source label.")
  if (!scalar(input) || !utils::file_test("-f", input)) {
    cli::cli_abort("Input must name an existing local file.")
  }
  if (!scalar(output) || tolower(tools::file_ext(output)) != "csv" ||
      !dir.exists(dirname(output))) {
    cli::cli_abort("Output must be a CSV path in an existing directory.")
  }
  receipt <- paste0(output, ".provenance.json")
  .check_output_path(output)
  .check_output_path(receipt)
  if (any(file.exists(c(output, receipt)))) {
    cli::cli_abort("Output or provenance already exists. Choose a new path.")
  }
  raw <- readBin(input, what = "raw", n = file.size(input))
  if (length(raw) != file.size(input)) cli::cli_abort("Incomplete input file.")
  source <- paste0(source_label, "; retrieved ", retrieved_date)
  lines <- .nist_convert(raw, source)
  csv <- .nist_csv_bytes(lines)
  manifest <- list(
    schema_version = 1L, input_file = basename(input),
    input_sha256 = digest::digest(raw, algo = "sha256", serialize = FALSE),
    output_sha256 = digest::digest(csv, algo = "sha256", serialize = FALSE),
    source_url = source_url, source_label = source_label, retrieved_date = retrieved_date,
    rows = nrow(lines),
    selection = paste("All input rows; Ritz wavelength preferred, otherwise observed;",
                      "no inferred persistent designation or missing physical values")
  )
  json <- jsonlite::toJSON(manifest, auto_unbox = TRUE, pretty = TRUE)
  .nist_publish(c(output, receipt), list(csv, charToRaw(enc2utf8(paste0(json, "\n")))))
  invisible(manifest)
}

# Tokenise complete records before conversion. CSV auto-detection can repair
# duplicate names, pad short rows or silently lose quotes.
.nist_records <- function(bytes) {
  if (any(bytes == as.raw(0))) cli::cli_abort("Unexpected NUL byte in CSV.")
  text <- rawToChar(bytes)
  if (!validUTF8(text)) cli::cli_abort("Input CSV must be UTF-8.")
  Encoding(text) <- "UTF-8"
  text <- sub("^\ufeff", "", text)
  if (!endsWith(text, "\n") && !endsWith(text, "\r")) text <- paste0(text, "\n")
  # Accept doubled quotes, embedded line breaks and literal ="..." wrappers.
  pattern <- '\\G(?:"(?:[^"]++|"")*+"|="[^"\\r\\n]*"|[^,"\\r\\n]*+)(?:,|\\r\\n?|\\n)'
  positions <- gregexpr(pattern, text, perl = TRUE)
  if (sum(attr(positions[[1]], "match.length")) != nchar(text)) {
    cli::cli_abort("Malformed CSV quoting or truncated record.")
  }
  cells <- regmatches(text, positions)[[1]]
  width <- diff(c(0L, which(!endsWith(cells, ","))))
  record <- rep.int(seq_along(width), width)
  cells <- sub("(,|\r\n?|\n)\\z", "", cells, perl = TRUE)
  quoted <- startsWith(cells, '"')
  values <- cells[quoted]
  cells[quoted] <- gsub('""', '"', substring(values, 2, nchar(values) - 1L), fixed = TRUE)
  header <- cells[record == 1L]
  required <- c("element", "sp_num", "Aki(s^-1)", "Ei(eV)", "Ek(eV)", "g_k")
  if (anyDuplicated(header) || !all(required %in% header)) {
    cli::cli_abort("Expected unique NIST CSV headers including {.val {required}}.")
  }
  cells <- trimws(cells)
  wrapped <- startsWith(cells, '="') & endsWith(cells, '"')
  cells[wrapped] <- substring(cells[wrapped], 3, nchar(cells[wrapped]) - 1L)
  rows <- unique(record[nzchar(cells) & record != 1L])
  if (!length(rows)) cli::cli_abort("No transitions in the input.")
  bad <- rows[width[rows] != length(header)]
  if (length(bad)) cli::cli_abort("Row {bad[1]} has an unexpected column count.")
  matrix(cells[record %in% rows], nrow = length(rows), byrow = TRUE,
         dimnames = list(as.character(rows), header))
}

.nist_convert <- function(raw, source) {
  x <- .nist_records(raw)
  fields <- colnames(x)
  wave <- grep("^(ritz|obs)_wl_", fields, value = TRUE)
  if (!length(wave) || !all(grepl("^(ritz|obs)_wl_(air|vac)\\(nm\\)$", wave)) ||
      length(unique(grepl("_vac(", wave, fixed = TRUE))) != 1L) {
    cli::cli_abort("Use wavelengths in nm with one explicit medium, either air or vacuum.")
  }
  vacuum <- grepl("_vac(", wave[1], fixed = TRUE)
  rows <- as.integer(rownames(x))
  field <- function(key) if (key %in% fields) unname(x[, key]) else rep("", nrow(x))
  check <- function(bad, reason) {
    if (any(bad)) cli::cli_abort("Row {rows[which(bad)[1]]} has {reason}.")
  }
  number <- function(key) {
    v <- field(key)
    present <- nzchar(v)
    v <- sub("^\\[([^][]+)\\]$", "\\1", v)
    numeric_pattern <- "^[+-]?([0-9]+(\\.[0-9]*)?|\\.[0-9]+)([eE][+-]?[0-9]+)?$"
    check(present & !grepl(numeric_pattern, v), paste("an unsupported number in", key))
    v[!present] <- NA_character_
    out <- as.numeric(v)
    check(present & !is.finite(out), paste("a nonfinite value in", key))
    out
  }
  element <- field("element")
  ion <- number("sp_num")
  check(!grepl("^[A-Z][a-z]?$", element, perl = TRUE) | is.na(ion) |
          ion < 1 | ion != floor(ion) | ion > .Machine$integer.max, "an invalid element or ion")
  medium <- if (vacuum) "vac" else "air"
  ritz <- number(paste0("ritz_wl_", medium, "(nm)"))
  observed <- number(paste0("obs_wl_", medium, "(nm)"))
  wavelength <- ifelse(is.na(ritz), observed, ritz)
  check(is.na(wavelength), "neither a Ritz nor an observed wavelength")
  check((!is.na(ritz) & ritz <= 0) | (!is.na(observed) & observed <= 0),
        "a nonpositive wavelength")
  rate <- number("Aki(s^-1)")
  lower <- number("Ei(eV)")
  upper <- number("Ek(eV)")
  weight <- number("g_k")
  db <- data.frame(
    element = element, ionization = as.integer(ion), wavelength_nm = wavelength,
    aki = rate / 1e8, ei_ev = lower, ek_ev = upper, persistent = FALSE,
    wavelength_medium = if (vacuum) "vacuum" else "air",
    wavelength_kind = ifelse(is.na(ritz), "observed", "ritz"),
    wavelength_vacuum_nm = if (vacuum) wavelength else NA_real_,
    A_s = rate, g_upper = weight, energy_upper_ev = upper,
    energy_upper_estimated = startsWith(field("Ek(eV)"), "["),
    source = source, source_row = rows, transition_reference = field("tp_ref"),
    line_reference = field("line_ref"), accuracy_code = field("Acc"),
    transition_type = field("Type"), stringsAsFactors = FALSE
  )
  .validate_element_db(db)
}

.nist_csv_bytes <- function(db) {
  # Use a round-trip representation so the CSV does not round wavelengths.
  for (name in names(db)) {
    v <- db[[name]]
    if (is.double(v)) db[[name]] <- ifelse(is.na(v), "", sprintf("%.17g", v))
  }
  con <- rawConnection(raw(), "wb")
  on.exit(close(con))
  utils::write.csv(as.data.frame(db), con, row.names = FALSE, na = "")
  rawConnectionValue(con)
}

.nist_write <- function(stream, bytes) writeBin(bytes, stream)

.nist_publish <- function(paths, contents) {
  # Exclusive creation closes the gap between validation and opening a file.
  # Roll back only targets that were actually created by this call.
  created <- character()
  done <- FALSE
  on.exit(if (!done) unlink(created, expand = FALSE))
  for (i in seq_along(paths)) {
    con <- file(paths[i], open = "wxb")
    created <- c(created, paths[i])
    tryCatch(.nist_write(con, contents[[i]]), finally = close(con))
    if (file.size(paths[i]) != length(contents[[i]])) cli::cli_abort("Incomplete file write.")
  }
  done <- TRUE
}
