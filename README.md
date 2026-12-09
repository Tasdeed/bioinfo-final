# Drug-target candidates in dilated cardiomyopathy

This project looks for genes in dilated cardiomyopathy (DCM) that could be targeted with drugs.

- **Differential expression:** left-ventricle RNA-seq from DCM hearts is compared with non-failing (NF) donor hearts using limma-voom.
  - Data: MAGNet consortium, GEO **GSE141910**; 166 DCM vs 166 NF.
- **Annotation:** each gene is annotated with one database, the **Open Targets Platform** (release 26.12). It provides:
  - small-molecule tractability (how druggable the gene is);
  - known drugs and their clinical stage;
  - DCM association / genetic support.
- **Output:** a ranked table and figures of DE genes with their targetability score and known drug interactions.

## Main result figure

The volcano plot of all annotated genes is the main display of the results:
[`results/figures/05_volcano_tractable.png`](results/figures/05_volcano_tractable.png)
(made by `scripts/05_rank_targets_figures.R`).

![Volcano plot with tractable candidate targets highlighted](results/figures/05_volcano_tractable.png)

- Each dot is a protein-coding gene; x = log2 fold change (DCM / NF), y = -log10 adjusted p-value.
- Red = the final candidates: significant, up in DCM and small-molecule tractable (Open Targets score of 4 or more).
- Blue = other significant genes (including down-regulated ones); grey = not significant.
- The ten top-ranked candidates are labelled. The full ranked list is in
  [`results/tables/final_candidate_targets.csv`](results/tables/final_candidate_targets.csv).

## Reproducing the analysis step by step

Every step is a separate script, run by hand **from the repository root**, in order.
Each script ends by printing a `CHECKPOINT` block. Compare it with the expected values below


NOTE: STEP 3 CAN TAKE 20+ MINUTES ON COCALC. Files needed for later (if unable to run step 3) steps are located in /home/user/P00_Final_Project_Data/bioinfo-final/results/tables/de_all.csv. 


Other outputs for that step (not needed for later steps) are located in /home/user/P00_Final_Project_Data/bioinfo-final/results/figures/03_volcano.png, /home/user/P00_Final_Project_Data/bioinfo-final/results/figures/03_voom_mean_variance.png, and /home/user/P00_Final_Project_Data/bioinfo-final/data/processed. 

### 1. Install R

R **4.5.x** is required (developed and locked with R 4.5.2, Bioconductor 3.22), the version used on CoCalc. Get it from <https://cran.r-project.org>.
On macOS you can use `brew install --cask r`, but that installs the newest R, so use the CRAN installer for 4.5.2.

### 2. Get the code

```sh
git clone <this-repository-url>
cd <repository-folder>
```

### 3. Install the exact package versions

```sh
Rscript -e 'renv::restore()'
```

