# Drug-target candidates in dilated cardiomyopathy

This project looks for genes in dilated cardiomyopathy (DCM) that could be targeted with drugs.

- **Differential expression:** left-ventricle RNA-seq from DCM hearts is compared with non-failing (NF) donor hearts using limma-voom.
  - Data: MAGNet consortium, GEO **GSE141910**; 166 DCM vs 166 NF.
- **Annotation:** each gene is annotated with one database, the **Open Targets Platform** (release 26.12). It provides:
  - small-molecule tractability (how druggable the gene is);
  - known drugs and their clinical stage;
  - DCM association / genetic support.
- **Output:** a ranked table and figures of DE genes with their targetability score and known drug interactions.

> **Status:** environment and data steps (00–01) are complete. Analysis steps 02–05 are
> skeletons: each `TODO` marks an analysis decision still to be made (see the decision log).

## Reproducing the analysis step by step

Every step is a separate script, run by hand **from the repository root**, in order.
Each script ends by printing a `CHECKPOINT` block. Compare it with the expected values below.

### 1. Install R

R **4.6.x** is required (developed with R 4.6.2, Bioconductor 3.24) from <https://cran.r-project.org>.
On macOS you can use `brew install --cask r` instead.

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
  R_version                        R version 4.6.2 (2026-10-29)
  Bioconductor                     3.24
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
the script again: finished files are kept, and each file is retried up to 6 times.

### 6–9. Analysis

| Step | Command | Produces |
|---|---|---|
| 6. QC and filtering | `Rscript scripts/02_qc_filter.R` | `data/processed/dge_filtered.rds`, `results/figures/02_mds_*.png` |
| 7. Differential expression | `Rscript scripts/03_de_limma_voom.R` | `results/tables/de_all.csv`, `results/figures/03_*.png` |
| 8. Open Targets annotation | `Rscript scripts/04_annotate_opentargets.R` | `results/tables/de_annotated_opentargets.csv`, `results/tables/id_loss_summary.csv` |
| 9. Ranking and figures | `Rscript scripts/05_rank_targets_figures.R` | `results/tables/final_candidate_targets.csv`, `results/figures/05_*.png` |

Expected checkpoints for steps 02–05: *to be filled in after the analysis is completed.*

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
| 02-a | Sample subset / reference level | | |
| 02-b | RNA-quality covariate (RIN vs TIN.median.) | | |
| 02-e | Expression filter thresholds | | |
| 02-g | Protein-coding restriction | | |
| 02-i | Outlier samples removed | | |
| 03-b | voom vs voomWithQualityWeights | | |
| 03-c | eBayes vs treat | | |
| 03-e | FDR / logFC cutoffs | | |
| 04-a | Handling of unmapped Ensembl IDs | | |
| 04-b | Targetability score definition | | |
| 04-c | What counts as a known drug | | |
| 04-d | DCM association use | | |
| 05-a | Final filters | | |
| 05-b | Ranking rule | | |

## Repository layout

```
scripts/          numbered pipeline steps + utils.R (paths, helpers)
data/raw/         inputs (committed ones listed in data/raw/README.md) + MANIFEST.tsv
data/processed/   intermediate files (not committed; regenerated by the scripts)
results/tables/   output tables
results/figures/  output figures
renv.lock         exact package versions
```
