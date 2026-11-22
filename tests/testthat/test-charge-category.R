category_levels <- c(
  "Abuse of authority", "Alcohol and drugs", "Attendance and leave",
  "Computers and confidential information", "Courtesy and conduct toward others",
  "Criminal conduct", "Domestic violence", "Equipment and property", "Failure to report",
  "Firearms and weapons", "Fitness for duty", "Harassment and discrimination",
  "Improper contact with inmates", "Insubordination and orders",
  "Neglect of duty and performance", "Off-duty conduct and outside employment",
  "Security and custody", "Sexual misconduct", "Training, certification and licensing",
  "Untruthfulness and falsification", "Use of force and physical abuse", "Vehicles and driving",
  "General misconduct (unspecified)"
)
fallback <- "General misconduct (unspecified)"

test_that("discipline_charge_category is source_row plus the category factor", {
  x <- md_data("discipline_charge_category")
  expect_identical(names(x), c("source_row", "charge_category"))
  expect_type(x$source_row, "integer")
  expect_s3_class(x$charge_category, "factor")
  expect_identical(levels(x$charge_category), category_levels)
  expect_false(anyNA(x))
})

test_that("each action has each category at most once, and only actions with charges have rows", {
  x <- md_data("discipline_charge_category")
  d <- md_data("discipline")
  expect_identical(anyDuplicated(x), 0L)
  expect_true(all(x$source_row %in% d$source_row[!is.na(d$sustained_charges)]))
})

test_that("the fallback is never alongside another category", {
  x <- md_data("discipline_charge_category")
  with_fallback <- x$source_row[x$charge_category == fallback]
  expect_identical(anyDuplicated(x$source_row[x$source_row %in% with_fallback]), 0L)
})

# Categories for the cells of `agency` whose charges, lower-cased and squished, are `text`
# (or start with it, or contain it). Cells are found by agency and text, not by source_row,
# which changes between OAG files.
categories_of <- function(agency, text, how = c("is", "starts", "contains")) {
  how <- match.arg(how)
  d <- md_data("discipline")
  x <- md_data("discipline_charge_category")
  t <- gsub("\\s+", " ", trimws(tolower(d$sustained_charges)))
  hit <- d$agency_id == agency & !is.na(t) & switch(how,
    is = t == text,
    starts = startsWith(t, text),
    contains = grepl(text, t, fixed = TRUE)
  )
  lapply(d$source_row[hit], function(r) sort(as.character(x$charge_category[x$source_row == r])))
}

expect_categories <- function(agency, text, expected, how = "is") {
  got <- categories_of(agency, text, how)
  expect_gt(length(got), 0)
  for (g in got) expect_identical(g, sort(expected))
}

test_that("one phrase can give two categories", {
  got <- categories_of("NJLEA0453", "1. reporting for duty under the influence of alcohol", "starts")
  expect_length(got, 1)
  expect_true(all(c("Alcohol and drugs", "Attendance and leave") %in% got[[1]]))
})

test_that("NJ DOC's HRB codes give their own topic only", {
  # Refusing overtime (A9) is attendance, not insubordination
  expect_categories(
    "NJLEA0529",
    paste(
      "n.j.a.c. 4a:2-2.3(a)general causes (4) attendance (12) other sufficient cause hrb 84-17,",
      "as amended a9- refusal or failure to work overtime without a reasonable excuse"
    ),
    "Attendance and leave"
  )
  # C9's "abusive language to supervisor" and "assaulting or resisting authority" are part of
  # insubordination
  expect_categories(
    "NJLEA0529",
    paste(
      "n.j.a.c.4-a:2-2.3(a) general causes (12) other sufficient cause. hrb 84-17, as amended",
      "c9- insubordination"
    ),
    "Insubordination and orders",
    how = "starts"
  )
  # Cause (8)'s "including motor vehicles" and the "danger to persons or property" boilerplate
  # give neither vehicles nor property
  expect_categories(
    "NJLEA0529",
    paste(
      "n.j.a.c.4a:2-2.3(a) general causes (6) conduct unbecoming a public employee (7) neglect",
      "of duty (8) misuse of public property, include motor vehicles"
    ),
    c("Equipment and property", "Improper contact with inmates", "Neglect of duty and performance"),
    how = "starts"
  )
})

test_that("cell phones in a jail are security and custody", {
  expect_categories("NJLEA0332", "possession of cell phone", "Security and custody")
  for (g in categories_of("NJLEA0023", "personal cell phones/employee personal property", "contains")) {
    expect_true("Security and custody" %in% g)
    expect_false(any(c("Computers and confidential information", "Equipment and property") %in% g))
  }
})