[renv](https://rstudio.github.io/renv/) installs the versions recorded in `renv.lock` into a
project-local library, so your other R projects are not affected. The first R session in this
folder installs renv itself if needed.

### 4. Check the environment

```sh
Rscript scripts/00_setup.R
```

Expected checkpoint:

```
  R_version                        R version 4.5.2 (2025-10-31)
  Bioconductor                     3.22
  renv_synchronized                TRUE
  packages_loaded                  11/11
```

### 5. Get and verify the input data

```sh
Rscript scripts/01_download_data.R
```

In a fresh clone, this downloads the Open Targets tables (about 37 MB) and verifies every file
against the SHA-256 hashes in `data/raw/MANIFEST.tsv`. The MAGNet counts and the other small
inputs are already in the repository (see [data/raw/README.md](data/raw/README.md)).

Expected checkpoint:

```
  counts_genes_x_samples           57773 x 366
  etiology                         DCM=166 HCM=28 NF=166 PPCM=6
  geo_samples_matched              366/366 (etiology agrees)
  ot_target_rows                   78733
  ot_tractability_rows             528332
  ot_clinical_target_rows          17280
  dcm_association_rows             25461
  dcm_disease_ids                  81
  files_downloaded                 6        (0 when you run it again)
  files_verified_local             4        (10 when you run it again)
```

If an Open Targets download fails (the EBI server sometimes refuses connections), just run
the script again: finished files are kept, and each file is retried up to 6 times. (max 5-10min)

### 6–9. Analysis

| Step | Command | Produces |
|---|---|---|
| 6. QC and filtering | `Rscript scripts/02_qc_filter.R` | `data/processed/dge_filtered.rds`, `results/figures/02_mds_*.png` |
| 7. Differential expression | `Rscript scripts/03_de_limma_voom.R` | `results/tables/de_all.csv`, `results/figures/03_*.png` |
| 8. Open Targets annotation | `Rscript scripts/04_annotate_opentargets.R` | `results/tables/de_annotated_opentargets.csv`, `results/tables/id_loss_summary.csv` |
| 9. Ranking and figures | `Rscript scripts/05_rank_targets_figures.R` | `results/tables/final_candidate_targets.csv`, `results/figures/05_*.png` |

**Run time:** steps 02, 04 and 05 take seconds to a few minutes. Step 03 depends on the machine: about 100 seconds on a MacBook (Apple Silicon) with R 4.5.2, but 20+ minutes on CoCalc.
(With newer limma/edgeR from R 4.6 / Bioconductor 3.24, step 03 took about 23 minutes and the numbers below
differed, e.g. 19,085 genes kept. Use R 4.5.x with the committed `renv.lock` to match them.)

Expected checkpoints:

**Step 02**
```
  samples                          332
  DCM_NF                           166 / 166
  genes_in_counts                  57773
  genes_kept                       17092
  quality_covariate                TIN.median.
  lib_size_range_M                 3.4 - 39.8
```

**Step 03**
```
  genes_tested                     17092
  significant                      2051
  up_in_DCM                        1290
  down_in_DCM                      761
  controls_ok                      5/5
```

**Step 04**
```
  de_genes_in                      17092
  genes_annotated                  13798
  ensembl_ids_lost                 591
  ADRB1_ACE_approved_SM            yes
```
ID loss: 17,092 DE genes → 16,501 mapped to Open Targets (591 lost, 3.5%) → 13,798 protein-coding
(2,703 non-coding or unannotated removed, 16.4% of mapped).

**Step 05**
```
  final_candidates                 246
  with_known_drug                  116
  with_dcm_evidence                142
  novel_no_evidence                104
  top_5                            ESR1, PDE5A, ACE, KCNC4, SLC6A1
  enrichment_OR                    2.11
  enrichment_p                     0.107
```
Gene funnel: 17,092 tested → 16,501 in Open Targets → 13,798 protein-coding → 1,569 significant →
933 up in DCM → 246 small-molecule tractable.

## Data

| Input | Source | Size |
|---|---|---|
| Raw gene counts (57,773 Ensembl v75 genes × 366 samples) | MAGNet consortium (GSE141910), committed as `data/raw/magnet/Counts.csv.gz` | 12.9 MB |
| Sample metadata (etiology, age, sex, race, RIN/TIN, library pool) | MAGNet `phenoData.csv` | 0.05 MB |
| Open Targets target, tractability, clinical-target, drug and disease tables | Open Targets Platform 26.12 | about 37 MB, downloaded by step 01 |
| DCM associations (overall and per evidence type, 25,461 rows) | Open Targets 26.12, filtered to DCM + 81 subtypes | 2.6 MB, committed |

GEO only provides normalized values. Raw counts are needed for voom, so they come from the MAGNet
repository; see [data/raw/README.md](data/raw/README.md) for details and attribution.

## Methods summary

1. **Samples:** DCM and NF left ventricle; HCM and PPCM samples are excluded.
2. **Model:** limma-voom with `~ etiology + age + sex + race + RNA quality + library pool`.
   P-values are adjusted with Benjamini–Hochberg FDR.
3. **Annotation:** genes are matched by Ensembl gene ID to Open Targets.
   - The counts use Ensembl release 75; Open Targets uses the current Ensembl release.
   - Genes whose IDs were retired since then are counted and listed (`results/tables/id_loss_*.csv`).
4. **Scoring:** small-molecule tractability bucket → targetability score; known drugs from
   Open Targets clinical-target data; DCM association from Open Targets.

## Decision log

| ID | Decision | Choice | Reason |
|---|---|---|---|
| — | Annotation database | Open Targets 26.12 | One database (course guidance); covers tractability, known drugs and DCM genetic support, keyed by Ensembl ID |
| — | Model covariates | age, sex, race, RNA quality, library pool | Known confounders; DCM patients and donors differ in age/sex/race mix |
| 02-a | Sample subset / reference level | DCM and NF only (332 samples); NF is the reference level | HCM and PPCM are out of scope; positive coefficient = higher in DCM |
| 02-b | RNA-quality covariate (RIN vs TIN.median.) | TIN.median. | No missing values; RIN is missing for 6 samples |
| 02-e | Expression filter thresholds | `filterByExpr` defaults (min.count 10, min.total.count 15) | Standard edgeR recommendation; keeps 17,092 of 57,773 genes |
| 02-g | Protein-coding restriction | Applied in step 04 (after the Open Targets join), not in step 02 | Biotype comes from Open Targets; non-coding genes cannot be drugged as protein targets |
| 02-i | Outlier samples removed | None | MDS plots showed no clear outliers |
| 03-b | voom vs voomWithQualityWeights | `voomLmFit(sample.weights = TRUE)` | limma's recommended replacement; down-weights noisy samples. Takes about 100 s on a local Apple Silicon Mac and 20+ min on CoCalc (R 4.5.2); about 23 min with limma 4.0 on R 4.6 |
| 03-c | eBayes vs treat | `eBayes`, with the fold-change cutoff applied afterwards | Standard moderated test; threshold set in 03-e |
| 03-e | FDR / logFC cutoffs | BH FDR < 0.05 and abs(log2FC) ≥ log2(1.5) | Set before looking at results. The fold-change rule removes many highly significant but small effects (2,051 significant genes) |
| 04-a | Handling of unmapped Ensembl IDs | Counted and listed, then dropped; non-protein-coding genes also dropped | 591 IDs (3.5%) have no Open Targets match (likely retired since Ensembl v75); drugs target proteins |
| 04-b | Targetability score definition | Best true small-molecule bucket, 8 (Approved Drug) down to 1 (Druggable Family), 0 = none | Small-molecule modality only; ordinal evidence strength from Open Targets |
| 04-c | What counts as a known drug | Any drug-target pair at a stage in APPROVAL … PRECLINICAL | WITHDRAWAL and UNKNOWN excluded; action types attached from mechanism-of-action data |
| 04-d | DCM association use | Max score across DCM and its 81 subtypes, kept as columns (genetic and overall), not a filter | Genetic evidence is sparse (227 of 13,798 genes), so filtering would remove most candidates |
| 05-a | Final filters | Significant, up in DCM, small-molecule score ≥ 4 | Small-molecule drugs are mostly inhibitors, so up-regulated targets are the simple case (down-regulated genes, where agonists could help, are not considered); cutoff at the middle of the 0–8 scale |
| 05-b | Ranking rule | Targetability score, then DCM genetic score, then adjusted p-value; DCM evidence kept as a Y/N flag, not a filter | Keeps novel candidates with no DCM link in Open Targets (104 of 246) alongside supported ones (142) |
| 05-c | Enrichment test | Fisher's exact test: significant genes with vs without DCM genetic support, tractable (score ≥ 4) or not | Tests whether genetic support is linked to tractability: 11/23 vs 468/1,546 tractable, OR 2.11, p = 0.107. Not significant (a weak trend only); just 23 genes in the group |

## Repository layout

```
scripts/          numbered pipeline steps + utils.R (paths, helpers)
data/raw/         inputs (committed ones listed in data/raw/README.md) + MANIFEST.tsv
data/processed/   intermediate files (not committed; regenerated by the scripts)
results/tables/   output tables
results/figures/  output figures
renv.lock         exact package versions
```
