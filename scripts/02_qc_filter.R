# 02_qc_filter.R -- select DCM + non-failing samples, filter low-expression genes,
# TMM-normalize, and make QC plots.
#
# Run from the repo root:   Rscript scripts/02_qc_filter.R
# Input:   data/raw/magnet/Counts.csv.gz, data/raw/magnet/phenoData.csv
# Output:  data/processed/dge_filtered.rds, results/figures/02_*.png
#
# SKELETON: every line marked TODO is a decision for you to make and code.
# Each TODO currently stops the script with stop("TODO ...") so it fails loudly
# until you replace it. Record each decision (and why) in the README decision log.

source("scripts/utils.R")
suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(limma)
  library(edgeR)
})
set.seed(1)

# ---- 0. Load inputs ------------------------------------------------------------
counts <- read_csv(file.path(PATHS$magnet, "Counts.csv.gz"), show_col_types = FALSE, progress = FALSE, name_repair = "minimal")
count_mat <- as.matrix(counts[, -1])
rownames(count_mat) <- counts[[1]]          # Ensembl v75 gene IDs (unversioned)
pheno <- read_csv(file.path(PATHS$magnet, "phenoData.csv"), show_col_types = FALSE)
# Columns you will use: sample_name, etiology (DCM/NF/HCM/PPCM), age, gender, race,
# RIN, TIN.median., Library.Pool. (LVEF is missing for many samples; not a covariate.)

# ---- 1. Keep DCM and non-failing (NF) samples -----------------------------------
# TODO 02-a: Subset `pheno` to etiology DCM and NF (drop HCM and PPCM), and make
#   etiology a factor with NF FIRST, so later logFC = log2(DCM / NF).
#   Hint: filter(etiology %in% c("NF", "DCM")) |> mutate(etiology = factor(etiology, levels = c("NF", "DCM")))
pheno_sub <- stop("TODO 02-a: subset pheno to DCM + NF and set NF as the reference level")

count_sub <- count_mat[, pheno_sub$sample_name]   # columns in the same order as the metadata rows
stopifnot(
  identical(colnames(count_sub), pheno_sub$sample_name),
  nrow(pheno_sub) == 332,
  levels(pheno_sub$etiology)[1] == "NF"
)

# ---- 2. Covariates -------------------------------------------------------------
cat("Missing values per candidate covariate (DCM + NF samples):\n")
print(sapply(pheno_sub[, c("age", "gender", "race", "RIN", "TIN.median.", "Library.Pool")],
             function(x) sum(is.na(x))))

# TODO 02-b: Choose the RNA-quality covariate.
#   - RIN: measured on the extracted RNA; missing for 6 of the 332 samples.
#   - TIN.median.: transcript integrity computed from the aligned reads; no missing values.
#   If you pick RIN, decide what to do with the 6 samples that lack it (drop them, or impute).
quality_var <- stop("TODO 02-b: set quality_var to \"RIN\" or \"TIN.median.\"")

# TODO 02-c: Turn the categorical covariates into factors (gender, race, Library.Pool)
#   and check each with table(..., pheno_sub$etiology). All 12 library pools contain
#   both DCM and NF samples, so pool is not confounded with disease.
pheno_sub <- stop("TODO 02-c: convert gender, race and Library.Pool to factors")

# ---- 3. DGEList, expression filter, TMM normalization ---------------------------
# TODO 02-d: Build the DGEList: DGEList(counts = count_sub, samples = pheno_sub, group = pheno_sub$etiology)
# TODO 02-e: Remove lowly expressed genes with filterByExpr(dge, group = dge$samples$group).
#   Defaults: min.count = 10, min.total.count = 15. Decide whether to keep the defaults.
#   Then subset with dge[keep, , keep.lib.sizes = FALSE].
# TODO 02-f: TMM normalization: calcNormFactors(dge)
# TODO 02-g: Decide whether to keep only protein-coding genes HERE or later in step 04.
#   Biotypes come from Open Targets: read_ot("target", c("id", "biotype")).
#   Note: Ensembl v75 IDs that no longer exist will have no biotype.
dge <- stop("TODO 02-d/e/f/g: build, filter and normalize the DGEList")

stopifnot(inherits(dge, "DGEList"), ncol(dge) == nrow(pheno_sub), all(dge$samples$norm.factors != 1))

# ---- 4. QC plots ----------------------------------------------------------------
# TODO 02-h: MDS plots of log-CPM (limma::plotMDS(cpm(dge, log = TRUE), ...)) colored by
#   etiology, Library.Pool, gender and race. Save each, e.g.:
#     png(file.path(PATHS$figures, "02_mds_etiology.png"), width = 1800, height = 1500, res = 250)
#     plotMDS(...); dev.off()
#   Look for: DCM vs NF separation (expected), clustering by pool (batch effect), outliers.
stop("TODO 02-h: make and save the MDS plots")

# TODO 02-i: Outliers. If any sample sits far from all others in the MDS plots, decide
#   whether to remove it, and record the sample ID and reason in the README.

# ---- 5. Save ----------------------------------------------------------------------
saveRDS(dge, file.path(PATHS$processed, "dge_filtered.rds"))

checkpoint("02_qc_filter",
  samples          = ncol(dge),
  DCM_NF           = paste(table(dge$samples$etiology), collapse = " / "),
  genes_in_counts  = nrow(count_mat),
  genes_kept       = nrow(dge),
  quality_covariate = quality_var,
  lib_size_range_M = sprintf("%.1f - %.1f", min(dge$samples$lib.size) / 1e6, max(dge$samples$lib.size) / 1e6))
