# 05_rank_targets_figures.R -- final candidate drug targets: filter, rank, table, figures.
#
# Run from the repo root:   Rscript scripts/05_rank_targets_figures.R
# Input:   results/tables/de_annotated_opentargets.csv, results/tables/id_loss_summary.csv
# Output:  results/tables/final_candidate_targets.csv,
#          results/figures/05_volcano_tractable.png, 05_candidates.png, 05_gene_funnel.png
#
# SKELETON: replace each stop("TODO ...") with your code; record decisions in the README.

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
# TODO 05-a: Decide the filters, applied in order, and keep the count after each one
#   (for the gene-count chart). Candidates:
#     - significant DE (from step 03)
#     - direction (e.g. only genes UP in DCM, if you want inhibitor targets; or both,
#       matched to drug action type)
#     - targetability score >= threshold (step 04-b)
#     - heart relevance: DCM association / genetic support (04-d) and/or expressed in LV
#       (e.g. AveExpr above some level)
filter_steps <- stop("TODO 05-a: apply the filters and record n genes after each step")

# ---- 2. Rank --------------------------------------------------------------------------
# TODO 05-b: Ranking rule, e.g. targetability score (desc), then known drug, then adj.P.Val,
#   or a composite score. Keep it simple enough to explain in one sentence.
final <- stop("TODO 05-b: rank the candidates")

# ---- 3. Final table -------------------------------------------------------------------
# TODO 05-c: Choose the columns, e.g.
#   rank, gene_id, approvedSymbol, logFC, adj.P.Val, direction, sm_best_bucket, sm_score,
#   known_drug (Y/N), n_drugs, example drugs, DCM association score.
final_table <- stop("TODO 05-c: select and order the final table columns")
write_csv(final_table, file.path(PATHS$tables, "final_candidate_targets.csv"))

# ---- 4. Figures (fixed sizes so re-runs give identical images) --------------------------
# TODO 05-d: Volcano plot of all DE genes, tractable genes highlighted, top candidates
#   labelled with ggrepel::geom_text_repel().
#   ggsave(file.path(PATHS$figures, "05_volcano_tractable.png"), p, width = 7, height = 5, dpi = 300)
stop("TODO 05-d: tractability volcano plot")

# TODO 05-e: Candidate dot plot: one row per final gene (ordered by rank), x = logFC,
#   size = -log10(adj.P.Val), colour = known drug (yes/no) or tractability bucket.
#   ggsave(file.path(PATHS$figures, "05_candidates.png"), p, width = 7, height = 6, dpi = 300)
stop("TODO 05-e: candidate dot plot")

# TODO 05-f: Gene-count chart: genes tested -> significant -> mapped to OT -> tractable ->
#   final (from filter_steps and id_loss), as a bar chart.
#   ggsave(file.path(PATHS$figures, "05_gene_funnel.png"), p, width = 7, height = 4, dpi = 300)
stop("TODO 05-f: gene-count chart")

checkpoint("05_rank_targets_figures",
  final_candidates  = nrow(final_table),
  with_known_drug   = "fill in once your columns are defined",
  top_5             = paste(head(final_table[[3]], 5), collapse = ", "))
