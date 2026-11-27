# Compare two copies of the OAG Major Discipline file: the previous one and a new one. Step 2 of
# "Updating to a new OAG file" in data-raw/README.md. Outside the build: it changes no table.
# Run from the package root:
#
#   Rscript data-raw/compare_sources.R <previous> <new> --out=PATH
#
# <previous> and <new> are each an .xlsx (read as major_discipline_raw.R reads it: every cell as
# text, untrimmed) or an .rda holding a raw table with the source columns. --out is the row-level
# list (CSV). It must be outside the repository, because it is kept with the maintainer's notes.
# Options:
#   --sheet-previous=NAME, --sheet-new=NAME   the sheet to read (default: the only sheet, or
#                                             "Major Discipline Data")
#   --rename=OLD:NEW                          a column OAG has renamed: OLD in the previous file
#                                             is NEW in the new one (repeat for several)
#
# Columns are paired by name, ignoring case and surrounding spaces. Only the columns both files
# have are compared; the others are listed. Rows are matched in three passes:
#   1. on every shared column, exactly (identical rows pair off one to one);
#   2. among the rows left, on year + agency + officer name: the agency as its njlea agency_id
#      (non-strict, so a spelling njlea doesn't know yet falls back to county + name), the
#      names with case and spacing ignored;
#   3. among the rows still left, on year + county + officer name, the agency ignored: this
#      pairs rows whose agency was renamed, or spelled in a way njlea doesn't know yet.
# In passes 2 and 3, rows pair within a key closest first (fewest differing columns, ties in
# file order), and a key with more than one row on either side is marked `ambiguous`. Each previous row is then `unchanged` (pass 1), `changed`
# (pass 2 or 3, with the columns that differ) or `not found`; each new row left over is `added`.
# The matching is ours, not OAG's: a row whose officer name, year or county changed shows as one
# `not found` and one `added`.
#
# Printed: the columns compared, the counts by year and status (for NEWS), and how often each
# column changed. Written: one row per row of either file, with its row numbers, status, the pass
# that matched it, year, county, agency and changed columns. No names or descriptions, but the row numbers point into
# files that name officers, so the list stays outside the repository.

suppressPackageStartupMessages(library(dplyr))

args <- commandArgs(trailingOnly = TRUE)
opt <- function(name, default = NULL) {
  hit <- grep(paste0("^--", name, "="), args, value = TRUE)
  if (length(hit)) sub(paste0("^--", name, "="), "", hit) else default
}
pos <- grep("^--", args, value = TRUE, invert = TRUE)
out_path <- opt("out")
if (length(pos) != 2 || is.null(out_path)) {
  stop("usage: compare_sources.R <previous> <new> --out=PATH [--sheet-previous=] [--sheet-new=] [--rename=OLD:NEW]")
}

# The row list must not land in the repository (the package root, where this runs).
if (!file.exists("DESCRIPTION")) stop("run from the package root")
repo_root <- normalizePath(".")
out_dir <- normalizePath(dirname(out_path), mustWork = TRUE)
if (startsWith(paste0(out_dir, "/"), paste0(repo_root, "/"))) {
  stop("--out is inside the repository (", repo_root, "): write the row list outside it")
}

read_source <- function(path, sheet) {
  if (grepl("\\.rda$", path, ignore.case = TRUE)) {
    env <- new.env()
    obj <- load(path, env)
    stopifnot(length(obj) == 1)
    x <- env[[obj]]
  } else {
    sheets <- readxl::excel_sheets(path)
    if (is.null(sheet)) {
      sheet <- if (length(sheets) == 1) sheets else "Major Discipline Data"
    }
    if (!sheet %in% sheets) stop(path, ": no sheet '", sheet, "' (has: ", paste(sheets, collapse = ", "), ")")
    x <- readxl::read_excel(path, sheet = sheet, col_types = "text", trim_ws = FALSE,
                            .name_repair = "minimal")
  }
  x <- as.data.frame(x, stringsAsFactors = FALSE)
  x$source_row <- NULL
  x[] <- lapply(x, as.character)
  x
}

prev <- read_source(pos[1], opt("sheet-previous"))
new <- read_source(pos[2], opt("sheet-new"))

