# 01_download_data.R -- get every input, verify it byte-for-byte, write MANIFEST.tsv.
#
# Run from the repo root:   Rscript scripts/01_download_data.R
#
# Safe to re-run. Files already in data/raw/ are NOT downloaded again; they are only
# checked against the SHA-256 hashes below. In a fresh clone of the repository the
# MAGNet counts, phenoData, GEO series matrix and the DCM association subset are
# already present (they are committed), so only the Open Targets tables (~37 MB)
# are downloaded.
#
# Where the data come from (see data/raw/README.md for citations):
#   * MAGNet raw gene counts + sample metadata (GEO GSE141910 / SRA SRP237337).
#     GEO itself only holds normalized values, which voom cannot use, so the raw
#     counts come from the MAGNet group's own repository (github.com/mpmorley/MAGNet).
#   * GEO series matrix: used only to confirm the GSM <-> sample ID <-> etiology mapping.
#   * Open Targets Platform release 26.12 bulk files (parquet).

source("scripts/utils.R")
suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
})
options(timeout = 1800)

RETRIEVED <- "2026-12-09"  # date the reference copies were taken

# ---- Expected inputs -----------------------------------------------------------
# sha256 = hash of the file as stored in data/raw/.
# For the counts, the hash checked is of the ORIGINAL Dropbox Counts.csv bytes
# (the stored file is that CSV gzipped), see get_counts() below.
COUNTS <- list(
  file           = file.path(PATHS$magnet, "Counts.csv.gz"),
  url            = "https://www.dropbox.com/s/i5dthgl5c5ij5gd/Counts.csv?dl=1",
  content_sha256 = "0bdc6853b86e11396eff26c9e3a05ac00f32df7aa21c264e26b222edbc3b6d06"
)

DOWNLOADS <- tribble(
  ~file,                                                  ~url,                                                                                                                       ~sha256,
  file.path(PATHS$magnet, "phenoData.csv"),               sprintf("https://raw.githubusercontent.com/mpmorley/MAGNet/%s/phenoData.csv", MAGNET_COMMIT),                              "034e8ebf1505c92ea5f1f68baffaa30ab54866af57e986ef2622aa6899f07c9d",
  file.path(PATHS$geo, "GSE141910_series_matrix.txt.gz"), "https://ftp.ncbi.nlm.nih.gov/geo/series/GSE141nnn/GSE141910/matrix/GSE141910_series_matrix.txt.gz",                          "b7b0bca21624e0836d29b941109bc22744134af44132d9d1cdfdaa41abd09632",
  file.path(PATHS$ot, "target.parquet"),                  file.path(OT_BASE_URL, "target/00000000.parquet"),                                                                          "ded9b23ddf20b8e9f8132d8e1afd6ac6997757503e6d766da8013d9cbecbd0cc",
  file.path(PATHS$ot, "target_tractability.parquet"),     file.path(OT_BASE_URL, "target_tractability/00000000.parquet"),                                                             "2c37f0c82122cf99260acb5b0a77c47a5fac06b4dbf151d07929a2b5ccd29ae8",
  file.path(PATHS$ot, "clinical_target.parquet"),         file.path(OT_BASE_URL, "clinical_target/00000000.parquet"),                                                                 "69a0d61e5a2725aa193d8aa29254b76362e07f6a66cbb5bd8166ddb218ce47e1",
  file.path(PATHS$ot, "drug_mechanism_of_action.parquet"),file.path(OT_BASE_URL, "drug_mechanism_of_action/00000000.parquet"),                                                        "7372be5218a54be4b723656b897c52707493a22439e34a6460cd63e8e3f53789",
  file.path(PATHS$ot, "drug_molecule.parquet"),           file.path(OT_BASE_URL, "drug_molecule/00000000.parquet"),                                                                   "79ebd0a8f1f96c06ad6216828b83482a3223212230d50066c38f2ceb543661ce",
  file.path(PATHS$ot, "disease.parquet"),                 file.path(OT_BASE_URL, "disease/00000000.parquet"),                                                                         "6407c138f1b239a842f56c52ff746481a72384efd2c66a8a491dd0f341f76310"
)

