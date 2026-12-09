# Plan: DCM drug-target pipeline (GSE141910 → limma-voom → Open Targets), reproducible R repo for GitHub

## Context
Bioinformatics final project (empty folder `/Users/tasdid/BioInfo Final Project`). The goal is to find druggable genes in dilated cardiomyopathy (DCM). The pipeline runs a limma-voom DE analysis of DCM vs non-failing (NF) left ventricle, annotates the genes with **one** database (the professor's advice), and produces a table and figure. They show DE stats, a small-molecule targetability score, and known drugs for each gene.

**The repo will be public on GitHub, and a person must be able to rerun it step by step from a fresh clone.** That means:
- The fragile inputs are committed.
- Package versions are pinned.
- Each step is a script run by hand, with documented expected checkpoints.

Decisions already made by the user:
- **Annotation DB: Open Targets.**
- **Claude's role: skeletons with TODOs.** I write the setup and data download in full. Analysis scripts are stubs, and every analysis decision is left as a `TODO` for the user.
- **Format:** numbered R scripts.
- **Covariates:** `~ etiology + age + sex + race + RNA-quality + library pool`.

Facts checked while planning (Dec 2026):
- **GEO GSE141910 per-sample files are normalized log2 values, not counts**, so they can't be used with voom.
  - Raw integer counts come from the depositing lab's MAGNet repo (github.com/mpmorley/MAGNet): `Counts.csv` on Dropbox (`.../i5dthgl5c5ij5gd/Counts.csv?dl=1`) plus `phenoData.csv`.
  - Gene IDs are unversioned Ensembl v75.
  - Sample groups: 166 DCM, 166 NF, 28 HCM, 6 PPCM.
  - Metadata columns: `sample_name, etiology, gender, race, age, RIN, TIN.median., Library.Pool, LVEF, …`.
- **Open Targets release 26.12 offers Parquet bulk files** at `https://ftp.ebi.ac.uk/pub/databases/opentargets/platform/26.12/output/<dataset>/`. EBI keeps past releases there.
- **The ID-loss check now applies to Ensembl versions.** Ensembl v75 IDs retired before Open Targets' current Ensembl won't join. The proposal's Entrez/DGIdb step is no longer needed.
- **R is not installed** on this Mac (arm64), and the folder is not a git repo yet.

## Inputs, sizes, and what goes in git (measured 2026-12-08)
| Input | Source | Size | In git? |
|---|---|---|---|
| Raw counts → `data/raw/magnet/Counts.csv.gz` | MAGNet Dropbox (fragile) | 52.6 MB raw / **12.9 MB gz** | **Yes** |
| `phenoData.csv` | MAGNet GitHub, pinned commit | 0.05 MB | **Yes** |
| GEO series matrix (sample ID provenance) | GEO FTP | 0.02 MB | **Yes** |
| OT `target`, `target_tractability`, `clinical_target`, `drug_mechanism_of_action`, `drug_molecule`, `disease` | OT 26.12 FTP (archived by EBI) | about 37 MB total | No: re-downloaded by step 01 and checked against the hashes in MANIFEST |
| OT `association_overall_direct` (64 parts, about 318 MB) → `dcm_associations.parquet` | OT 26.12 | <1 MB after filtering | **Yes, only the DCM subset.** Cloners skip the 318 MB download |
| GEO `RAW.tar` (normalized) | GEO | 57 MB | Not downloaded |
| Raw sequencing reads (the GB/TB-scale data) | SRA SRP237337: 366 paired-end HiSeq 2500 runs | **about 1.5 TB** (about 4.2 GB/run, 4.4 Tbases) | Not downloaded. The README cites it as the upstream source of the counts |

- **Why the counts are only 53 MB:**
  - `Counts.csv` is a gene × sample summary: 57,773 genes × 366 samples, about 21M integers.
  - MAGNet made it from the SRA reads with STAR on hg19 + Ensembl v75.
- **Re-aligning the 1.5 TB of reads is out of scope.** It needs cluster-scale compute and storage. The README will say this, so readers know the counts are the authors' processed output, not something this repo regenerated.

- The repo ends up holding about 14 MB of data, well under GitHub's 50 MB per-file warning.
- **Attribution:** `data/raw/README.md` credits MAGNet/GSE141910 and Open Targets, gives the source URLs, and says the committed files are unmodified copies apart from gzip.

## Reproducibility design
- **`renv`** with Bioconductor enabled pins every package version in `renv.lock`. The README records the R version used.
- **Write-once `data/raw/` with checksums.**
  - `MANIFEST.tsv` lists file, source URL, release/commit, date, bytes, and SHA-256 for each input.
  - Step 01 skips any file that exists and verifies its hash. Missing files are fetched and then verified.
  - The counts hash of the original Dropbox bytes is hard-coded: `0bdc6853b86e11396eff26c9e3a05ac00f32df7aa21c264e26b222edbc3b6d06`.
  - Because the counts are committed, a clone never needs Dropbox.
- **One script per step, run by hand in order.** Each script:
  - reads only `data/raw/` or the previous step's output in `data/processed/`;
  - uses relative paths from `scripts/utils.R`, run from the repo root;
  - calls `set.seed()` where any step is random;
  - ends with a printed **CHECKPOINT** block (counts, dimensions, key numbers) that matches the "expected output" listed for that step in the README.
- **Git tracking:**
  - Tracked: `results/tables/*.csv`, `results/figures/*.png`, and `results/sessionInfo.txt`, so readers can see the results without running anything.
  - Ignored via `.gitignore`: `data/processed/`, the downloaded OT Parquet files, `renv/library/`, and `.Rhistory`/`.RData`.
- **README.md** (repo landing page):
  - What the project does.
  - A data provenance table.
  - Numbered steps: install R → clone → `renv::restore()` → `Rscript scripts/01_…` … `05_…`, each with its expected checkpoint and output files.
  - The decision log, i.e. the user's TODO answers with rationale.
  - How to cite the data.
- **Git:** I run `git init` and create `.gitignore`. Committing, creating the GitHub repo, and pushing wait for the user's go-ahead.

## Project layout
```
BioInfo Final Project/
  README.md  .gitignore  renv.lock  .Rprofile  renv/        (renv/library ignored)
  scripts/
    utils.R                        paths/constants (complete); report_id_loss() stub
    00_setup.R                     COMPLETE: renv::restore() check, create dirs, sessionInfo
    01_download_data.R             COMPLETE: fetch/verify inputs, filter DCM associations, MANIFEST
    02_qc_filter.R                 SKELETON
    03_de_limma_voom.R             SKELETON
    04_annotate_opentargets.R      SKELETON
    05_rank_targets_figures.R      SKELETON
  data/raw/{magnet,geo,opentargets}/  + data/raw/README.md + MANIFEST.tsv
  data/processed/                  (ignored)
  results/tables/  results/figures/
```

## Script contents

**Step 0: environment**
- **Done by the user:** R 4.6.2 (CRAN build, `/Library/Frameworks/R.framework`) and Bioconductor 3.24.
  - Already installed: `BiocManager, limma 4.0.0, ggplot2, jsonlite, digest, languageserver` (and `DESeq2`, not used).
- **Still missing:** `renv, edgeR, GEOquery, arrow, dplyr, tidyr, readr, ggrepel`.
- **I run:**
  1. `install.packages("renv")`.
  2. `renv::init(bioconductor = "3.24")`, which builds a project library from the cache, the existing user library, and CRAN/Bioc binaries.
  3. Install the missing packages into the project library.
  4. `renv::snapshot()` so `renv.lock` pins them all.
- The README states "R 4.6.2, Bioconductor 3.24".

**00_setup.R (complete)**
- Checks that `renv` is active and the library matches the lockfile.
- Creates the directories and writes `results/sessionInfo.txt`.

**01_download_data.R (complete, idempotent)**
- Fetches any missing inputs and verifies all hashes as described above.
- Filters DCM associations:
  1. Looks up the DCM disease ID in OT `disease` (expected MONDO_0005021; verified by name).
  2. Downloads the association parts to a temp directory and filters them with `arrow`.
  3. Saves the subset and deletes the parts.
- Checks the data: the count matrix has 366 integer columns, IDs match phenoData, 166 DCM / 166 NF, GSM ↔ sample_name agree with the GEO matrix, and every Parquet file opens.

**02_qc_filter.R (skeleton)**
- Steps:
  1. Keep DCM and NF; check sample order with `stopifnot`.
  2. `DGEList` → `filterByExpr(group=etiology)` → TMM.
  3. MDS plots colored by etiology, pool, sex, and race.
  4. Covariate NA table.
  5. Save `data/processed/dge_filtered.rds`.
- TODOs: filter thresholds, outliers, RIN vs `TIN.median.`, and where to restrict to protein-coding genes.

**03_de_limma_voom.R (skeleton)**
- Steps:
  1. Design `~ etiology + age + gender + race + <quality> + Library.Pool` with NF as the reference.
  2. `voom` or `voomWithQualityWeights` → `lmFit` → `eBayes` or `treat`.
  3. `topTable(coef="etiologyDCM", n=Inf, adjust.method="BH")` → `results/tables/de_all.csv`.
  4. Plots: mean-variance, SA, and volcano.
- TODOs: cutoffs, `eBayes` vs `treat`, quality weights.
- Positive-control checkpoint: NPPA/NPPB up, and MYH6, SERPINA3, FCN3 down.

**04_annotate_opentargets.R (skeleton)**
- Joins `target` (symbol, biotype), the small-molecule rows of `target_tractability`, known drugs/max phase, and the DCM association score.
- `report_id_loss()` at each join prints and saves the kept/lost counts and the lost IDs.
- TODOs:
  - How to score targetability from the SM buckets. Suggested ordinal: Approved > Advanced Clinical > Phase 1 > Structure w/ Ligand > HQ Ligand > HQ Pocket > Med Pocket > Druggable Family > none.
  - Whether other modalities count.
  - Whether the DCM association is a filter or only a column.
- Output: `results/tables/de_annotated_opentargets.csv`.

**05_rank_targets_figures.R (skeleton)**
- Applies the final filters (significance, direction, score threshold, heart relevance) and ranks the genes.
- Outputs:
  - `results/tables/final_candidate_targets.csv`
  - A volcano plot with tractable genes highlighted.
  - A candidate dot plot.
  - A gene-count chart: DE → in OT → tractable → final.
- TODO: the final criteria and ranking rule.

**Skeleton style**
- Each `TODO` is a comment explaining the choice and its options, followed by `stop("TODO 03-b: …")`, so unfinished code fails loudly.
- Checkpoint `stopifnot()` lines follow each block.

## Verification
1. `Rscript scripts/00_setup.R` and `Rscript scripts/01_download_data.R`: all checks pass and MANIFEST is complete.
   - Rerun 01: it downloads nothing and verifies hashes only.
2. `Rscript -e 'for (f in list.files("scripts","^0[2-5].*R$",full.names=TRUE)) parse(f)'`: the skeletons parse. Each stops at its first `TODO`.
3. **Fresh-clone test:**
   1. `git clone` the local repo into the scratchpad.
   2. `Rscript -e 'renv::restore()'`, then run 00 and 01.
   3. Expected: no Dropbox or 318 MB download, all hashes match, the same checkpoints print, and `git status` stays clean (nothing tracked gets modified).
4. After the user completes the code:
   - Positive controls behave as expected.
   - ADRB1/ACE show SM "Approved Drug".
   - ID-loss counts are reported.
   - The README's expected checkpoints are filled in from the real run.
5. After approval, save project memory: the user's decisions, skeleton-only mode, and the GitHub/human-reproducibility requirement.
