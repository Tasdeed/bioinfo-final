# utils.R -- shared paths, constants and small helpers.
# Every script starts with source("scripts/utils.R") and is run from the repo root, e.g.
#   Rscript scripts/02_qc_filter.R

if (!file.exists("scripts/utils.R")) {
  stop("Run the scripts from the repository root (the folder containing README.md).")
}

# ---- Paths -------------------------------------------------------------------
PATHS <- list(
  raw        = "data/raw",
  magnet     = "data/raw/magnet",
  geo        = "data/raw/geo",
  ot         = "data/raw/opentargets",
  processed  = "data/processed",
  tables     = "results/tables",
  figures    = "results/figures",
  manifest   = "data/raw/MANIFEST.tsv"
)

# ---- Data versions (change these only if you deliberately update the inputs) --
MAGNET_COMMIT <- "10c96c727d5e637366c5dcb653393fe614f6efb2"  # github.com/mpmorley/MAGNet
OT_RELEASE    <- "26.12"                                      # Open Targets Platform release
OT_BASE_URL   <- sprintf("https://ftp.ebi.ac.uk/pub/databases/opentargets/platform/%s/output",
                         OT_RELEASE)
DCM_DISEASE_ID <- "MONDO_0005021"                             # "dilated cardiomyopathy" in OT

# ---- Helpers -----------------------------------------------------------------

# SHA-256 of a file's bytes.
sha256_file <- function(path) digest::digest(file = path, algo = "sha256")

# Print a clearly marked checkpoint block. The README lists the expected values,
# so a person re-running the pipeline can compare their output line by line.
checkpoint <- function(title, ...) {
  items <- list(...)
  cat("\n==== CHECKPOINT:", title, "====\n")
  for (nm in names(items)) cat(sprintf("  %-32s %s\n", nm, paste(format(items[[nm]]), collapse = " ")))
  cat("====", strrep("=", nchar(title) + 12), "\n\n", sep = "")
  invisible(items)
}

# Read one Open Targets parquet file saved by 01_download_data.R.
# NOTE: always read the whole file and then dplyr::select() the columns you need.
# With arrow 26.0.1, read_parquet(col_select = ...) on these nested OT files can
# silently return the WRONG column (e.g. asking for "maximumClinicalStage" returned
# "crossReferences"), so this helper never uses col_select.
read_ot <- function(dataset, cols = NULL) {
  path <- file.path(PATHS$ot, paste0(dataset, ".parquet"))
  if (!file.exists(path)) stop(path, " not found. Run scripts/01_download_data.R first.")
  df <- arrow::read_parquet(path, as_data_frame = TRUE)
  if (!is.null(cols)) {
    missing <- setdiff(cols, names(df))
    if (length(missing)) stop("Columns not in ", dataset, ": ", paste(missing, collapse = ", "))
    df <- df[, cols, drop = FALSE]
  }
  tibble::as_tibble(df)
}

# Report how many genes survive a join/mapping step, and save the lost IDs.
# Used in 04_annotate_opentargets.R after every join so ID mismatches
# (e.g. Ensembl v75 IDs retired in the current Ensembl release) are visible.
#
#   before   : character vector of gene IDs going into the step
#   after    : character vector of gene IDs that were successfully matched
#   step     : short label, e.g. "DE genes -> OT target table"
#
# Should (1) print a one-line summary (n before, n kept, n lost, % lost),
# (2) write the lost IDs to results/tables/id_loss_<step>.csv, and
# (3) return a one-row data frame you can rbind() into an ID-loss summary table.
report_id_loss <- function(before, after, step) {
  lost     <- setdiff(before, after)            # IDs that went in but did not come out
  n_before <- length(before)
  n_kept   <- length(after)
  n_lost   <- length(lost)
  pct_lost <- ifelse(n_before > 0, 100 * n_lost / n_before, 0)

  cat(sprintf("%s: %d in, %d kept, %d lost (%.1f%%)\n",
              step, n_before, n_kept, n_lost, pct_lost))

  # Save the lost IDs
  safe_step <- gsub("[^A-Za-z0-9]+", "_", step)
  readr::write_csv(data.frame(gene_id = lost),
                   file.path(PATHS$tables, paste0("id_loss_", safe_step, ".csv")))

  # One-row summary that 04_annotate_opentargets combines with bind_rows
  data.frame(step = step, n_before = n_before, n_kept = n_kept,
             n_lost = n_lost, pct_lost = pct_lost)
}
