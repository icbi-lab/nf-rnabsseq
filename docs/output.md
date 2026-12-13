# icbi/rnabsseq: Output

## Introduction

This document describes the output produced by the pipeline. Most of the plots are taken from the MultiQC report, which summarises results at the end of the pipeline.

The directories listed below will be created in the results directory after the pipeline has finished. All paths are relative to the top-level results directory.

## Pipeline overview

The pipeline is built using [Nextflow](https://www.nextflow.io/) and processes data using the following steps:

- [Reference](#reference) - prepared reference and bisulfite index (optional output)
- [FastQC](#fastqc) - Read QC before and after trimming
- [Trim Galore / fastp](#trimming) - Adapter and quality trimming
- [Alignment (meRanGs / meRanGh / meRanT)](#alignment) - Bisulfite alignment, alignment summary, plots, m-bias
- [samtools](#samtools) - Alignment statistics
- [m5C calling (meRanCall)](#m5c-calling) - m5C sites, gene conversion rates, summary and plots
- [Joint analysis (merantk joint)](#joint-analysis---diff_method-betabinomial) - Consensus calls per group, beta-binomial differential methylation
- [Annotation (meRanAnnotate)](#annotation) - Gene, region, motif, known sites, SNPs and RNA structure of the sites
- [Comparison of groups (meRanCompare)](#comparison-of-groups) - Differential methylation (CMH test)
- [MultiQC](#multiqc) - Aggregate report describing results and QC from the whole pipeline
- [Pipeline information](#pipeline-information) - Report metrics generated during the workflow execution

### Reference

<details markdown="1">
<summary>Output files</summary>

- `genome/` (with `--save_reference`)
  - `index/merangs_index/` or `index/merangh_index/`: the C->T and G->A converted STAR / HISAT2 indexes; pass them to later runs with `--merangs_index` / `--merangh_index`.
  - `index/merant_index/`, `transcripts.fasta`, `*.id2gene.txt`: the Bowtie2 index, the transcript sequences and the transcript to gene map of the transcriptome aligner (`--bowtie2_index`, `--transcript_fasta`, `--transcript_map`).

</details>

### FastQC

<details markdown="1">
<summary>Output files</summary>

- `fastqc/raw/`, `fastqc/trimmed/`
  - `*_fastqc.html`: FastQC report containing quality metrics.
  - `*_fastqc.zip`: Zip archive containing the FastQC report, tab-delimited data file and plot images.

</details>

[FastQC](http://www.bioinformatics.babraham.ac.uk/projects/fastqc/) gives general quality metrics about your sequenced reads. Bisulfite reads are C-poor (or G-poor): the per base sequence content of the raw reads is expected to be strongly skewed, FastQC will flag this as a failure. This is not a problem. Adapter content before trimming and the length distribution after trimming are the informative parts.

### Trimming

<details markdown="1">
<summary>Output files</summary>

- `trimgalore/logs/` (Trim Galore)
  - `*_trimming_report.txt`, `*_trimming_report.json`: trimming reports per read file.
- `trimgalore/` (with `--save_trimmed`): the trimmed reads (`*.fq.gz`).
- `fastp/` (`--trimmer fastp`)
  - `*.json`, `*.html`, `*.log`: fastp reports (the trimmed reads, `*.fastq.gz`, with `--save_trimmed`).

</details>

### Alignment

<details markdown="1">
<summary>Output files</summary>

- `merangs/<sample>/`, `merangh/<sample>/` or `merant/<sample>/` (transcriptome)
  - `<sample>_sorted.bam`, `.bai`: unique alignments, coordinate sorted and indexed. SEQ is the original, unconverted read; the tags `YG` (genome strand) and `YR` (read direction) tell how the read was aligned.
  - `<sample>_multimappers_sorted.bam`: multi-mapping reads (`--save_multimappers`).
  - `<sample>_stats.tsv`: alignment summary table (section, metric, value, percent).
  - `<sample>_stats.png`: summary plot, `<sample>_hist.tsv`: the numbers behind the plots.
  - `<sample>_m-bias_fwd.png/.txt`, `<sample>_m-bias_rev.png/.txt`: methylation bias along the reads (`--mbias_plot`).
  - `<sample>.merantk.log`: the log of the alignment.
  - `unmapped/*.gz`: unmapped reads (`--save_unmapped`).

</details>

The alignment summary counts read pairs (reads for single-end data). Each read pair has exactly one outcome, so the percentages of the alignment section add up to 100%: uniquely aligned (both mates, or one mate when the other was filtered), multi-mapping, not aligned and rejected by the filters (aligned, but the alignments failed the orientation, pairing or mismatch checks). Further metrics: strand of the RNA (C2T / G2A genome), spliced reads, mismatches + indels per aligned base (the bisulfite conversions are not counted as mismatches), soft clipped bases and mate overlaps. A high soft clipping rate points to remaining adapters, a high mismatch rate to quality problems.

The plot (`_stats.png`) shows the outcome per read pair, the properties of the unique alignments and the distribution of mismatches. The m-bias plots show the share of unconverted Cs by read position; elevated values at the read ends (typically the first bases) are removed from the calling with `--call_skip_*` parameters.

### samtools

<details markdown="1">
<summary>Output files</summary>

- `samtools_stats/<sample>/`
  - `*.stats`, `*.flagstat`, `*.idxstats`: samtools statistics of the BAM file (shown in MultiQC).

</details>

### m5C calling

<details markdown="1">
<summary>Output files</summary>

- `merancall/<sample>/`
  - `<sample>.txt`: all sites that passed the filters (tab separated, header line starts with `#`).
  - `<sample>_FDR_<level>.txt`: the sites significant at the FDR level (`--call_fdr`), with the adjusted p-value.
  - `<sample>.bed`, `<sample>_FDR_<level>.bed`, `*_narrowPeak.bed`: BED6+3 and narrowPeak files of the sites for genome browsers.
  - `<sample>_gene_cr.tsv`: the conversion rate of every gene (`gene`, unconverted `C`, `C+T`, `conversion_rate`), with `--call_gene_conv_rate`.
  - `<sample>_stats.tsv`, `<sample>_stats.png`, `<sample>_hist.tsv`: summary table, plot and its numbers.
  - `<sample>.merantk.log`: the log.

For transcriptome alignments (`--aligner bowtie2`) there are no BED / narrowPeak files (the sites are in transcript coordinates).

</details>

Columns of the result table: `#SeqID`, `refPos` (1-based), `refStrand`, `refBase`, `cov` (coverage), `C_count` (unconverted Cs), `methRate`, `mut_count` and `mutRate` (other bases), `CR` (conversion rate of the gene), `SNR` (signal to noise), `CalledBase` and `CB_count` (most common base and its count), `state` (`M` methylated reference C, `MV` other reference base: probably a variant or a sequencing error), `95_CI_lower` / `95_CI_upper` (Wilson interval of the rate), `p-value_mState` and `p-value_mRate` (adjusted in the FDR file), `score`, `seqContext`, `geneName` and `candidateName`. See the meRanTK documentation for the details.

The summary describes where the aligned bases went (low quality, mate overlap counted once, duplicates, reads above the C cutoff, counted), the coverage of the reference Cs, the C->T conversion rate (overall, analysed sites, per gene: median and 5th/95th percentile, intergenic) and the number of calls (by state, at the FDR, methylation rate and coverage of the M sites). The conversion rate of the spike-ins or of the 18S/28S rRNA, in contrast, should be above 99%; a low gene conversion rate makes the calling less reliable. The plot shows the same: the fate of the bases, the coverage of the reference Cs, the gene conversion rates and the methylation rates of the M sites.

### Joint analysis (`--diff_method betabinomial`)

<details markdown="1">
<summary>Output files</summary>

- `joint/`
  - `consensus_<group>.tsv`: pooled test and call of every group at the union of the sites: counts (`cov`, `C_count`), `methRate`, background (`nonconvRate`), replicates covering and supporting the site, `p-value`, `p-value_adj`, `called`, and the counts of every replicate. Only sites with a reference C are tested (`--joint_non_c_ref` to test all).
  - `diff_<A>_vs_<B>.tsv`: differential methylation (difference = A - B): counts and rates, log2 fold change, dispersion, p-value, adjusted p-value (after independent filtering), method and `significant`.
  - `diff_<A>_vs_<B>.png`: volcano plot and difference by coverage.
  - `joint_stats.tsv`, `joint_hist.tsv`: summary and the numbers behind it.

</details>

### Annotation

For transcriptome alignments (`--aligner bowtie2`) only with `--annotate_structure` (the structure columns, folded on the transcript sequence): the sites are in transcript coordinates and the gene is part of the call table.

<details markdown="1">
<summary>Output files</summary>

- `annotation/<sample>/`
  - `<sample>.annotated.txt`: the sites of the FDR file (all sites without `--call_fdr`) with `gene_id`, `gene_name`, `gene_type`, `region`, `metagene` (0-1 5'UTR, 1-2 CDS, 2-3 3'UTR), `motif` and, if requested, `known_site`, `snp`, `struct_unpaired` (probability that the site is unpaired) and `struct_flag` (1: site in a stable stem, see `--annotate_struct_max_unpaired`).
  - `<sample>_annot_stats.tsv`, `<sample>_annot_hist.tsv`, `<sample>_annot_stats.png`: summary of the regions, gene biotypes (sites and genes per biotype), motif classes, known sites and structure, histograms and plot (regions, gene biotypes, position along the mRNA as histogram and density curve, sequence logo, region by biotype).
  - `<sample>_logo.png`, `<sample>_logo_pfm.tsv`: sequence logo of the sites (`--annotate_logo_flank` bases on each side of the C, RNA strand; letter height = information content with small-sample correction) and its count matrix.
  - `<sample>_logo_unflagged.png`, `<sample>_logo_unflagged_pfm.tsv`: the same without the sites flagged by the structure analysis (`--annotate_structure`).

</details>

### Comparison of groups

<details markdown="1">
<summary>Output files</summary>

- `merancompare/<groupA>_vs_<groupB>/`
  - `intersect_<A>_<B>.txt`, `intersect_<A>_<B>_FDR_<level>.txt`: sites found in both groups with the difference of the methylation (p-values, fold change).
  - `uniq_<A>.txt`, `uniq_<B>.txt`: sites found in only one of the groups.
  - `*.bed`: the same as BED files.
  - `compare_<A>_vs_<B>.tsv`: the **complete table**, one row per site of the union of the calls: site class (`shared`, `gained_in_A/B`, `uncovered_in_A/B`, `unique_to_A/B`), gene, biotype and region, methylation rates, `delta` (rate A - rate B) with its 95 % interval (Newcombe), `log2(mRate-FC)`, Mantel-Haenszel odds ratio (log2) with interval, CMH / Fisher p-value, Breslow-Day heterogeneity p-value, replicates agreeing in direction (`rep_agree` of `rep_pairs`), `padj` (BH over **all** tests after independent filtering on the coverage, no p-value prefilter), `significant` (`padj` <= FDR and `|delta|` >= `--compare_min_delta`), `direction`, and the counts and rate of every replicate.
  - `compare_<A>_vs_<B>_stats.tsv`, `compare_<A>_vs_<B>_hist.tsv`: summary (site classes, tested, significant up / down, effect, replicate correlation, significant sites by biotype and region) and histograms.
  - `compare_<A>_vs_<B>.png`: volcano plot, rate scatter, difference by coverage, rate distributions, site classes, replicate correlation, significant sites by biotype and region.
  - `<A>_vs_<B>.merantk.log`: console log of the run.

</details>

With `--compare_use_counts` (default) every sample is counted at the union of the called sites, so that a site called in one group only is told apart into *uncovered* (no data in the other group) and *gained* (covered but not called) and is tested. The `intersect_*` / `uniq_*` files are the unchanged meRanCompare outputs.

All pairs of groups of the samplesheet with at least two samples each are compared (`--contrasts` selects pairs). Only the sites found in at least `--compare_min_rep` samples of a group are used. Use the replicates' consistency (the methylation rates of the replicates are in the table) to judge the hits, the sample size of RNA-BSseq experiments is typically small.

### MultiQC

<details markdown="1">
<summary>Output files</summary>

- `multiqc/`
  - `multiqc_report.html`: a standalone HTML file that can be viewed in your web browser.
  - `multiqc_data/`: directory containing parsed statistics from the different tools used in the pipeline.
  - `multiqc_plots/`: directory containing static images from the report in various formats.

</details>

[MultiQC](http://multiqc.info) is a visualization tool that generates a single HTML report summarising all samples in your project. Most of the pipeline QC results are visualised in the report and further statistics are available in the report data directory.

Results generated by MultiQC collate pipeline QC from supported tools e.g. FastQC. The pipeline has special steps which also allow the software versions to be reported in the MultiQC output for future traceability. For more information about how to use MultiQC reports, see <http://multiqc.info>.

### Pipeline information

<details markdown="1">
<summary>Output files</summary>

- `pipeline_info/`
  - Reports generated by Nextflow: `execution_report_<date>.html`, `execution_timeline_<date>.html`, `execution_trace_<date>.txt` and `pipeline_dag_<date>.html`.
  - Software versions of all steps: `rnabsseq_software_mqc_versions.yml` (also in the MultiQC report).
  - Reports generated by the pipeline: `pipeline_report.html` and `pipeline_report.txt`, only if the `--email` / `--email_on_fail` parameters are used.
  - Parameters used by the pipeline run: `params_<date>.json`.

</details>

[Nextflow](https://docs.seqera.io/platform-cloud/reports/overview) provides excellent functionality for generating various reports relevant to the running and execution of the pipeline. This will allow you to troubleshoot errors with the running of the pipeline, and also provide you with other information such as launch commands, run times and resource usage.