# DCM subset of the Open Targets association tables, built by build_dcm_associations().
DCM_ASSOC <- list(
  file     = file.path(PATHS$ot, "dcm_associations.tsv"),
  datasets = c("association_overall_direct", "association_by_datatype_direct"),
  n_parts  = 64,  # part-00000 ... part-00063 in release 26.12
  sha256   = "1e1fb436a8b09d85331d2dc526992009d0d60d3aedec70570f340ea62670d21f"
)

# ---- Helpers -------------------------------------------------------------------
# The EBI FTP server occasionally refuses connections or cuts a transfer short;
# both are retried with an increasing pause.
download_with_retry <- function(url, dest, tries = 6) {
  tmp <- paste0(dest, ".part")
  for (i in seq_len(tries)) {
    ok <- tryCatch({
      utils::download.file(url, tmp, mode = "wb", quiet = TRUE, method = "libcurl")
      TRUE
    }, error = function(e) { message("  attempt ", i, " failed: ", conditionMessage(e)); FALSE },
       warning = function(w) { message("  attempt ", i, " failed: ", conditionMessage(w)); FALSE })
    if (ok && file.exists(tmp) && file.size(tmp) > 0) {
      file.rename(tmp, dest)
      return(invisible(dest))
    }
    Sys.sleep(10 * i)
  }
  if (file.exists(tmp)) file.remove(tmp)
  stop("Could not download ", url)
}

# Use the local copy if its hash matches; otherwise download and verify.
verify_or_fetch <- function(file, url, sha256) {
  dir.create(dirname(file), recursive = TRUE, showWarnings = FALSE)
  if (file.exists(file)) {
    if (sha256_file(file) != sha256) {
      stop(file, " exists but its SHA-256 does not match the reference copy.\n",
           "  It was modified or corrupted. Delete it and re-run this script ",
           "(or restore it with: git checkout -- \"", file, "\").")
    }
    message("ok (local)       ", file)
    return("local")
  }
  message("downloading      ", file)
  download_with_retry(url, file)
  if (sha256_file(file) != sha256) {
    file.remove(file)
    stop("Downloaded ", basename(file), " does not match the reference SHA-256.\n",
         "  The upstream file changed, so results would no longer be reproducible. URL: ", url)
  }
  "downloaded"
}

# SHA-256 of the decompressed contents of a .gz file.
sha256_gz_content <- function(path) {
  con <- gzfile(path, "rb")
  on.exit(close(con))
  bytes <- readBin(con, "raw", n = 1e8)
  stopifnot(length(bytes) < 1e8)  # whole file was read
  digest::digest(bytes, algo = "sha256", serialize = FALSE)
}

# Counts: local Counts.csv.gz first, then the MAGNet Dropbox link.
get_counts <- function() {
  dest <- COUNTS$file
  dir.create(dirname(dest), recursive = TRUE, showWarnings = FALSE)
  if (file.exists(dest)) {
    if (sha256_gz_content(dest) != COUNTS$content_sha256) {
      stop(dest, " does not match the reference counts. Restore it with: git checkout -- \"", dest, "\"")
    }
    message("ok (local)       ", dest)
    return("local")
  }
  message("downloading      ", dest, " (from the MAGNet Dropbox link)")
  tmp <- tempfile(fileext = ".csv")
  ok <- tryCatch({ download_with_retry(COUNTS$url, tmp); TRUE }, error = function(e) FALSE)
  if (!ok) {
    stop("Counts.csv.gz is missing and the MAGNet Dropbox link failed.\n",
         "  The counts are committed to this repository: restore them with\n",
         "    git checkout -- \"", dest, "\"")
  }
  if (sha256_file(tmp) != COUNTS$content_sha256) {
    stop("The Dropbox Counts.csv differs from the reference copy (SHA-256 mismatch). ",
         "Use the committed data/raw/magnet/Counts.csv.gz instead.")
  }
  bytes <- readBin(tmp, "raw", n = file.size(tmp))
  con <- gzfile(dest, "wb", compression = 9)
  writeBin(bytes, con)
  close(con)
  file.remove(tmp)
  stopifnot(sha256_gz_content(dest) == COUNTS$content_sha256)
  "downloaded"
}