test_that("cited causes count like their wording", {
  expect_categories("NJLEA0332", "njac 4a:2-2.3(a)(1)(7)(12)", "Neglect of duty and performance")
})

test_that("statutes give their topics", {
  expect_categories("NJLEA0314", "2c:20-25(a)", c("Computers and confidential information", "Criminal conduct"))
  expect_categories(
    "NJLEA0462", "2c:30-2(a), 2c:30-7a, 2c:14-3(b),",
    c("Abuse of authority", "Criminal conduct", "Sexual misconduct")
  )
  expect_categories("NJLEA0165", "2c:14-2a(1);2c:14-2a(2) (a);2c:24-4a(1)", c("Criminal conduct", "Sexual misconduct"))
  # Drunk driving is not criminal conduct
  for (g in categories_of(
    "NJLEA0188",
    "n.j.a.c. 4a:2-2.3(a)(6) conduct unbecoming a public employee; n.j.a.c. 4a:2-2.3(a)(12) other sufficient cause: 39:4-50",
    "starts"
  )) {
    expect_true(all(c("Alcohol and drugs", "Vehicles and driving") %in% g))
    expect_false("Criminal conduct" %in% g)
  }
})

test_that("agency rule numbers are read only from the agency's own wording", {
  # Brick Township PD words its rule 3:5.8 as truthfulness elsewhere
  expect_categories("NJLEA0395", "03:05.8", "Untruthfulness and falsification")
  # Other rule numbers alone are general
  expect_categories("NJLEA0233", "pd rr: 3:2.2a; 6:2.24; and 6:2.36", fallback)
  expect_categories("NJLEA0230", "b-7", fallback)
  expect_categories("NJLEA0285", "n.j.s.a. 40a:14-147", fallback)
})

test_that("topic boundaries", {
  # The vehicle pursuit policy is an addendum to the use-of-force policy, but is about driving
  expect_categories("NJLEA0017", "violation of the vehicle pursuit policy", "Vehicles and driving")
  # Mishandling a domestic violence case is neglect of duty, not domestic violence
  expect_categories(
    "NJLEA0181", "neglect of duty, nj ag guidelines and vpd policy on domestic violence investigations.",
    "Neglect of duty and performance"
  )
  # Domestic violence by the officer, off duty, with alcohol
  expect_categories(
    "NJLEA0537",
    "domestic violence - criminal mischief, off duty incident - alcohol related, disobey written order",
    c("Alcohol and drugs", "Criminal conduct", "Domestic violence", "Insubordination and orders",
      "Off-duty conduct and outside employment")
  )
  # Harassment in a criminal context is the offense, not workplace harassment
  expect_categories(
    "NJLEA0537", "harassment, questionable conduct - off duty",
    c("Criminal conduct", "Off-duty conduct and outside employment")
  )
  # Off-duty firearms are firearms, not off-duty conduct
  for (g in categories_of(
    "NJLEA0282",
    "conduct unbecoming a public employee, standard of conduct, obedience to laws & regulations, unauthorized use of off-duty firearms",
    "starts"
  )) {
    expect_true("Firearms and weapons" %in% g)
    expect_false("Off-duty conduct and outside employment" %in% g)
  }
  expect_categories("NJLEA0078", "probationary period review", "Neglect of duty and performance")
})

test_that("general charges get the fallback, and placeholders get no row", {
  d <- md_data("discipline")
  x <- md_data("discipline_charge_category")
  t <- tolower(d$sustained_charges)
  general <- d$source_row[t %in% "conduct unbecoming"]
  expect_gt(length(general), 0)
  expect_true(all(as.character(x$charge_category[x$source_row %in% general]) == fallback))
  expect_identical(sort(unique(x$source_row[x$source_row %in% general])), sort(general))
  placeholders <- d$source_row[t %in% c("pending", "none", "not charged", "see description")]
  expect_gt(length(placeholders), 0)
  expect_false(any(x$source_row %in% placeholders))
})

