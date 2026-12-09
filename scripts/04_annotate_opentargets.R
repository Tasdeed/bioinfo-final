# 04_annotate_opentargets.R -- annotate DE genes with Open Targets (release 26.12):
# gene symbol/biotype, small-molecule tractability, known drugs, DCM association.
#
# Run from the repo root:   Rscript scripts/04_annotate_opentargets.R
# Input:   results/tables/de_all.csv (step 03), data/raw/opentargets/* (step 01)
# Output:  results/tables/de_annotated_opentargets.csv, results/tables/id_loss_summary.csv,
#          results/tables/id_loss_<step>.csv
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
# 04-a: Join DE genes to the target table, then keep only mapped protein-coding genes
# Non-coding genes are dropped because drugs target proteins
loss <- list()
annot <- left_join(de, target, by = c(gene_id = "id"))
loss[[1]] <- report_id_loss(de$gene_id, intersect(de$gene_id, target$id), "DE genes -> OT target")

ids_before_biotype <- annot$gene_id[!is.na(annot$approvedSymbol)]   # only genes that mapped in step 1
annot <- annot[annot$biotype %in% "protein_coding", ]    # %in% is FALSE for missing biotypes
loss[[2]] <- report_id_loss(ids_before_biotype, annot$gene_id, "OT target -> protein-coding")

# ---- 2. Small-molecule (SM) tractability -> targetability score ------------------------
# From strongest to weakest evidence:
sm_buckets <- c("Approved Drug", "Advanced Clinical", "Phase 1 Clinical",
                "Structure with Ligand", "High-Quality Ligand", "High-Quality Pocket",
                "Med-Quality Pocket", "Druggable Family")

# 04-b: Score = strength of the best TRUE small-molecule bucket (8 = Approved Drug ... 1 = Druggable
# Family, 0 = none). Only small molecules count
cat("SM categories found in the data (should match sm_buckets):\n")
print(unique(tract$category[tract$modality == "SM"]))

sm_true <- tract[tract$modality == "SM" & tract$value, ]
sm_true <- sm_true[sm_true$category %in% sm_buckets, ]
sm_true$sm_score <- length(sm_buckets) - match(sm_true$category, sm_buckets) + 1

sm_score <- sm_true |>
  group_by(targetId) |>
  summarise(sm_score = max(sm_score))
sm_score$sm_best_bucket <- sm_buckets[length(sm_buckets) - sm_score$sm_score + 1]

# ---- 3. Known drugs ---------------------------------------------------------------------
# 04-c: A "known drug" is any drug-target pair with a stage in stage_order
# WITHDRAWAL and UNKNOWN are left out
stage_order <- c("APPROVAL", "PHASE_4", "PREAPPROVAL", "PHASE_3", "PHASE_2_3",
                 "PHASE_2", "PHASE_1_2", "PHASE_1", "IND", "PRECLINICAL")

clin2 <- clin[clin$maxClinicalStage %in% stage_order, ]
clin2 <- left_join(clin2, drugs[, c("id", "name")], by = c(drugId = "id"))

# Action type (inhibitor, agonist, ...) per drug and target. Attach to our table eventualy to see what drugs we may have already
moa_actions <- moa |>
  unnest_longer(targets) |>
  unnest_longer(chemblIds) |>
  group_by(chemblIds, targets) |>
  summarise(action_types = paste(unique(actionType), collapse = "; "), .groups = "drop")
names(moa_actions)[names(moa_actions) == "chemblIds"] <- "drugId"
names(moa_actions)[names(moa_actions) == "targets"]   <- "targetId"
clin2 <- left_join(clin2, moa_actions, by = c("drugId", "targetId"))

known_drugs <- clin2 |>
  group_by(targetId) |>
  summarise(
    n_drugs      = n_distinct(drugId),
    best_stage   = stage_order[min(match(maxClinicalStage, stage_order))],
    drug_names   = paste(head(unique(name[!is.na(name)]), 5), collapse = "; "),
    action_types = paste(unique(na.omit(action_types)), collapse = "; ")
  )

# ---- 4. DCM association / genetic support ---------------------------------------------------
# 04-d: Take the highest score across DCM and all its subtypes. "dcm_genetic_score" is
# genetic evidence only and the overall score is combined with other columns (not extracted here)
print(names(assoc))

genetic <- assoc[assoc$aggregationType == "datatypeId" & assoc$aggregationValue == "genetic_association", ]
overall <- assoc[assoc$aggregationType == "overall", ]

dcm_genetic <- genetic |> group_by(targetId) |> summarise(dcm_genetic_score = max(associationScore))
dcm_overall <- overall |> group_by(targetId) |> summarise(dcm_overall_score = max(associationScore))
dcm_support <- full_join(dcm_genetic, dcm_overall, by = "targetId")

# ---- 5. Combine and save ----------------------------------------------------------------------
# 04-e: Left joins keep every gene, so no genes are lost here. Missing means "no data":
# score 0, bucket "none", no drugs
annotated <- annot |>
  left_join(sm_score,    by = c(gene_id = "targetId")) |>
  left_join(known_drugs, by = c(gene_id = "targetId")) |>
  left_join(dcm_support, by = c(gene_id = "targetId")) |>
  replace_na(list(sm_score = 0, sm_best_bucket = "none", n_drugs = 0,
                  dcm_genetic_score = 0, dcm_overall_score = 0))
annotated$has_known_drug <- annotated$n_drugs > 0

id_loss <- bind_rows(loss)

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
  ensembl_ids_lost      = id_loss$n_lost[1],
  ADRB1_ACE_approved_SM = "yes")