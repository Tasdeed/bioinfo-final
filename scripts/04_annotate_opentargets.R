# 04_annotate_opentargets.R -- annotate DE genes with Open Targets (release 26.12):
# gene symbol/biotype, small-molecule tractability, known drugs, DCM association.
#
# Run from the repo root:   Rscript scripts/04_annotate_opentargets.R
# Input:   results/tables/de_all.csv (step 03), data/raw/opentargets/* (step 01)
# Output:  results/tables/de_annotated_opentargets.csv, results/tables/id_loss_summary.csv,
#          results/tables/id_loss_<step>.csv
#
# SKELETON: replace each stop("TODO ...") with your code; record decisions in the README.
# Also implement report_id_loss() in scripts/utils.R (TODO utils-a) before running this.
# Always read OT tables with read_ot() (see the warning in scripts/utils.R).

source("scripts/utils.R")
suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(readr)
})

de <- read_csv(file.path(PATHS$tables, "de_all.csv"), show_col_types = FALSE)

# ---- Open Targets tables (all keyed by current Ensembl gene ID) ---------------------
target <- read_ot("target", c("id", "approvedSymbol", "approvedName", "biotype"))
tract  <- read_ot("target_tractability")            # targetId, modality, category, value
clin   <- read_ot("clinical_target", c("drugId", "targetId", "maxClinicalStage"))
drugs  <- read_ot("drug_molecule", c("id", "name", "drugType", "maximumClinicalStage"))
moa    <- read_ot("drug_mechanism_of_action", c("chemblIds", "targets", "mechanismOfAction", "actionType"))
assoc  <- read_tsv(file.path(PATHS$ot, "dcm_associations.tsv"), show_col_types = FALSE)

# ---- 1. Map DE genes to Open Targets targets -----------------------------------------
# TODO 04-a: left_join(de, target, by = c(gene_id = "id")) and log the mapping loss:
#     loss <- list()
#     loss[[1]] <- report_id_loss(de$gene_id, intersect(de$gene_id, target$id), "DE genes -> OT target")
#   Genes lost here are mostly Ensembl v75 (2014) IDs that were retired or merged since.
#   Decide whether to drop them or keep them with empty annotations, and whether to
#   restrict to biotype == "protein_coding" here (if you didn't in step 02).
annot <- stop("TODO 04-a: join DE results to the OT target table and report ID loss")

# ---- 2. Small-molecule (SM) tractability -> targetability score ------------------------
# `tract` has one row per (targetId, modality, category) with value TRUE/FALSE.
# SM categories in release 26.12, from strongest to weakest evidence:
sm_buckets <- c("Approved Drug", "Advanced Clinical", "Phase 1 Clinical",
                "Structure with Ligand", "High-Quality Ligand", "High-Quality Pocket",
                "Med-Quality Pocket", "Druggable Family")
# TODO 04-b: Define the targetability score. Options:
#   - ordinal: score of the best TRUE bucket (e.g. 8 = Approved Drug ... 1 = Druggable Family, 0 = none)
#   - tiers: clinical (first 3) / discovery precedence (next 3) / predicted (last 2) / none
#   - count of TRUE SM buckets
#   Also decide whether other modalities (AB = antibody, PR = PROTAC, OC = other clinical)
#   should count; the proposal focuses on small molecules.
#   Result: one row per targetId with sm_best_bucket and sm_score.
sm_score <- stop("TODO 04-b: compute the small-molecule targetability score per target")

# ---- 3. Known drugs ---------------------------------------------------------------------
# `clin`: one row per (drug, target) with maxClinicalStage in
#   APPROVAL, PHASE_4, PREAPPROVAL, PHASE_3, PHASE_2_3, PHASE_2, PHASE_1_2, PHASE_1,
#   IND, PRECLINICAL, WITHDRAWAL, UNKNOWN.
# `drugs`: drug names (join clin$drugId to drugs$id).
# `moa`: actionType per drug and target (INHIBITOR, AGONIST, ...). Both are list columns;
#   unnest them (tidyr::unnest_longer) before joining.
# TODO 04-c: Summarise per targetId: whether any known drug exists (and which stages count
#   as "known": e.g. drop WITHDRAWAL/UNKNOWN?), number of drugs, best stage, a short list of
#   drug names, and optionally the action types. Action type matters: for a gene that is UP
#   in DCM you would want an inhibitor/antagonist, for a DOWN gene an agonist/activator.
known_drugs <- stop("TODO 04-c: summarise known drugs per target")

# ---- 4. DCM association / genetic support ---------------------------------------------------
# `assoc`: Open Targets direct associations for DCM (MONDO_0005021) and its 81 subtypes
#   (e.g. "dilated cardiomyopathy 1A"). aggregationType "overall" = overall score;
#   "datatypeId" rows give one score per evidence type in aggregationValue
#   (genetic_association, literature, animal_model, rna_expression, known_drug, ...).
# TODO 04-d: Decide: parent term only, or max across subtypes? Overall score, or
#   genetic_association only (the "genetic support" in the proposal)? Used as a filter in
#   step 05, or only reported as a column? Result: one row per targetId.
dcm_support <- stop("TODO 04-d: summarise DCM association per target")

# ---- 5. Combine and save ----------------------------------------------------------------------
# TODO 04-e: Join sm_score, known_drugs and dcm_support onto `annot` (one row per DE gene),
#   calling report_id_loss() where genes can drop out, and fill "no data" with 0 / FALSE
#   where that is the right meaning. Then build the loss summary:
#     id_loss <- bind_rows(loss)
annotated <- stop("TODO 04-e: combine annotations into one table")
id_loss   <- stop("TODO 04-e: combine the report_id_loss() rows")

stopifnot(nrow(annotated) == length(unique(annotated$gene_id)))   # one row per gene
write_csv(annotated, file.path(PATHS$tables, "de_annotated_opentargets.csv"))
write_csv(id_loss,   file.path(PATHS$tables, "id_loss_summary.csv"))

# ---- 6. Join sanity check -------------------------------------------------------------------------
# ADRB1 (beta-blockers) and ACE (ACE inhibitors) are approved small-molecule targets.
# They need not be DE, so this checks the OT tables directly.
pos <- tract |>
  filter(targetId %in% c("ENSG00000043591", "ENSG00000159640"), modality == "SM",
         category == "Approved Drug", value)
stopifnot(nrow(pos) == 2)

checkpoint("04_annotate_opentargets",
  de_genes_in           = nrow(de),
  genes_annotated       = nrow(annotated),
  ensembl_ids_lost      = id_loss[[2]][1],   # adjust to the column names you return
  ADRB1_ACE_approved_SM = "yes")