# Keep only rows for DCM (MONDO_0005021) and its descendant diseases from the
# Open Targets direct association tables (overall score + one score per data type,
# e.g. genetic_association, literature, animal_model). The full tables are about
# 640 MB, so they are processed one part at a time and deleted.
build_dcm_associations <- function() {
  dest <- DCM_ASSOC$file
  if (file.exists(dest)) {
    if (sha256_file(dest) != DCM_ASSOC$sha256) {
      stop(dest, " does not match the reference copy. Restore it with: git checkout -- \"", dest, "\"")
    }
    message("ok (local)       ", dest)
    return("local")
  }
  disease <- read_ot("disease", c("id", "name", "descendants"))
  dcm <- disease[disease$id == DCM_DISEASE_ID, ]
  stopifnot(nrow(dcm) == 1, dcm$name == "dilated cardiomyopathy")
  dcm_ids <- c(DCM_DISEASE_ID, dcm$descendants[[1]])
  message("building         ", dest, " (", length(dcm_ids), " DCM disease IDs; ",
          "downloads ~640 MB in ", 2 * DCM_ASSOC$n_parts, " parts, one at a time)")

  # Resumable: the DCM rows of each part are saved in tmpdir as soon as that part is
  # done, so if a download fails, re-running the script continues where it stopped.
  # tmpdir is removed only after the final file has been written.
  tmpdir <- file.path(PATHS$raw, "_tmp_associations")
  dir.create(tmpdir, showWarnings = FALSE)

  keep <- list()
  for (ds in DCM_ASSOC$datasets) {
    for (i in seq_len(DCM_ASSOC$n_parts) - 1) {
      part <- sprintf("part-%05d.parquet", i)
      done <- file.path(tmpdir, sprintf("%s__%s.rds", ds, part))
      if (!file.exists(done)) {
        f <- file.path(tmpdir, part)
        download_with_retry(file.path(OT_BASE_URL, ds, part), f)
        x <- arrow::read_parquet(f, as_data_frame = TRUE)
        x <- x[x$diseaseId %in% dcm_ids,
               c("diseaseId", "targetId", "aggregationType", "aggregationValue",
                 "associationScore", "evidenceCount")]
        saveRDS(x, done)
        file.remove(f)
      }
      keep[[paste(ds, part)]] <- readRDS(done)
      if (i %% 16 == 15) message("  ", ds, ": ", i + 1, "/", DCM_ASSOC$n_parts, " parts")
    }
  }
  out <- bind_rows(keep) |>
    left_join(disease[, c("id", "name")], by = c(diseaseId = "id")) |>
    rename(diseaseName = name) |>
    select(diseaseId, diseaseName, targetId, aggregationType, aggregationValue,
           associationScore, evidenceCount) |>
    arrange(aggregationType, aggregationValue, diseaseId, targetId)
  write_tsv(out, dest)
  unlink(tmpdir, recursive = TRUE)
  message("  wrote ", nrow(out), " rows; SHA-256 ", sha256_file(dest))
  if (sha256_file(dest) != DCM_ASSOC$sha256) {
    stop("The rebuilt ", dest, " differs from the reference copy. Restore the committed file with:\n",
         "  git checkout -- \"", dest, "\"")
  }
  "built"
}

# ---- 1. Get / verify every input -------------------------------------------------
status <- c(Counts.csv.gz = get_counts())
for (i in seq_len(nrow(DOWNLOADS))) {
  status[basename(DOWNLOADS$file[i])] <- verify_or_fetch(DOWNLOADS$file[i], DOWNLOADS$url[i], DOWNLOADS$sha256[i])
}
status["dcm_associations.tsv"] <- build_dcm_associations()

# ---- 2. Sanity checks on the contents --------------------------------------------
counts <- read_csv(COUNTS$file, show_col_types = FALSE, progress = FALSE, name_repair = "minimal")
names(counts)[1] <- "gene_id"
count_mat <- as.matrix(counts[, -1])
stopifnot(
  ncol(count_mat) == 366,
  !anyDuplicated(counts$gene_id),
  all(startsWith(counts$gene_id, "ENSG")),
  !anyNA(count_mat),
  all(count_mat == round(count_mat)),  # raw integer counts, as voom requires
  all(count_mat >= 0)
)

pheno <- read_csv(file.path(PATHS$magnet, "phenoData.csv"), show_col_types = FALSE)
stopifnot(
  nrow(pheno) == 366,
  !anyDuplicated(pheno$sample_name),
  setequal(pheno$sample_name, colnames(count_mat))
)
etiology_counts <- table(pheno$etiology)
stopifnot(identical(as.integer(etiology_counts[c("DCM", "NF", "HCM", "PPCM")]), c(166L, 166L, 28L, 6L)))

