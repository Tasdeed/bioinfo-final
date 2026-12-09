# 00_setup.R -- check the R environment and create the project folders.
#
# Run from the repo root:   Rscript scripts/00_setup.R
# Before this, once per machine:   Rscript -e 'renv::restore()'
# (renv installs the exact package versions recorded in renv.lock.)

source("scripts/utils.R")

# ---- 1. renv must be active and in sync with renv.lock ----------------------
if (Sys.getenv("RENV_PROJECT") == "") {
  stop("renv is not active. Run R from the repository root so .Rprofile activates renv.")
}
status <- renv::status()
if (!isTRUE(status$synchronized)) {
  stop("The project library does not match renv.lock. Run:  Rscript -e 'renv::restore()'")
}

# ---- 2. Every package the pipeline uses must load ---------------------------
pkgs <- c("limma", "edgeR", "GEOquery", "arrow", "dplyr", "tidyr", "readr",
          "ggplot2", "ggrepel", "digest", "tibble")
ok <- vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)
if (!all(ok)) stop("Packages failed to load: ", paste(pkgs[!ok], collapse = ", "))

# ---- 3. Folders --------------------------------------------------------------
for (p in PATHS[c("magnet", "geo", "ot", "processed", "tables", "figures")]) {
  dir.create(p, recursive = TRUE, showWarnings = FALSE)
}

# ---- 4. Record the environment -----------------------------------------------
writeLines(capture.output(sessionInfo()), "results/sessionInfo.txt")

checkpoint("00_setup",
  R_version          = R.version.string,
  Bioconductor       = as.character(BiocManager::version()),
  renv_synchronized  = isTRUE(status$synchronized),
  packages_loaded    = sprintf("%d/%d", sum(ok), length(ok)))
