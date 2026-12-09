# Raw data

Everything in this folder is created or checked by `scripts/01_download_data.R`.
`MANIFEST.tsv` lists each file with its source URL, version, size and SHA-256 hash.
The script refuses to continue if a file does not match its recorded hash.

| File | Source | In git? |
|---|---|---|
| `magnet/Counts.csv.gz` | MAGNet raw gene counts: `Counts.csv` from the MAGNet consortium's Dropbox link in [github.com/mpmorley/MAGNet](https://github.com/mpmorley/MAGNet), gzipped (contents unchanged; the SHA-256 of the original CSV is checked) | yes |
| `magnet/phenoData.csv` | MAGNet sample metadata, repository commit `10c96c7` | yes |
| `geo/GSE141910_series_matrix.txt.gz` | [GEO GSE141910](https://www.ncbi.nlm.nih.gov/geo/query/acc.cgi?acc=GSE141910) series matrix, used only to confirm sample IDs and etiology | yes |
| `opentargets/*.parquet` | [Open Targets Platform](https://platform.opentargets.org) release 26.12 bulk files | no (downloaded by step 01) |
| `opentargets/dcm_associations.tsv` | Open Targets 26.12 `association_overall_direct` + `association_by_datatype_direct`, filtered to dilated cardiomyopathy (MONDO_0005021) and its descendant diseases | yes |

## Why the counts come from the MAGNet repository and not from GEO

GEO GSE141910 holds the sequencing as **normalized, log-scale values** per sample.
limma-voom needs **raw integer counts**. The MAGNet group (who deposited GSE141910)
share those raw counts through their own repository.

- Same 366 left-ventricle samples as GEO GSE141910.
- Gene IDs are Ensembl release 75 (genome build hg19); the reads were aligned with STAR.
- `01_download_data.R` checks that every sample ID and etiology matches the GEO series matrix.

The counts are committed here because the Dropbox link could stop working.

The raw sequencing reads are in SRA under **SRP237337**:

- 366 paired-end Illumina HiSeq 2500 runs, about 1.5 TB in total.
- They were **not** re-processed for this project.

## Attribution and terms

- **MAGNet / GSE141910.** Data from the Myocardial Applied Genomics Network (MAGNet, www.med.upenn.edu/magnet).
  - Please cite GEO accession GSE141910 when using them.
  - The files are redistributed unmodified (apart from gzip compression) so the analysis stays reproducible.
  - If you are a data owner and want them removed, please open an issue.
- **Open Targets Platform.** Release 26.12 data are openly licensed (CC0).
  - Please cite the Open Targets Platform as described at <https://platform-docs.opentargets.org/citation>.
