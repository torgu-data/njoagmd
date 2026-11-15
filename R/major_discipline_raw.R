#' Raw major discipline data from the NJ OAG
#'
#' The NJ Office of the Attorney General's Major Discipline file, exactly as published: every
#' row and every cell, as text, with no cleaning. \code{\link{discipline}} is built from it.
#'
#' This release is the file \code{Major Discipline Data 2020-2025.xlsx} (sheet \code{Major
#' Discipline Data}), retrieved 2026-10-31.
#'
#' @format A dataframe with 15 columns, one row per source row: \code{source_row}, the row
#' number in the file (the first data row is 1), then the 14 source columns under their source
#' names, all character: \code{Year}, \code{County}, \code{Agency}, \code{Rank},
#' \code{First Name}, \code{Last Name}, \code{Terminated}, \code{Demoted}, \code{Suspended},
#' \code{# Days Suspended},
#' \code{Resigned, retired, transferred, or separated while IA Pending},
#' \code{Specify other sanction type, if applicable},
#' \code{Sustained charge(s) -- 2021 and later} and \code{Description}.
#' @source \url{https://www.njoag.gov/majordiscipline/}
#' @seealso \code{\link{discipline}}
"major_discipline_raw"
