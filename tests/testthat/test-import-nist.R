# Synthetic parser fixtures, with no tabulated atomic transitions.
.nist_example <- function() {
  c("element,sp_num,obs_wl_vac(nm),ritz_wl_vac(nm),Aki(s^-1),Ei(eV),Ek(eV),g_k,tp_ref",
    'X,"=""1""","=""500""","=""500.25""","=""200000000""","=""0""","=""[3]""","=""4""",fictional-rate-source',
    "Y,2,600,,,1,5,,")
}

.nist_fixture <- function(input, output, date = "2026-01-01",
                          url = "https://example.invalid/fixture", label = "Fictional parser fixture") {
  ls_import_nist(input, output, date, url, label)
}

test_that("a local NIST-format file becomes a readable reference and hash receipt", {
  dir <- withr::local_tempdir()
  input <- file.path(dir, "download.csv")
  output <- file.path(dir, "lines.csv")
  bytes <- charToRaw(paste0("\ufeff", paste(.nist_example(), collapse = "\r\n")))
  writeBin(bytes, input)
  receipt <- .nist_fixture(input, output, as.Date("2026-01-01"))
  expect_identical(jsonlite::read_json(paste0(output, ".provenance.json"), simplifyVector = TRUE),
                   receipt)
  expect_identical(receipt$input_file, basename(input))
  expect_identical(receipt$source_url, "https://example.invalid/fixture")
  expect_equal(receipt$rows, 2)
  expect_identical(receipt$input_sha256, digest::digest(file = input, algo = "sha256"))
  expect_identical(receipt$output_sha256, digest::digest(file = output, algo = "sha256"))
  expect_identical(readBin(input, what = "raw", n = file.size(input)), bytes)
  x <- ls_element_db(path = output)
  expect_identical(x$element, c("X", "Y"))
  expect_equal(x$ionization, 1:2)
  expect_equal(x$wavelength_nm, c(500.25, 600))
  expect_equal(x$wavelength_vacuum_nm, x$wavelength_nm)
  expect_identical(x$wavelength_kind, c("ritz", "observed"))
  expect_identical(x$wavelength_medium, rep("vacuum", 2))
  expect_equal(x$aki, c(2, NA))
  expect_equal(x$A_s, c(2e8, NA))
  expect_equal(x$g_upper, c(4, NA))
  expect_equal(x$ek_ev, c(3, 5))
  expect_identical(x$energy_upper_estimated, c(TRUE, FALSE))
  expect_false(any(x$persistent))
  expect_identical(x$source[1], "Fictional parser fixture; retrieved 2026-01-01")
  expect_identical(x$transition_reference[1], "fictional-rate-source")
})

test_that("air-only lines, blank records, repeated rows and quoted codes are preserved", {
  dir <- withr::local_tempdir()
  input <- file.path(dir, "download.csv")
  output <- file.path(dir, "lines.csv")
  header <- "element,sp_num,obs_wl_air(nm),Aki(s^-1),Ei(eV),Ek(eV),g_k,tp_ref,line_ref,Acc,Type"
  row <- 'X,="1",="500.25",+2e8,.5,3.,,"text, ""quoted""","line\nbreak",A,fixture'
  writeLines(c(header, "", row, row), input)
  .nist_fixture(input, output)
  x <- ls_element_db(path = output)
  expect_equal(x$source_row, c(3, 4))
  expect_identical(x$wavelength_medium, rep("air", 2))
  expect_true(all(is.na(x$wavelength_vacuum_nm)))
  expect_identical(x$transition_reference[1], 'text, "quoted"')
  expect_identical(x$line_reference[1], "line\nbreak")
  expect_identical(x$accuracy_code[1], "A")
  expect_identical(x$transition_type[1], "fixture")
  expect_equal(x$ei_ev, c(.5, .5))
})

test_that("ambiguous numbers, units, identities and broken CSV never generate a reference", {
  dir <- withr::local_tempdir()
  input <- file.path(dir, "download.csv")
  output <- file.path(dir, "lines.csv")
  header <- .nist_example()[1]
  input_text <- paste(header, "X,1,500,500.25,200000000,0,[3],4,fictional", sep = "\n")
  change <- function(old, new) sub(old, new, input_text, fixed = TRUE)
  cases <- list(
    change("vac(nm)", "vac(A)"), change("obs_wl_vac", "obs_wl_air"),
    change("Ek(eV)", "Ek(cm-1)"), change("Aki(s^-1)", "Aki(1e8)"),
    change("tp_ref", "g_k"), change("500.25", "500+x"), change("500.25", "1e999"),
    change("[3]", "[3"), change("[3]", "[3]]"), change("[3]", "[[3]]"),
    change("500,500.25", ","), change("X,1,", "x,1,"), change("X,1,", "X,1.5,"),
    change("X,1,", "X,,"), change("X,1,", "X,0,"), change("500.25", "-4"),
    change("500,", "NaN,"), change(",4,", ",0,"), change("200000000", "-1"),
    change("[3]", "-3"), change("fictional", '"unterminated'), change("fictional", '"bad"x'),
    change("fictional", "extra,fictional"), change(",fictional", ""), header, ""
  )
  for (case in cases) {
    writeLines(case, input)
    expect_error(.nist_fixture(input, output))
  }
  for (bad in c(0, 255)) {
    writeBin(c(charToRaw(input_text), as.raw(bad)), input)
    expect_error(.nist_fixture(input, output), "NUL|UTF-8")
  }
  expect_identical(list.files(dir), "download.csv")
})

