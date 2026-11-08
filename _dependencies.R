# Not sourced by anything. This file exists so that renv's implicit snapshot
# records the development tooling in renv.lock, which it would otherwise skip:
# nothing in R/ or data-raw/ refers to these packages, but the build workflow
# depends on them being present after renv::restore().
library(devtools)
library(openssl)
library(testthat)
library(usethis)
