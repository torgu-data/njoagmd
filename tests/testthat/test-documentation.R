rd_db <- function() tryCatch(tools::Rd_db("njoagmd"), error = function(e) NULL)
rd_text <- function(rd) paste(utils::capture.output(tools::Rd2txt(rd)), collapse = " ")

test_that("every shipped dataset is documented", {
  db <- rd_db()
  skip_if(is.null(db) || length(db) == 0, "installed help database not available")
  expect_identical(setdiff(paste0(all_tables, ".Rd"), names(db)), character(0))
})

test_that("documented column counts match the data", {
  db <- rd_db()
  skip_if(is.null(db) || length(db) == 0, "installed help database not available")
  for (tbl in all_tables) {
    text <- rd_text(db[[paste0(tbl, ".Rd")]])
    found <- regmatches(text, regexpr("with [0-9]+ columns", text))
    expect_length(found, 1)
    expect_identical(as.integer(sub("with ([0-9]+) columns", "\\1", found)), ncol(md_data(tbl)),
                     label = tbl)
  }
})
