# 03_de_limma_voom.R -- differential expression, DCM vs non-failing, with limma-voom.
#
# Run from the repo root:   Rscript scripts/03_de_limma_voom.R
# Input:   data/processed/dge_filtered.rds (from step 02)
# Output:  results/tables/de_all.csv, data/processed/voom_fit.rds,
#          results/figures/03_voom_mean_variance.png, 03_volcano.png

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
design <- model.matrix(~ etiology + age + gender + race + TIN.median. + Library.Pool,
                       data = dge$samples)

stopifnot(is.fullrank(design), "etiologyDCM" %in% colnames(design), nrow(design) == ncol(dge))

# ---- 2. voom ---------------------------------------------------------------------
# 03-b: voomLmFit with sample.weights = TRUE, the limma-recommended replacement for
#   voomWithQualityWeights (same idea: noisy samples are down-weighted). It runs voom and
#   the linear model fit in one step and returns the fitted model; keep.EList = TRUE
#   also keeps the voom-transformed data (v).
png(file.path(PATHS$figures, "03_voom_mean_variance.png"), width = 2000, height = 1500, res = 250)
#takes long time to run but will finish (single core only)
fit <- voomLmFit(dge, design, sample.weights = TRUE, plot = TRUE, keep.EList = TRUE)
invisible(dev.off())
v <- fit$EList

# ---- 3. Moderated statistics --------------------------------------------------------
# 03-c: eBayes stabilizes the variances (the model was already fitted by voomLmFit above)
fit <- eBayes(fit)

saveRDS(list(v = v, fit = fit, design = design), file.path(PATHS$processed, "voom_fit.rds"))

# ---- 4. Results table ----------------------------------------------------------------
# 03-d: All genes, BH-adjusted p-values, with gene IDs moved into a column.
de <- topTable(fit, coef = "etiologyDCM", number = Inf, adjust.method = "BH", sort.by = "P")
de <- tibble::rownames_to_column(de, "gene_id")

stopifnot(all(c("gene_id", "logFC", "AveExpr", "P.Value", "adj.P.Val") %in% names(de)),
          nrow(de) == nrow(dge))

# ---- 5. Significance call ---------------------------------------------------------------
# 03-e: FDR < 0.05 and at least 1.5-fold change. Set before looking at results.
fdr_cutoff   <- 0.05
logfc_cutoff <- log2(1.5)

de$significant <- de$adj.P.Val < fdr_cutoff & abs(de$logFC) >= logfc_cutoff
de$direction   <- ifelse(de$logFC > 0, "up", "down")     # "up" = higher in DCM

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
# A control gene removed by the expression filter would silently vanish from the join.
stopifnot(nrow(ctrl) == nrow(controls))
print(ctrl)
if (!all(ctrl$observed == ctrl$expected)) warning("Positive controls do not all move in the expected direction.")

# ---- 7. Volcano plot ----------------------------------------------------------------------
# 03-f: One dot per gene. Dashed lines mark the cutoffs
p <- ggplot(de, aes(x = logFC, y = -log10(adj.P.Val), colour = significant)) +
  geom_point(alpha = 0.4, size = 0.8) +
  geom_vline(xintercept = c(-logfc_cutoff, logfc_cutoff), linetype = "dashed") +
  geom_hline(yintercept = -log10(fdr_cutoff), linetype = "dashed") +
  scale_colour_manual(values = c("FALSE" = "grey60", "TRUE" = "red3")) +
  labs(x = "log2 fold change (DCM / NF)",
       y = "-log10 adjusted p-value",
       colour = "Significant") +
  theme_bw()

ggsave(file.path(PATHS$figures, "03_volcano.png"), p, width = 7, height = 5, dpi = 300)

checkpoint("03_de_limma_voom",
  genes_tested     = nrow(de),
  significant      = sum(de$significant),
  up_in_DCM        = sum(de$significant & de$direction == "up"),
  down_in_DCM      = sum(de$significant & de$direction == "down"),
  controls_ok      = sprintf("%d/%d", sum(ctrl$observed == ctrl$expected), nrow(ctrl)))