test_that("the importer requires actual provenance values and never overwrites either target", {
  dir <- withr::local_tempdir()
  input <- file.path(dir, "download.csv")
  output <- file.path(dir, "lines.csv")
  receipt <- paste0(output, ".provenance.json")
  writeLines(.nist_example(), input)
  expect_error(.nist_fixture(input, output, "2026-02-29"), "date")
  expect_error(.nist_fixture(input, output, "2026-01-01x"), "date")
  expect_error(.nist_fixture(input, output, url = "unknown"), "URL")
  expect_error(.nist_fixture(input, output, label = ""), "label")
  expect_error(.nist_fixture(input, input), "already exists")
  writeLines("keep", receipt)
  expect_error(.nist_fixture(input, output), "already exists")
  expect_false(file.exists(output))
  expect_identical(readLines(receipt), "keep")
  unlink(receipt)
  .nist_fixture(input, output)
  original <- tools::md5sum(c(input, output, receipt))
  expect_error(.nist_fixture(input, output), "already exists")
  expect_identical(tools::md5sum(names(original)), original)
  unlink(receipt)
  expect_error(.nist_fixture(input, output), "already exists")
  expect_false(file.exists(receipt))
})

test_that("receipt failure removes only the newly created pair and permits retry", {
  dir <- withr::local_tempdir()
  input <- file.path(dir, "download.csv")
  output <- file.path(dir, "lines.csv")
  writeLines(.nist_example(), input)
  n <- 0L
  local_mocked_bindings(.nist_write = function(stream, bytes) {
    n <<- n + 1L
    if (n == 2L) stop("receipt disk failure")
    writeBin(bytes, stream)
  })
  expect_error(.nist_fixture(input, output), "receipt disk failure")
  expect_identical(list.files(dir), "download.csv")
  expect_equal(.nist_fixture(input, output)$rows, 2L)
  expect_true(file.exists(paste0(output, ".provenance.json")))
})

test_that("dangling symbolic links occupying either target cannot create files elsewhere", {
  skip_on_os("windows")
  dir <- withr::local_tempdir()
  input <- file.path(dir, "download.csv")
  output <- file.path(dir, "lines.csv")
  writeLines(.nist_example(), input)
  missing <- file.path(dir, "missing")
  for (link in c(output, paste0(output, ".provenance.json"))) {
    expect_true(file.symlink(missing, link))
    expect_error(.nist_fixture(input, output), "symbolic link")
    expect_false(file.exists(missing))
    expect_identical(Sys.readlink(link), missing)
    unlink(link)
  }
})


test_that("a single F symbol and numeric-looking bibliographic codes retain their text", {
  dir <- withr::local_tempdir()
  input <- file.path(dir, "download.csv")
  output <- file.path(dir, "lines.csv")
  # F is an element symbol here. Every physical value is fictional.
  writeLines(c(paste0(.nist_example()[1], ",line_ref,Acc,Type"),
               "F,1,500,500.25,2e8,0,[3],4,00123,0007,F,01"), input)
  .nist_fixture(input, output)
  x <- ls_element_db(path = output)
  expect_identical(x$element, "F")
  expect_identical(x$transition_reference, "00123")
  expect_identical(x$line_reference, "0007")
  expect_identical(x$accuracy_code, "F")
  expect_identical(x$transition_type, "01")
})

test_that("a receipt created during publication is neither replaced nor removed", {
  skip_on_os("windows")
  dir <- withr::local_tempdir()
  input <- file.path(dir, "download.csv")
  output <- file.path(dir, "lines.csv")
  receipt <- paste0(output, ".provenance.json")
  writeLines(.nist_example(), input)
  local_mocked_bindings(.nist_write = function(stream, bytes) {
    if (!file.exists(receipt)) writeLines("another writer", receipt)
    writeBin(bytes, stream)
  })
  expect_error(suppressWarnings(.nist_fixture(input, output)))
  expect_false(file.exists(output))
  expect_identical(readLines(receipt), "another writer")
})
