# 03_de_limma_voom.R -- differential expression, DCM vs non-failing, with limma-voom.
#
# Run from the repo root:   Rscript scripts/03_de_limma_voom.R
# Input:   data/processed/dge_filtered.rds (from step 02)
# Output:  results/tables/de_all.csv, data/processed/voom_fit.rds,
#          results/figures/03_voom_mean_variance.png, 03_sa_plot.png, 03_volcano.png
#
# SKELETON: replace each stop("TODO ...") with your code; record decisions in the README.

source("scripts/utils.R")
suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(limma)
  library(edgeR)
  library(ggplot2)
})
set.seed(1)

dge <- readRDS(file.path(PATHS$processed, "dge_filtered.rds"))

# ---- 1. Design matrix ------------------------------------------------------------
# Agreed model: ~ etiology + age + gender + race + <RNA quality> + Library.Pool
# TODO 03-a: design <- model.matrix(~ etiology + age + gender + race + <quality_var> + Library.Pool,
#                                     data = dge$samples)
#   Because NF is the first level of etiology, the coefficient "etiologyDCM" is log2(DCM / NF),
#   adjusted for the other covariates. Consider whether age should be centred/scaled
#   (doesn't change the DCM estimate, only the intercept).
design <- stop("TODO 03-a: build the design matrix")

stopifnot(is.fullrank(design), "etiologyDCM" %in% colnames(design), nrow(design) == ncol(dge))

# ---- 2. voom ---------------------------------------------------------------------
# TODO 03-b: Choose voom(dge, design) or voomWithQualityWeights(dge, design).
#   Quality weights down-weight samples whose expression is noisier than average
#   (useful for explanted / donor tissue of varying quality), at little cost when
#   samples are fine. Save the mean-variance trend:
#     png(file.path(PATHS$figures, "03_voom_mean_variance.png"), width = 1800, height = 1500, res = 250)
#     v <- voom(dge, design, plot = TRUE); dev.off()
v <- stop("TODO 03-b: run voom or voomWithQualityWeights and save the mean-variance plot")

# ---- 3. Linear model + moderated statistics -----------------------------------------
# TODO 03-c: fit <- lmFit(v, design), then EITHER
#   - eBayes(fit): tests logFC != 0; apply a fold-change cutoff afterwards, OR
#   - treat(fit, fc = <e.g. 1.5>): formally tests |FC| > threshold (recommended when a
#     fold-change cutoff matters; with 332 samples, tiny changes become significant).
#   Save plotSA(fit) to results/figures/03_sa_plot.png (residual SD vs average expression).
fit <- stop("TODO 03-c: fit the model with eBayes or treat and save the SA plot")

saveRDS(list(v = v, fit = fit, design = design), file.path(PATHS$processed, "voom_fit.rds"))

# ---- 4. Results table ----------------------------------------------------------------
# TODO 03-d: Extract all genes for the DCM coefficient with BH-adjusted p-values:
#     topTable(fit, coef = "etiologyDCM", number = Inf, adjust.method = "BH", sort.by = "P")
#   (use topTreat() instead if you used treat()). Keep the gene ID as a column:
#     tibble::rownames_to_column(..., "gene_id")
de <- stop("TODO 03-d: make the full results table")

stopifnot(all(c("gene_id", "logFC", "AveExpr", "P.Value", "adj.P.Val") %in% names(de)),
          nrow(de) == nrow(dge))

# ---- 5. Significance call ---------------------------------------------------------------
# TODO 03-e: Choose your FDR cutoff and |logFC| cutoff. Add two columns:
#   significant (TRUE/FALSE) and direction ("up" = higher in DCM, "down" = lower in DCM).
de <- stop("TODO 03-e: add `significant` and `direction` columns")

write_csv(de, file.path(PATHS$tables, "de_all.csv"))

# ---- 6. Positive controls -------------------------------------------------------------
# Well-established heart-failure markers. If these don't move as expected, check the
# factor reference level (02-a) and the coefficient name before going further.
controls <- tibble(
  symbol   = c("NPPA", "NPPB", "MYH6", "SERPINA3", "FCN3"),
  gene_id  = c("ENSG00000175206", "ENSG00000120937", "ENSG00000197616", "ENSG00000196136", "ENSG00000142748"),
  expected = c("up", "up", "down", "down", "down")
)
ctrl <- inner_join(controls, de[, c("gene_id", "logFC", "adj.P.Val")], by = "gene_id") |>
  mutate(observed = ifelse(logFC > 0, "up", "down"))
print(ctrl)
if (!all(ctrl$observed == ctrl$expected)) warning("Positive controls do not all move in the expected direction.")

# ---- 7. Volcano plot ----------------------------------------------------------------------
# TODO 03-f: ggplot(de, aes(logFC, -log10(adj.P.Val), colour = significant)) + geom_point(...)
#   Add your cutoff lines (geom_vline / geom_hline). Save with fixed size for reproducibility:
#     ggsave(file.path(PATHS$figures, "03_volcano.png"), p, width = 7, height = 5, dpi = 300)
stop("TODO 03-f: draw and save the volcano plot")

checkpoint("03_de_limma_voom",
  genes_tested     = nrow(de),
  significant      = sum(de$significant),
  up_in_DCM        = sum(de$significant & de$direction == "up"),
  down_in_DCM      = sum(de$significant & de$direction == "down"),
  controls_ok      = sprintf("%d/%d", sum(ctrl$observed == ctrl$expected), nrow(ctrl)))
