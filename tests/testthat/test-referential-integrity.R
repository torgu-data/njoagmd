test_that("discipline$source_row is a complete, unique key into the raw table", {
  d <- md_data("discipline")
  expect_false(anyNA(d$source_row))
  expect_identical(anyDuplicated(d$source_row), 0L)
  expect_true(all(d$source_row %in% md_data("major_discipline_raw")$source_row))
})

test_that("every agency-year is in njlea", {
  d <- md_data("discipline")
  expect_false(anyNA(d$agency_id))
  expect_silent(njlea::check_agency_years(d$agency_id, d$year))
})

test_that("rows are only merged, never dropped", {
  d <- md_data("discipline")
  raw <- md_data("major_discipline_raw")
  # Every raw row not in discipline belongs to a merged group: same year, agency spelling and
  # name as a kept row just before it.
  missing <- setdiff(raw$source_row, d$source_row)
  key <- function(r) paste(r$Year, r$County, r$Agency, r$`First Name`, r$`Last Name`)
  kept_keys <- key(raw[raw$source_row %in% d$source_row, ])
  expect_true(all(key(raw[raw$source_row %in% missing, ]) %in% kept_keys))
})