# Pair columns by name, ignoring case and surrounding spaces, after the renames.
key_name <- function(x) tolower(trimws(x))
renames <- opt("rename", character(0))
names(prev) <- trimws(names(prev))
names(new) <- trimws(names(new))
for (r in renames) {
  parts <- trimws(strsplit(r, ":", fixed = TRUE)[[1]])
  if (length(parts) != 2) stop("--rename takes OLD:NEW, got ", r)
  hit <- key_name(names(prev)) == key_name(parts[1])
  if (!any(hit)) stop("--rename: the previous file has no column '", parts[1], "'")
  names(prev)[hit] <- parts[2]
}
stopifnot(!anyDuplicated(key_name(names(prev))), !anyDuplicated(key_name(names(new))))
names(prev) <- coalesce(names(new)[match(key_name(names(prev)), key_name(names(new)))], names(prev))
shared <- intersect(names(new), names(prev))
only_prev <- setdiff(names(prev), shared)
only_new <- setdiff(names(new), shared)
needed <- c("Year", "County", "Agency", "First Name", "Last Name")
if (!all(needed %in% shared)) {
  stop("both files need the columns ", paste(needed, collapse = ", "), "; shared: ",
       paste(shared, collapse = ", "))
}
cat("Previous:", pos[1], "-", nrow(prev), "rows\nNew:     ", pos[2], "-", nrow(new), "rows\n")
cat("Columns compared (", length(shared), "): ", paste(shared, collapse = "; "), "\n", sep = "")
if (length(only_prev)) cat("Only in the previous file (not compared):", paste(only_prev, collapse = "; "), "\n")
if (length(only_new)) cat("Only in the new file (not compared):", paste(only_new, collapse = "; "), "\n")

prep <- function(x) {
  x <- x[shared]
  x$row <- seq_len(nrow(x))
  x$year <- trimws(x$Year)
  x$agency_key <- njlea::resolve_agency("njoag-major-discipline", x$County, x$Agency,
                                        year = suppressWarnings(as.integer(x$year)), strict = FALSE)
  x$agency_key <- coalesce(x$agency_key, paste(key_name(x$County), key_name(x$Agency), sep = " | "))
  name_key <- function(v) tolower(gsub("\\s+", " ", trimws(coalesce(v, ""))))
  names_key <- paste(name_key(x$`First Name`), name_key(x$`Last Name`), sep = " | ")
  x$person_key <- paste(x$year, x$agency_key, names_key, sep = " | ")
  x$county_key <- paste(x$year, key_name(x$County), names_key, sep = " | ")
  # Pass 1 key: every shared column, NA kept distinct from "".
  x$full_key <- do.call(paste, c(lapply(x[shared], function(v) ifelse(is.na(v), "\001NA", v)), sep = "\002"))
  x
}
p <- prep(prev)
n <- prep(new)

# Pass 1: identical rows, paired one to one in file order.
p <- mutate(p, k = row_number(), .by = full_key)
n <- mutate(n, k = row_number(), .by = full_key)
pass1 <- inner_join(select(p, prev_row = row, full_key, k), select(n, new_row = row, full_key, k),
                    by = c("full_key", "k"))

# Passes 2 and 3: the rows left, on a looser key. Within a key, the closest rows pair first
# (fewest differing columns, ties in file order), so an officer's several actions in a year
# don't pair crosswise, and a row the new file lacks is the one left over.
n_diff <- function(i, j) {
  sum(vapply(shared, function(col) !identical(prev[[col]][i], new[[col]][j]), logical(1)))
}
pair_on <- function(key, used_prev, used_new) {
  a <- filter(p, !row %in% used_prev) |> transmute(prev_row = row, key = .data[[key]])
  b <- filter(n, !row %in% used_new) |> transmute(new_row = row, key = .data[[key]])
  cand <- inner_join(a, b, by = "key", relationship = "many-to-many") |>
    mutate(n_prev = n_distinct(prev_row), n_new = n_distinct(new_row), .by = key)
  cand$cost <- mapply(n_diff, cand$prev_row, cand$new_row)
  cand <- arrange(cand, cost, prev_row, new_row)
  keep <- logical(nrow(cand))
  seen_prev <- seen_new <- integer(0)
  for (i in seq_len(nrow(cand))) {
    if (!cand$prev_row[i] %in% seen_prev && !cand$new_row[i] %in% seen_new) {
      keep[i] <- TRUE
      seen_prev <- c(seen_prev, cand$prev_row[i])
      seen_new <- c(seen_new, cand$new_row[i])
    }
  }
  cand[keep, ] |> mutate(ambiguous = n_prev > 1 | n_new > 1) |>
    select(prev_row, new_row, key, ambiguous)
}
pass2 <- pair_on("person_key", pass1$prev_row, pass1$new_row) |> mutate(pass = 2L)
pass3 <- pair_on("county_key", c(pass1$prev_row, pass2$prev_row), c(pass1$new_row, pass2$new_row)) |>
  mutate(pass = 3L)