# GEO series matrix: sample titles are the MAGNet sample IDs; etiology must agree.
geo <- suppressMessages(GEOquery::getGEO(filename = file.path(PATHS$geo, "GSE141910_series_matrix.txt.gz"),
                                          getGPL = FALSE))
# GEOquery >= 2.80 returns a SummarizedExperiment; older versions an ExpressionSet.
geo_pd <- if (inherits(geo, "SummarizedExperiment")) {
  as.data.frame(SummarizedExperiment::colData(geo))
} else {
  Biobase::pData(geo)
}
etiology_col <- grep("^etiology", names(geo_pd), value = TRUE)
stopifnot(length(etiology_col) == 1)
geo_map <- c("Dilated cardiomyopathy (DCM)" = "DCM", "Non-Failing Donor" = "NF",
             "Hypertrophic cardiomyopathy (HCM)" = "HCM", "Peripartum cardiomyopathy (PPCM)" = "PPCM")
geo_samples <- tibble(gsm = geo_pd$geo_accession, sample_name = geo_pd$title,
                      geo_etiology = unname(geo_map[geo_pd[[etiology_col]]]))
check <- inner_join(geo_samples, pheno[, c("sample_name", "etiology")], by = "sample_name")
stopifnot(nrow(check) == 366, all(check$geo_etiology == check$etiology))

# Open Targets tables open and are non-empty.
ot_rows <- vapply(c("target", "target_tractability", "clinical_target",
                    "drug_mechanism_of_action", "drug_molecule", "disease"),
                  function(ds) nrow(read_ot(ds)), integer(1))
stopifnot(all(ot_rows > 0))
dcm_assoc <- read_tsv(DCM_ASSOC$file, show_col_types = FALSE)
stopifnot(nrow(dcm_assoc) > 0, DCM_DISEASE_ID %in% dcm_assoc$diseaseId)

# ---- 3. MANIFEST.tsv (deterministic: identical on every run) ----------------------
manifest <- tibble(
  file   = c(COUNTS$file, DOWNLOADS$file, DCM_ASSOC$file),
  source = c(COUNTS$url, DOWNLOADS$url,
             sprintf("%s/{%s}/part-000{00..63}.parquet, filtered to %s + descendants",
                     OT_BASE_URL, paste(DCM_ASSOC$datasets, collapse = ","), DCM_DISEASE_ID)),
  version = c("MAGNet raw counts (STAR, hg19 / Ensembl v75); stored gzipped",
              paste("MAGNet commit", MAGNET_COMMIT), "GEO GSE141910",
              rep(paste("Open Targets", OT_RELEASE), nrow(DOWNLOADS) - 2),
              paste("Open Targets", OT_RELEASE, "(derived subset)")),
  retrieved = RETRIEVED,
  bytes  = file.size(c(COUNTS$file, DOWNLOADS$file, DCM_ASSOC$file)),
  sha256 = vapply(c(COUNTS$file, DOWNLOADS$file, DCM_ASSOC$file), sha256_file, character(1)),
  content_sha256 = c(COUNTS$content_sha256, rep(NA, nrow(DOWNLOADS) + 1)),
  in_git = c(TRUE, TRUE, TRUE, rep(FALSE, nrow(DOWNLOADS) - 2), TRUE)
)
write_tsv(manifest, PATHS$manifest, na = "")

checkpoint("01_download_data",
  counts_genes_x_samples = sprintf("%d x %d", nrow(count_mat), ncol(count_mat)),
  etiology               = paste(names(etiology_counts), etiology_counts, sep = "=", collapse = " "),
  geo_samples_matched    = sprintf("%d/366 (etiology agrees)", nrow(check)),
  ot_target_rows         = ot_rows[["target"]],
  ot_tractability_rows   = ot_rows[["target_tractability"]],
  ot_clinical_target_rows = ot_rows[["clinical_target"]],
  dcm_association_rows   = nrow(dcm_assoc),
  dcm_disease_ids        = length(unique(dcm_assoc$diseaseId)),
  files_downloaded       = sum(status %in% c("downloaded", "built")),
  files_verified_local   = sum(status == "local"))