test_that("fixes found by the LLM pilot (2026-11-22)", {
  # "Obedience to laws ..." is general, but its mask stops at the heading: a later
  # "Insubordination" in the same list still counts
  expect_categories(
    "NJLEA0498",
    "performance of duty, obedience to laws, ordinances rules and general orders, insubordination, managing sick leave",
    c("Attendance and leave", "Insubordination and orders", "Neglect of duty and performance")
  )
  # Curly apostrophes read like straight ones
  expect_categories(
    "NJLEA0431",
    paste(
      "incompetence, inefficiency or failure to perform duties, neglect of duty, inattentive to duties,",
      "asleep on duty, failure to comply with the sheriff\u2019s orders"
    ),
    c("Insubordination and orders", "Neglect of duty and performance"),
    how = "starts"
  )
  # "Inability to perform duties", N.J.A.C. cause (3), is general, not neglect of duty (L3d-4)
  expect_categories("NJLEA0507", "inability to perform duties", fallback)
})

test_that("decisions from the full LLM review (2026-11-22)", {
  # Failing to report a crime is failure to report, not criminal conduct
  expect_categories("NJLEA0199", "report a crime, conduct unbecoming a public employee, and neglect of duty",
                    c("Failure to report", "Neglect of duty and performance"))
  # A DWI conviction is not criminal conduct (Title 39)
  expect_categories("NJLEA0037", "professional conduct 5.1;",
                    c("Alcohol and drugs", "Untruthfulness and falsification", "Vehicles and driving"), how = "starts")
  # "Offensive touching" is the criminal harassment offense
  expect_categories("NJLEA0338", "harrassment through offensive touching", "Criminal conduct")
  # Secaucus PD's rule 3:4.3 "Reports" is about falsified records (its 2020 Rules and Regulations)
  expect_categories("NJLEA0240", "obedience to laws, ordinances, rules and written directives [3:1.3], reports [3:4.3] & all other conduct [3:7.15]",
                    "Untruthfulness and falsification")
  # Orders: obeying is insubordination, issuing unlawful orders is abuse of authority
  expect_categories("NJLEA0459", "chain of command, obedience to laws, rules, and written directives",
                    "Insubordination and orders")
  expect_categories("NJLEA0487", "three counts of 3:1.1", c("Abuse of authority", "Untruthfulness and falsification"), how = "starts")
  # Traffic enforcement is not vehicles and driving
  expect_categories("NJLEA0190", "traffic enforcement and control-motor vehicle stops", "Neglect of duty and performance", how = "contains")
  # Evidence: destruction and tampering are falsification
  expect_categories("NJLEA0048", "cjis protocol, destruction of evidence, conduct unbecoming",
                    c("Computers and confidential information", "Untruthfulness and falsification"))
  expect_categories("NJLEA0301", "tampering with physical evidence", c("Criminal conduct", "Untruthfulness and falsification"))
  # Conducted energy devices are weapons
  expect_categories("NJLEA0296", "conducted energy devices;",
                    c("Firearms and weapons", "Insubordination and orders", "Neglect of duty and performance"), how = "starts")
  # The Juvenile Justice Commission's HR 19.7 codes are not NJ DOC's HRB codes (its C9 is falsification)
  expect_categories("NJLEA0539", "6. conduct unbecoming a public employee 12. other sufficient cause violation of h-19.7 c9",
                    "Untruthfulness and falsification", how = "starts")
  # A heading naming a failing of duty is neglect of duty
  expect_categories("NJLEA0538", "prohibited activity on duty, availabilty white on duty", "Neglect of duty and performance")
  # N.J.A.C. cause (9)'s wording is not sexual misconduct
  expect_categories("NJLEA0234", "insubordination conduct unbecoming a public employee discrimination that affects equal employment opportunity including sexual harassment",
                    c("Harassment and discrimination", "Insubordination and orders"))
})

test_that("the table follows the reviewed ledger, which covers every charge text", {
  ledger <- read.csv(system.file("extdata", "charge_category_ledger.csv", package = "njoagmd"),
                     colClasses = "character", na.strings = character(0))
  expect_named(ledger, c("agency_id", "sustained_charges", "categories", "source", "note"))
  expect_true(all(ledger$source %in% c("rules", "manual")))
  expect_true(all(ledger$note[ledger$source == "manual"] != ""))
  d <- md_data("discipline")
  x <- md_data("discipline_charge_category")
  d <- d[!is.na(d$sustained_charges), c("source_row", "agency_id", "sustained_charges")]
  got <- vapply(d$source_row, \(r) paste(as.character(sort(x$charge_category[x$source_row == r])), collapse = "; "), "")
  key <- paste(d$agency_id, d$sustained_charges, sep = "\r")
  lkey <- paste(ledger$agency_id, ledger$sustained_charges, sep = "\r")
  expect_true(all(key %in% lkey))
  expect_identical(unname(got), ledger$categories[match(key, lkey)])
})
