# 05_rank_targets_figures.R -- final candidate drug targets: filter, rank, table, figures.
#
# Run from the repo root:   Rscript scripts/05_rank_targets_figures.R
# Input:   results/tables/de_annotated_opentargets.csv, results/tables/id_loss_summary.csv
# Output:  results/tables/final_candidate_targets.csv, results/tables/enrichment_test.csv,
#          results/figures/05_volcano_tractable.png, 05_candidates.png, 05_gene_funnel.png

source("scripts/utils.R")
suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(ggplot2)
  library(ggrepel)
})
set.seed(1)

annotated <- read_csv(file.path(PATHS$tables, "de_annotated_opentargets.csv"), show_col_types = FALSE)
id_loss   <- read_csv(file.path(PATHS$tables, "id_loss_summary.csv"), show_col_types = FALSE)

# ---- 1. Final filters --------------------------------------------------------------
# 05-a: Filters, in order: significant -> up in DCM -> small-molecule tractable
# Up only, because small-molecule drugs are mostly inhibitors and for simplicity here
# sm score from open targets, in the middle of their scale (0-8)
sm_score_cutoff <- 4

stopifnot(nrow(annotated) == id_loss$n_kept[2])    # step 04 output matches the ID-loss table

significant <- annotated[annotated$significant, ]
up_genes    <- significant[significant$direction == "up", ]
tractable   <- up_genes[up_genes$sm_score >= sm_score_cutoff, ]

filter_steps <- data.frame(
  step = c("DE genes tested", "Mapped to Open Targets", "Protein-coding",
           "Significant", "Up in DCM", "Small-molecule tractable"),
  n_genes = c(id_loss$n_before[1], id_loss$n_kept[1], id_loss$n_kept[2],
              nrow(significant), nrow(up_genes), nrow(tractable))
)
print(filter_steps)
stopifnot(nrow(tractable) > 0)

# ---- 2. Rank --------------------------------------------------------------------------
# 05-b: Rank by small-molecule targetability, then DCM genetic support, then significance.
final <- tractable[order(-tractable$sm_score, -tractable$dcm_genetic_score, tractable$adj.P.Val), ]
final$rank <- seq_len(nrow(final))

# ---- 3. Final table -------------------------------------------------------------------
# 05-c: One row per candidate gene.
final$known_drug <- ifelse(final$has_known_drug, "Y", "N")
# Flag, not a filter: genes with no DCM evidence in Open Targets stay in as novel candidates
final$dcm_evidence <- ifelse(final$dcm_overall_score > 0, "Y", "N")
final_table <- final[, c("rank", "gene_id", "approvedSymbol", "logFC", "adj.P.Val", "direction",
                         "sm_best_bucket", "sm_score", "known_drug", "n_drugs", "drug_names",
                         "best_stage", "action_types", "dcm_genetic_score", "dcm_overall_score",
                         "dcm_evidence")]
write_csv(final_table, file.path(PATHS$tables, "final_candidate_targets.csv"))

# ---- 4. Figures (fixed sizes so re-runs give identical images) --------------------------
# 05-d: Volcano of all annotated genes, sig and top 10 labeled
annotated$category <- ifelse(annotated$significant & annotated$direction == "up" &
                               annotated$sm_score >= sm_score_cutoff,
                             "Significant + tractable",
                             ifelse(annotated$significant, "Significant", "Not significant"))
top10 <- head(final_table, 10)

p <- ggplot(annotated, aes(x = logFC, y = -log10(adj.P.Val), colour = category)) +
  geom_point(alpha = 0.4, size = 0.8) +
  geom_text_repel(data = top10, aes(x = logFC, y = -log10(adj.P.Val), label = approvedSymbol),
                  inherit.aes = FALSE, size = 3, max.overlaps = Inf,
                  min.segment.length = 0, segment.color = "black", segment.size = 0.3,
                  box.padding = 1.2, point.padding = 0.3, force = 8, max.iter = 100000,
                  nudge_y = 6, seed = 1) +
  scale_colour_manual(values = c("Not significant" = "grey70", "Significant" = "steelblue",
                                 "Significant + tractable" = "red3")) +
  labs(x = "log2 fold change (DCM / NF)", y = "-log10 adjusted p-value", colour = NULL) +
  theme_bw()
ggsave(file.path(PATHS$figures, "05_volcano_tractable.png"), p, width = 7, height = 5, dpi = 300)

# 05-e: Dot plot of the top 25 candidates
top25 <- head(final_table, 25)
top25$approvedSymbol <- factor(top25$approvedSymbol, levels = rev(top25$approvedSymbol))

p <- ggplot(top25, aes(x = logFC, y = approvedSymbol, size = -log10(adj.P.Val), colour = dcm_evidence)) +
  geom_point() +
  scale_colour_manual(values = c("N" = "grey50", "Y" = "red3")) +
  labs(x = "log2 fold change (DCM / NF)", y = NULL,
       size = "-log10 adj. p-value", colour = "DCM evidence\nin Open Targets") +
  theme_bw()
ggsave(file.path(PATHS$figures, "05_candidates.png"), p, width = 7, height = 6, dpi = 300)

# 05-f: Bar chart of how many genes remain after each step
p <- ggplot(filter_steps, aes(x = n_genes, y = factor(step, levels = rev(step)))) +
  geom_col(fill = "steelblue") +
  geom_text(aes(label = n_genes), hjust = -0.1) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.15))) +
  labs(x = "Number of genes", y = NULL) +
  theme_bw()
ggsave(file.path(PATHS$figures, "05_gene_funnel.png"), p, width = 7, height = 4, dpi = 300)

# Added an enrichment test with the fisher test for my hypothesis
# Compare significant genes with vs without DCM genetic support (background = significant genes only)
sig          <- annotated[annotated$significant, ]
in_group     <- factor(sig$dcm_genetic_score > 0, levels = c(TRUE, FALSE))
is_tractable <- factor(sig$sm_score >= sm_score_cutoff, levels = c(TRUE, FALSE))
counts_2x2   <- table(in_group = in_group, tractable = is_tractable)
print(counts_2x2)

ft <- fisher.test(counts_2x2)
enrichment <- data.frame(
  n_group               = sum(in_group == TRUE),
  n_group_tractable     = counts_2x2["TRUE", "TRUE"],
  n_group_tractable_up  = sum(sig$dcm_genetic_score > 0 & sig$sm_score >= sm_score_cutoff &
                              sig$direction == "up"),
  frac_tractable_group  = counts_2x2["TRUE", "TRUE"] / sum(counts_2x2["TRUE", ]),
  frac_tractable_rest   = counts_2x2["FALSE", "TRUE"] / sum(counts_2x2["FALSE", ]),
  odds_ratio            = unname(ft$estimate),
  p_value               = ft$p.value
)
print(enrichment)
write_csv(enrichment, file.path(PATHS$tables, "enrichment_test.csv"))

checkpoint("05_rank_targets_figures",
  final_candidates  = nrow(final_table),
  with_known_drug   = sum(final_table$known_drug == "Y"),
  with_dcm_evidence = sum(final_table$dcm_evidence == "Y"),
  novel_no_evidence = sum(final_table$dcm_evidence == "N"),
  top_5             = paste(head(final_table$approvedSymbol, 5), collapse = ", "),
  enrichment_OR     = signif(enrichment$odds_ratio, 3),
  enrichment_p      = signif(enrichment$p_value, 3))