# icbi/rnabsseq: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.0.0rc2 - [2026-12-13]

### `Added`

- `--trim_min_length` (default 20): minimum read length after trimming (Trim Galore `--length`, fastp `--length_required`; fastp's own default was 15)
- `--joint_non_c_ref`: the joint consensus also tests sites whose reference base is not a C (`merantk joint --non-c-ref`)

### `Fixed`

- Documentation: run commands and links point to github.com/icbi-lab/nf-rnabsseq; profiles `test_transcriptome` and `test_full`, output files (gene conversion rates, structure columns, unflagged logos, pipeline_info names), AVX2 requirement of the STAR in the container image, tests and CI in the contributing guidelines, meRanTK citation link, citations of Bowtie2, ViennaRNA and gffread
- Methods description in the MultiQC report: cites Bowtie2 (not HISAT2) for `--aligner bowtie2`, and gffread and ViennaRNA when used

## v1.0.0rc1 - [2026-12-13]

Initial release of icbi/rnabsseq, created with the [nf-core](https://nf-co.re/) template.

### `Added`

- Reference preparation: decompression, spike-in sequences (`--additional_fasta`), bisulfite index for meRanGs (STAR) and meRanGh (HISAT2), prebuilt indexes
- Read QC and trimming: FastQC, Trim Galore or fastp, merging of re-sequenced runs
- Bisulfite alignment with meRanTK 2 (meRanGs / meRanGh, and meRanT for the transcriptome with `--aligner bowtie2`), library strandedness per sample or inferred, alignment summary, plots and m-bias plots
- m5C calling (meRanCall) with gene specific conversion rates and FDR control, summary and plots
- Classification of the sites (meRanAnnotate): gene, biotype, region, mRNA position, motif class, known sites, SNPs, RNA secondary structure at the sites (ViennaRNA, `--annotate_structure`: unpaired probability and a flag for sites in stable stems, plots and MultiQC section)
- Comparison of all pairs of groups or selected `--contrasts`: CMH test (meRanCompare) and/or replicate-aware joint analysis (`--diff_method betabinomial`): consensus calls per group, beta-binomial differential methylation with shrunken dispersion
- Optional false-positive filters of the calling: reference-aware C counting, per-read binomial non-conversion test, clusters of unconverted Cs, local non-conversion background
- MultiQC report with the FastQC, trimming, samtools, alignment and calling metrics
- Test profile with a small synthetic data set

### `Fixed`

### `Dependencies`

| Dependency | Version |
| ---------- | ------- |
| meRanTK    | 2.0.0rc2 |
| ViennaRNA  | 2.8.0   |
| STAR       | 2.7.11b |
| HISAT2     | 2.2.3   |
| Bowtie2    | 2.5.5   |
| samtools   | 1.24    |
| Trim Galore | 2.7.0  |
| gffread    | 0.12.9  |
| Nextflow   | >= 26.10.0 |
| nf-schema  | 3.0.0   |

### `Deprecated`
