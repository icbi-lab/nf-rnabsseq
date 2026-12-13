# icbi/rnabsseq

## Introduction

**icbi/rnabsseq** is a bioinformatics pipeline for the analysis of RNA bisulfite sequencing (RNA-BSseq) data to find 5-methylcytosine (m5C) sites in RNA. It takes paired-end or single-end FASTQ files, runs read QC and trimming, aligns the reads with the bisulfite aware aligners of [meRanTK 2](https://github.com/icbi-lab/meRanTK2) (meRanGs: STAR, meRanGh: HISAT2), calls m5C sites, annotates them and compares the groups of the samplesheet. QC, alignment and calling metrics, with plots, are collected in a [MultiQC](https://multiqc.info/) report.

1. Reference preparation: decompress, optional spike-in sequences (e.g. ERCC) added to genome and annotation, bisulfite index ([`merantk gs mkbsidx`](docs/usage.md) / `gh mkbsidx`), or use a prebuilt index; for the transcriptome aligner the transcripts ([`gffread`](https://github.com/gpertea/gffread)), the transcript to gene map and the Bowtie2 index
2. Merge re-sequenced runs of the same sample ([`cat`](https://www.gnu.org/software/coreutils/))
3. Read QC ([`FastQC`](https://www.bioinformatics.babraham.ac.uk/projects/fastqc/))
4. Adapter and quality trimming ([`Trim Galore!`](https://www.bioinformatics.babraham.ac.uk/projects/trim_galore/) or [`fastp`](https://github.com/OpenGene/fastp)), FastQC of the trimmed reads
5. Bisulfite alignment with the library strandedness given or inferred from the reads, to the genome ([`meRanGs`](https://github.com/icbi-lab/meRanTK2): STAR, [`meRanGh`](https://github.com/icbi-lab/meRanTK2): HISAT2) or to the transcriptome (`meRanT`: Bowtie2): sorted, indexed BAM, alignment summary with plots, m-bias plots
6. Alignment statistics ([`samtools`](https://www.htslib.org/): stats, flagstat, idxstats)
7. m5C calling with gene specific conversion rates and FDR control ([`meRanCall`](https://github.com/icbi-lab/meRanTK2)): calls (TSV, BED, narrowPeak), summary with plots
8. Classification of the called sites: gene, region (CDS / UTRs / ncRNA / intron), position along the mRNA, motif class, optional known sites, SNPs and RNA structure (`meRanAnnotate`, genome alignments)
9. Differential methylation between all pairs of groups of the samplesheet, or the requested contrasts: CMH test (`meRanCompare`) and/or a replicate-aware beta-binomial analysis with consensus calls per group (`merantk joint`)
10. Present QC, alignment and calling metrics ([`MultiQC`](http://multiqc.info/))

Every step can be skipped or tuned with parameters, see [usage](docs/usage.md).

![icbi/rnabsseq overview](docs/images/rnabsseq_overview.svg)

## Usage

> [!NOTE]
> The pipeline needs Nextflow 26.10.0 or later. If you are new to Nextflow and nf-core, please refer to [this page](https://nf-co.re/docs/get_started/environment_setup/overview) on how to set-up Nextflow. Make sure to [test your setup](https://nf-co.re/docs/get_started/run-your-first-pipeline) with `-profile test` before running the workflow on actual data.

First, prepare a samplesheet with your input data that looks as follows:

`samplesheet.csv`:

```csv
sample,fastq_1,fastq_2,group,strandedness
WT_1,WT_1_R1.fastq.gz,WT_1_R2.fastq.gz,WT,reverse
WT_2,WT_2_R1.fastq.gz,WT_2_R2.fastq.gz,WT,reverse
KO_1,KO_1_R1.fastq.gz,KO_1_R2.fastq.gz,KO,reverse
KO_2,KO_2_R1.fastq.gz,KO_2_R2.fastq.gz,KO,reverse
```

Each row represents a pair of fastq files (paired end) or a single fastq file (single end); `group` defines the conditions that are compared, `strandedness` (`auto`, `forward`, `reverse`) the library type.

Now, you can run the pipeline using:

```bash
nextflow run icbi-lab/nf-rnabsseq -r 1.0.0rc2 \
   -profile <docker/singularity/conda/.../institute> \
   --input samplesheet.csv \
   --genome_fasta genome.fa.gz \
   --gtf annotation.gtf.gz \
   --outdir <OUTDIR>
```

The meRanTK steps run in one container image (Seqera Containers) or conda environment with meRanTK 2 and the aligners, see the [usage documentation](docs/usage.md#the-merantk-container). Try the pipeline on the small synthetic data set with `-profile test,<docker/singularity/conda>` (genome aligner) or `-profile test_transcriptome,<docker/singularity/conda>` (transcriptome aligner).

> [!WARNING]
> Please provide pipeline parameters via the CLI or Nextflow `-params-file` option. Custom config files including those provided by the `-c` Nextflow option can be used to provide any configuration _**except for parameters**_; see [docs](https://nf-co.re/docs/running/run-pipelines#using-parameter-files).

## Pipeline output

The results, documented in [output](docs/output.md), are written to `--outdir`: the alignments, the m5C calls, the annotated calls, the comparisons of the groups (`merancompare/`, `joint/`) and the MultiQC report (`multiqc/multiqc_report.html`).

## Credits

icbi/rnabsseq was originally written by Dietmar Rieder. It is the successor of the `nf-RNA-BSseq` pipeline of the ICBI and uses meRanTK, a toolkit by Dietmar Rieder, based on [Rieder et al. (2016)](https://doi.org/10.1093/bioinformatics/btv647).

## Contributions and Support

If you would like to contribute to this pipeline, please see the [contributing guidelines](docs/CONTRIBUTING.md). Questions and problems: [issues](https://github.com/icbi-lab/nf-rnabsseq/issues).

## Citations

An extensive list of references for the tools used by the pipeline can be found in the [`CITATIONS.md`](CITATIONS.md) file.

This pipeline uses code and infrastructure developed and maintained by the [nf-core](https://nf-co.re) community, reused here under the [MIT license](https://github.com/nf-core/tools/blob/main/LICENSE).

> **The nf-core framework for community-curated bioinformatics pipelines.**
>
> Philip Ewels, Alexander Peltzer, Sven Fillinger, Harshil Patel, Johannes Alneberg, Andreas Wilm, Maxime Ulysse Garcia, Paolo Di Tommaso & Sven Nahnsen.
>
> _Nat Biotechnol._ 2020 Feb 13. doi: [10.1038/s41587-020-0439-x](https://dx.doi.org/10.1038/s41587-020-0439-x).