paired <- bind_rows(pass2, pass3)

paired$changed_columns <- vapply(seq_len(nrow(paired)), function(i) {
  a <- prev[paired$prev_row[i], shared]
  b <- new[paired$new_row[i], shared]
  d <- vapply(shared, function(col) !identical(a[[col]], b[[col]]), logical(1))
  paste(shared[d], collapse = "; ")
}, "")

describe <- function(x, rows) tibble::tibble(year = x$year[rows], county = x$County[rows], agency = x$Agency[rows])
result <- bind_rows(
  tibble::tibble(status = "unchanged", pass = 1L, prev_row = pass1$prev_row, new_row = pass1$new_row,
                 changed_columns = "", ambiguous = FALSE) |>
    bind_cols(describe(n, pass1$new_row)),
  tibble::tibble(status = "changed", pass = paired$pass, prev_row = paired$prev_row,
                 new_row = paired$new_row, changed_columns = paired$changed_columns,
                 ambiguous = paired$ambiguous) |>
    bind_cols(describe(n, paired$new_row)),
  {
    rows <- setdiff(p$row, c(pass1$prev_row, paired$prev_row))
    tibble::tibble(status = "not found", pass = NA_integer_, prev_row = rows, new_row = NA_integer_,
                   changed_columns = "", ambiguous = FALSE) |> bind_cols(describe(p, rows))
  },
  {
    rows <- setdiff(n$row, c(pass1$new_row, paired$new_row))
    tibble::tibble(status = "added", pass = NA_integer_, prev_row = NA_integer_, new_row = rows,
                   changed_columns = "", ambiguous = FALSE) |> bind_cols(describe(n, rows))
  }
) |>
  mutate(status = factor(status, levels = c("unchanged", "changed", "not found", "added"))) |>
  arrange(status, coalesce(prev_row, new_row))
# Identical rows all pair in pass 1, so every later pair differs somewhere.
stopifnot(all(result$changed_columns[result$status == "changed"] != ""))

cat("\nRows by year and status (year from the new file, or the previous one for `not found`):\n")
counts <- table(year = result$year, status = result$status)
print(addmargins(counts, 1, FUN = list(all = sum), quiet = TRUE))
cat("\nPrevious rows:", nrow(prev), "  New rows:", nrow(new), "\n")
cat("Changed rows paired by pass 2 (year + agency + name):", sum(paired$pass == 2),
    "  by pass 3 (year + county + name):", sum(paired$pass == 3),
    "  marked ambiguous:", sum(paired$ambiguous), "\n")
dups <- sum(duplicated(p$full_key))
if (dups) cat("The previous file has", dups, "exact duplicate rows beyond the first copy; extra copies",
              "the new file lacks show as `not found`.\n")

ch <- result$changed_columns[result$status == "changed"]
if (length(ch)) {
  cat("\nHow often each column changed, among the", length(ch), "changed rows:\n")
  tab <- sort(table(unlist(strsplit(ch, "; ", fixed = TRUE))), decreasing = TRUE)
  print(as.data.frame(tab, responseName = "rows", stringsAsFactors = FALSE), row.names = FALSE)
}

write.csv(mutate(result, status = as.character(status)), out_path, row.names = FALSE)
cat("\nRow list written to", out_path, "\n")
