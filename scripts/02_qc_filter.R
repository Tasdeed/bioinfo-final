# 02_qc_filter.R -- select DCM + non-failing samples, filter low-expression genes,
# TMM-normalize, and make QC plots.
#
# Run from the repo root:   Rscript scripts/02_qc_filter.R
# Input:   data/raw/magnet/Counts.csv.gz, data/raw/magnet/phenoData.csv
# Output:  data/processed/dge_filtered.rds, results/figures/02_*.png
#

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
rownames(count_mat) <- counts[[1]]          # Ensembl v75 gene IDs
pheno <- read_csv(file.path(PATHS$magnet, "phenoData.csv"), show_col_types = FALSE)

# ---- 1. Keep DCM and non-failing (NF) samples -----------------------------------
# 02-a: Keep only the DCM and NF rows (drop HCM and PPCM)
rows_to_keep <- pheno$etiology %in% c("NF", "DCM")
pheno_sub <- pheno[rows_to_keep, ]

# Make etiology a factor with NF listed first
pheno_sub$etiology <- factor(pheno_sub$etiology, levels = c("NF", "DCM"))

# Select the count columns 
count_sub <- count_mat[, pheno_sub$sample_name]
stopifnot(
  identical(colnames(count_sub), pheno_sub$sample_name),
  nrow(pheno_sub) == 332,
  levels(pheno_sub$etiology)[1] == "NF"
)

# ---- 2. Covariates -------------------------------------------------------------
# 02-b: RNA-quality covariate. TIN.median.
#   It has no missing values, RIN is missing for 6 samples
quality_var <- "TIN.median."

# 02-c: Turn the categorical covariates into factors.
pheno_sub$gender       <- factor(pheno_sub$gender)
pheno_sub$race         <- factor(pheno_sub$race)
pheno_sub$Library.Pool <- factor(pheno_sub$Library.Pool)

# Check each one against disease status. Every level should appear in both DCM and NF,
# otherwise that variable is mixed up with disease and cannot be separated from it.
cat("\ngender by etiology:\n");       print(table(pheno_sub$gender, pheno_sub$etiology))
cat("\nrace by etiology:\n");         print(table(pheno_sub$race, pheno_sub$etiology))
cat("\nLibrary.Pool by etiology:\n"); print(table(pheno_sub$Library.Pool, pheno_sub$etiology))

# ---- 3. DGEList, expression filter, TMM normalization ---------------------------
# 02-d: Build the DGEList, edgeR's container for counts plus sample information.
# The sample table gets the sample IDs as row names so rows and columns stay matched.
sample_info <- as.data.frame(pheno_sub)
rownames(sample_info) <- sample_info$sample_name
dge <- DGEList(counts = count_sub, samples = sample_info, group = pheno_sub$etiology)

# 02-e: Remove lowly expressed genes. DECISION: keep the filterByExpr defaults
#  min.count = 10, min.total.count = 15
keep <- filterByExpr(dge, group = dge$samples$group)
dge <- dge[keep, , keep.lib.sizes = FALSE]     # recompute library sizes after filtering

# 02-f: TMM normalization. Samples sequenced more deeply have bigger counts for the same
#   biology. TMM computes a scaling factor per sample so samples can be compared.
dge <- normLibSizes(dge)

stopifnot(inherits(dge, "DGEList"), ncol(dge) == nrow(pheno_sub), all(dge$samples$norm.factors != 1))

# ---- 4. QC plots ----------------------------------------------------------------
# 02-h: MDS plots. Each sample is a dot, and samples with similar expression sit close
#   together.
logcpm <- cpm(dge, log = TRUE)                 # log counts per million, good for plotting
mds <- plotMDS(logcpm, plot = FALSE)           # plot = FALSE: only compute the coordinates

# Make one plot for a given sample column (etiology, Library.Pool, gender or race).
make_mds_plot <- function(variable_name) {
  groups <- factor(dge$samples[[variable_name]])
  colors <- hcl.colors(nlevels(groups), "Dark 3")           # one color per group
  # Neighbouring groups get different shapes, so similar colours (e.g. the 12 pools)
  # can still be told apart: circle, triangle, square, diamond, repeating.
  shape_id <- (seq_len(nlevels(groups)) - 1) %% 4 + 1
  shapes   <- c(16, 17, 15, 18)[shape_id]
  sizes    <- c(1, 1, 1, 1.4)[shape_id]                     # R draws the diamond smaller
  png(file.path(PATHS$figures, paste0("02_mds_", variable_name, ".png")),
      width = 2200, height = 1500, res = 250)
  par(mar = c(5, 4, 4, 9))                                  # wide right margin for the legend
  plot(mds$x, mds$y, col = colors[as.integer(groups)], pch = shapes[as.integer(groups)],
       cex = sizes[as.integer(groups)],
       xlab = "Leading logFC dim 1", ylab = "Leading logFC dim 2",
       main = paste("MDS colored by", variable_name))
  # Legend in the right margin, outside the plotting area, so it never covers points.
  legend("topleft", inset = c(1.02, 0), xpd = TRUE, bty = "n",
         legend = levels(groups), col = colors, pch = shapes, pt.cex = sizes, cex = 0.8)
  dev.off()                                                 # finish and save the png
}

for (variable_name in c("etiology", "Library.Pool", "gender", "race")) {
  make_mds_plot(variable_name)
}

# 02-i: Outliers: I'll see if there are any after plotting to make code to exclude them. Not too bad after generating the plots 
# so I'll leave alone for now. 

# ---- 5. Save ----------------------------------------------------------------------
saveRDS(dge, file.path(PATHS$processed, "dge_filtered.rds"))

checkpoint("02_qc_filter",
  samples          = ncol(dge),
  DCM_NF           = paste(table(dge$samples$etiology), collapse = " / "),
  genes_in_counts  = nrow(count_mat),
  genes_kept       = nrow(dge),
  quality_covariate = quality_var,
  lib_size_range_M = sprintf("%.1f - %.1f", min(dge$samples$lib.size) / 1e6, max(dge$samples$lib.size) / 1e6))