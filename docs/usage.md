# icbi/rnabsseq: Usage

> _Documentation of pipeline parameters is generated automatically from the pipeline schema and can no longer be found in markdown files._

## Introduction

icbi/rnabsseq finds m5C sites in RNA bisulfite sequencing (RNA-BSseq) data with [meRanTK 2](https://github.com/icbi-lab/meRanTK2). The workflow is:

```
FASTQ -> (merge runs) -> FastQC -> Trim Galore / fastp -> FastQC
      -> meRanGs (STAR), meRanGh (HISAT2) or meRanT (Bowtie2, transcriptome) -> samtools stats
      -> meRanCall -> meRanAnnotate
                   -> meRanCompare (CMH test) and/or merantk joint (beta-binomial, consensus per group)
                      for the groups of the samplesheet
      -> MultiQC
```

The pipeline needs Nextflow 26.10.0 or later.

Bisulfite converts unmethylated cytosines to uracil (read as T), methylated cytosines (m5C) stay C. The reads are therefore aligned to a C->T and a G->A converted genome, and the Cs that remain in the original read sequence are counted by meRanCall. The conversion rate (fraction of C that were converted) is estimated per gene and used for the statistics.

## Samplesheet input

You will need to create a samplesheet with information about the samples you would like to analyse before running the pipeline. Use the `--input` parameter to specify its location. It has to be a comma-separated file with a header row as shown in the examples below.

```bash
--input '[path to samplesheet file]'
```

### Full samplesheet

```csv title="samplesheet.csv"
sample,fastq_1,fastq_2,group,strandedness
WT_1,WT_1_R1.fastq.gz,WT_1_R2.fastq.gz,WT,reverse
WT_2,WT_2_R1.fastq.gz,WT_2_R2.fastq.gz,WT,reverse
KO_1,KO_1_R1.fastq.gz,KO_1_R2.fastq.gz,KO,reverse
KO_2,KO_2_R1.fastq.gz,KO_2_R2.fastq.gz,KO,reverse
```

| Column         | Description                                                                                                                                                                                                                                                                                  |
| -------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `sample`       | Sample name, unique per biological sample (no spaces). Identical names in several rows (several lanes/runs) are concatenated before the analysis.                                                                                                                                            |
| `fastq_1`      | FastQ file (gzipped, `.fastq.gz` or `.fq.gz`) of read 1. Relative paths are relative to the samplesheet.                                                                                                                                                                                     |
| `fastq_2`      | FastQ file of read 2; leave empty for single-end data.                                                                                                                                                                                                                                       |
| `group`        | Optional. Condition of the sample. Groups with at least `--compare_min_samples` (default 2) samples are compared with each other (all pairs, or the `--contrasts`).                                                                                                                          |
| `strandedness` | Optional, default `--strandedness` (`auto`). Library type of the `fastq_1` reads: `forward` (read from the RNA strand), `reverse` (read from the complementary strand, e.g. dUTP / TruSeq stranded libraries, read 2 is the RNA strand) or `auto` (inferred from the C/G content of the reads). |

> [!NOTE]
> `auto` looks at the C/(C+G) content of the first 50 bases of the (untrimmed) reads, up to an Illumina adapter: bisulfite converted reads from the RNA strand are depleted of C (fraction < 0.3), reads from the complementary strand are depleted of G (> 0.7). Reads that are neither (unstranded libraries) stop the run; give the library type explicitly in this case. The inferred library type is logged in the alignment summary.

An [example samplesheet](../assets/samplesheet.csv) has been provided with the pipeline; the [test data set](../assets/testdata/samplesheet.csv) is a complete working example.

### Multiple runs of the same sample

Rows with the same `sample` name are concatenated (all rows of a sample must be either single-end or paired-end):

```csv title="samplesheet.csv"
sample,fastq_1,fastq_2,group
WT_1,WT_1_L001_R1.fastq.gz,WT_1_L001_R2.fastq.gz,WT
WT_1,WT_1_L002_R1.fastq.gz,WT_1_L002_R2.fastq.gz,WT
```

## Reference

```bash
--genome_fasta genome.fa.gz --gtf annotation.gtf.gz
```

Both files may be gzipped. The GTF is used for the splice junctions of the STAR index, for the gene specific conversion rates and for the annotation of the sites.

* **Spike-ins:** unmethylated control sequences (for example ERCC) are added to genome and annotation with `--additional_fasta ERCC92.fa`; they are aligned together with the genome, which makes the conversion rate of the controls visible in the data.
* **Index:** the bisulfite index (C->T and G->A converted references) is built from the genome with `merantk gs mkbsidx` (`--aligner star`, default, builds the C->T and G->A indexes in parallel, about 2 x 35 GB of RAM for a mammalian genome; 128 GB are requested) or `merantk gh mkbsidx` (`--aligner hisat2`). Use `--save_reference` to keep it in `<outdir>/genome/index` and pass it to the next run with `--merangs_index` / `--merangh_index`.
* **sjdbOverhang:** the STAR splice junction overhang, set it to the longest read length after trimming minus 1 (`--sjdb_overhang`, default 100). The same value is used for the index and the alignment; reads longer than the overhang+1 work but with lower splice junction sensitivity.

### Transcriptome reference (meRanT)

`--aligner bowtie2` aligns the reads to the transcripts (meRanT, Bowtie2) instead of the genome. It needs three things; the pipeline derives them from `--genome_fasta` and `--gtf` unless you provide them:

* **Transcript sequences:** `--transcript_fasta`, default: made from genome and GTF with gffread (spliced exons of every transcript; spike-ins from `--additional_fasta` are added to genome and annotation first and become transcripts too). When you give your own FASTA with spike-ins etc. included, genome and GTF are not needed for the sequences.
* **Transcript to gene map:** `--transcript_map` (tab separated: transcript id, gene, transcript length), default: made from the GTF; `--map_gene_attribute` chooses the GTF attribute used as gene (default `gene_id`, e.g. `gene_name` for symbols). Reads that align equally well to transcripts of the same gene are assigned to the longest transcript; reads that align to several genes are ambiguous and not used.
* **Index:** the C->T converted transcripts and their Bowtie2 index (built by `merantk t mkbsidx`), or a prebuilt one with `--bowtie2_index`.

Bowtie2 runs in `--local` mode by default (`--extra_align_args` can switch it to `--mode end-to-end`): `end-to-end` cannot soft-clip, so on reads of ~100bp+ a single mismatch near a read end (sequencing error, SNP, untrimmed adapter) rejects the whole read rather than just that end. On real 150bp paired-end data this rejected 38% of read pairs outright with `end-to-end`, dropping to 2.6% with `local`, which brought `merantk compare`/`merantk joint` significant-site counts up to the same range as the genome aligners on the same data.

The result differs from the genome mode: sites are in transcript coordinates (the gene is in the `geneName` column of the call table), there are no BED/narrowPeak files and no genomic annotation (`merantk annotate`). With `--gtf`, the group comparisons (`merantk compare`, `merantk joint`) still report the gene symbol, biotype and region (5'UTR, CDS, 3'UTR) of each site via its transcript. `--call_gene_conv_rate` still estimates a conversion rate per gene, from the gene each read was aligned to (the `ZG` BAM tag) instead of a GTF position lookup. Transcript alignments cannot represent intron retention or unannotated transcripts; use the genome aligners for discovery and meRanT for annotated transcriptomes (e.g. rRNA, tRNA, mRNA with high coverage).

## Reads and trimming

Reads are trimmed with Trim Galore (default) or fastp (`--trimmer fastp`); adapters are detected automatically unless `--adapter_r1/--adapter_r2` are given. Trimming is important: untrimmed reads of short fragments end in adapter sequence, which does not align and reduces the number of mapped reads dramatically (only 22.5% unique pairs on a real, untrimmed data set). Use `--clip_r1/--clip_r2` for protocol specific 5' bases (for example random hexamers), `--three_prime_clip_r1/2` for 3' bases, `--trim_nextseq` for two-colour instruments (Trim Galore only; fastp detects NextSeq/NovaSeq reads and trims poly-G tails by itself). Arbitrary tool options are passed with `--extra_trimgalore_args` / `--extra_fastp_args`.

`--trim_min_length` (default 20) drops reads shorter than this after trimming (paired-end: the pair, if one mate is shorter); it is passed as `--length` to Trim Galore and as `--length_required` to fastp (whose own default is 15). Short reads are a source of false calls: in the three-letter alphabet of bisulfite reads a read of about 20 nt often aligns to a wrong place, and if it kept unconverted Cs it adds "methylated" Cs there. In a published UBS-seq data set, the libraries with 11-25% reads shorter than 30 nt (duplicated ~21 nt fragments, about 30% of them recognisably from 18S/28S rRNA, which is missing from the primary human assembly) owed 159 of their 160 calls at reference Ts and 113 of their 852 calls at reference Cs to such reads; only 17% of these 113 were also called in the libraries without short reads (90% of their other calls). For libraries with many short reads (check the length distribution of the trimmed reads in FastQC), use `--trim_min_length 30`; adding the rDNA unit (e.g. GenBank U13369 for human) with `--additional_fasta` keeps rRNA fragments from aligning elsewhere.

`--skip_trimming` is only meant for reads that were trimmed before; `--skip_fastqc` disables both FastQC steps.

## Alignment

`--aligner star` (meRanGs), `--aligner hisat2` (meRanGh) or `--aligner bowtie2` (meRanT, transcriptome). Important options:

| Parameter              | Description                                                                                                    |
| ---------------------- | -------------------------------------------------------------------------------------------------------------- |
| `--strandedness`       | library type for samples without a `strandedness` entry in the samplesheet                                     |
| `--save_multimappers`  | write multi-mapping reads to a separate BAM file (default), they are not used for the calling                  |
| `--save_unmapped`      | keep the unmapped reads (`<outdir>/<aligner>/<sample>/unmapped`)                                               |
| `--mbias_plot`         | methylation bias plots (default)                                                                               |
| `--fix_mate_overlap`   | soft clip the overlapping part of one mate; meRanCall counts overlapping bases of mates only once in any case |
| `--dovetail`           | allow dovetailing mates (default, meRanGs / meRanGh)                                                           |
| `--extra_align_args`   | additional options of `merantk gs align` / `merantk gh align` / `merantk t align`, e.g. `--star-opt outFilterScoreMinOverLread=0.4` |

## m5C calling

meRanCall counts, at every reference cytosine, the reads that kept the C (methylated) and those with T (converted). A site is reported when it passes the thresholds, defaults and meaning:

| Parameter                 | Default | Description                                                                         |
| ------------------------- | ------- | ----------------------------------------------------------------------------------- |
| `--call_min_cov`          | 20      | minimum coverage                                                                    |
| `--call_min_c`            | 8       | minimum number of unconverted Cs (also selects the candidate sites of the joint consensus, see below) |
| `--call_min_meth_rate`    | 0.1     | minimum methylation rate                                                            |
| `--call_c_cutoff`         | 3       | ignore reads with more than this number of unconverted Cs (poorly converted reads)  |
| `--call_max_dup`          | 20      | maximum number of reads with the same start (0: no filter)                          |
| `--call_gene_conv_rate`   | true    | estimate the conversion rate per gene and use it for the p-values                   |
| `--call_conversion_rate`  | 0.9     | global conversion rate when gene specific rates are not available                   |
| `--call_fisher`           | true    | Fisher's exact test for the methylation state                                       |
| `--call_fdr`              | 0.01    | FDR control; the significant sites are written to a separate `_FDR_<level>` file    |
| `--call_read_length`      | auto    | original read length (before trimming), corrects the 3' skip; `auto` reads it from the BAM |

False positives from unconverted structured RNA can be reduced with optional filters (off by default, see the meRanTK documentation for the details): `--call_c_count ref` (the C cutoff counts unconverted reference Cs, not mismatches), `--call_read_nonconv_alpha 0.001` (per-read binomial non-conversion test), `--call_c_cluster 3:20` (reads with clustered unconverted Cs) and `--call_local_bg 100` (the non-conversion rate around a site replaces the gene rate where it is higher; adds the column `localNC`).

Everything else of `merantk call` can be given with `--extra_call_args`. The documentation of the options, the output columns and the statistics are in the meRanTK `docs/USAGE.md`.

## Annotation and comparison of groups

**Annotation** (`--skip_annotate` to skip; genome alignments only): the sites of the FDR table (all sites without `--call_fdr`) are classified (`--annotate_classify`, default on): gene, biotype, region (CDS, 5'UTR, 3'UTR, non-coding exon, intron, intergenic), position along the mRNA and a motif class of the sequence context; a summary table, histograms and a plot per sample, and MultiQC sections (region, position along the mRNA, motif class). Optional flags: `--known_snps` (indexed VCF/BCF: sites overlapping a SNV), `--known_sites` (BED of known m5C sites) and `--annotate_structure 100`. The last one folds the reference sequence ±100 bases around the site, on the RNA strand, with ViennaRNA at the bisulfite temperature (`--annotate_struct_temp`, default 60 °C). It adds the columns `struct_unpaired` (the probability that the site is unpaired) and `struct_flag` (1 if that probability is below `--annotate_struct_max_unpaired`, default 0.2). Flagged sites are in a stable stem and are candidates for incomplete conversion; use this as a flag, not a filter, because real m5C sites such as those in tRNAs are structured too. `--annotate_struct_background 5` adds the expected flag rate of matched control Cs and the enrichment of flagged sites over it, because the flag rate alone depends on the sequence context. To check whether the flag separates real sites from artefacts in your data, run `merantk util struct-calibrate` on a knockout-vs-wild-type `joint/diff_*.tsv` table. The sequence logo and the motif classes are also made without the flagged sites (`<sample>_logo_unflagged.png`, `_logo_unflagged_pfm.tsv`, histogram `motif_unflagged`), so that the m5C motif can be seen without sites that may be unconverted Cs. Two plot panels show the structure results: the distribution of the unpaired probability, and the flagged share per gene biotype. MultiQC also gets a section and a general statistics column (`Struct.`). For transcriptome alignments (`--aligner bowtie2`), `--annotate_structure` folds the transcript sequence; it is the only annotation in that mode. With `--annotate_classify false` only the names of the overlapping features are added (`--annotate_features`).

**Differential methylation** (`--diff_method`):

* `cmh` (default): meRanCompare, a CMH test on the sites that are in the call tables of the samples.
* `betabinomial`: the joint analysis (`merantk joint`). All samples are counted at the union of the candidate sites of any sample (every site of the per-sample tables, i.e. passing `--call_min_cov`, `--call_min_c` and `--call_min_meth_rate` whatever its p-value; `--joint_union_p` restricts the union to sites with a p-value below this in at least one sample). The per-sample p-values do not otherwise enter the consensus, so `--call_min_c` is its evidence threshold: the default 8 (meRanTK 1.x's Fisher test imposed about that many implicitly) raised the NSUN2 dependence and the cross-study and cross-compartment agreement of the consensus calls on HeLa and mouse data, compared with 3, so that a site that missed a threshold in one sample is a small count and not a missing value. Per group, the replicates are pooled to a consensus call (`consensus_<group>.tsv`: pooled test, FDR, supporting replicates); between groups a beta-binomial model with a shrunken per-site dispersion, a Wald test and independent filtering on the coverage gives `diff_<A>_vs_<B>.tsv` with a volcano plot. It models the variation between replicates; replicate designs of at least 2 samples per group are recommended (designs without replicates use Fisher's exact test). Thresholds: `--joint_min_cov`, `--joint_min_c`, `--joint_min_meth_rate`, `--joint_min_rep`, `--joint_fdr` (consensus), `--joint_min_cov_group`, `--joint_diff_fdr`, `--joint_min_diff` (differential). The consensus tests only sites whose reference base is a C: a C read at a reference T/A/G (state `MV`) is a variant or a sequencing error, not evidence of m5C (on HeLa data, 83% of such consensus calls had a GG directly 5', a known Illumina error context, and none was supported by UBS-seq). `--joint_non_c_ref` tests these sites too, e.g. for samples with known variants that create a C.
* `both`: both analyses.

With `group` entries in the samplesheet, meRanCompare compares all pairs of groups (groups with fewer than `--compare_min_samples` samples are skipped). To compare only selected groups, give a CSV file:

```csv title="contrasts.csv"
group_a,group_b
WT,KO
```

```bash
--contrasts contrasts.csv
```

A site has to be found in at least `--compare_min_rep` replicates of a group (limited by the group size); `--compare_sig`, `--compare_fdr` and `--compare_min_fc` set the p-value, FDR and fold change thresholds. `--skip_compare` / `--skip_annotate` skip the steps. These thresholds only apply to the legacy `intersect_*` files; the complete comparison table (`compare_<A>_vs_<B>.tsv`) uses the FDR over all tests (`--compare_fdr`) and `--compare_min_delta`, `--compare_min_cov`; with `--compare_use_counts` (default) all samples are counted at the union of the sites first, which costs one extra counting step per sample (set false to skip it with `--diff_method cmh`). `--annotate_logo_flank` sets the width of the sequence logo.

## The meRanTK container

The meRanTK processes (index, alignment, calling, annotation, comparison) share one software environment: meRanTK 2.0.0rc2 from PyPI, STAR, HISAT2, Bowtie2, samtools and ViennaRNA, as listed in [`modules/local/merantk/environment.yml`](../modules/local/merantk/environment.yml). The pipeline uses it in every profile:

- `-profile docker` / `podman`: `community.wave.seqera.io/library/python_star_hisat2_bowtie2_pruned:da12fffcd1c27aee` (Seqera Containers, built from that environment)
- `-profile singularity` / `apptainer`: the same image as a Singularity image file, downloaded from `community-cr-prod.seqera.io`
- `-profile conda` / `mamba`: the environment file itself

The STAR of the container image needs a CPU with AVX2 (most x86-64 CPUs since 2013-2015); on older CPUs it stops with "Illegal instruction". The conda environment pins a STAR build (bioconda `star 2.7.11b h5ca1c30_6`) that also runs without AVX2, so use `-profile conda` / `mamba` on such machines.

`--container_merantk` replaces the image of all meRanTK processes, e.g. with a copy in your own registry or a local `.sif` file. The image must contain the tools of [`modules/local/merantk/environment.yml`](../modules/local/merantk/environment.yml) in the same versions; otherwise the results can differ from those of the tested setup.

## Running the pipeline

The typical command for running the pipeline is as follows:

```bash
nextflow run icbi-lab/nf-rnabsseq -r 1.0.0rc1 \
   --input ./samplesheet.csv \
   --genome_fasta genome.fa.gz \
   --gtf annotation.gtf.gz \
   --outdir ./results \
   -profile singularity
```

This will launch the pipeline with the `singularity` configuration profile. See below for more information about profiles.

Note that the pipeline will create the following files in your working directory:

```bash
work                # Directory containing the nextflow working files
<OUTDIR>            # Finished results in specified location (defined with --outdir)
.nextflow_log       # Log file from Nextflow
# Other nextflow hidden files, eg. history of pipeline runs and old logs.
```

If you wish to repeatedly use the same parameters for multiple runs, rather than specifying each flag in the command, you can specify these in a params file.

Pipeline settings can be provided in a `yaml` or `json` file via `-params-file <file>`.

> [!WARNING]
> Do not use `-c <file>` to specify parameters as this will result in errors. Custom config files specified with `-c` must only be used for [tuning process resource specifications](https://nf-co.re/docs/running/run-pipelines#configuring-pipelines), other infrastructural tweaks (such as output directories), or module arguments (args).

The above pipeline run specified with a params file in yaml format:

```bash
nextflow run icbi-lab/nf-rnabsseq -r 1.0.0rc1 -profile docker -params-file params.yaml
```

with:

```yaml title="params.yaml"
input: './samplesheet.csv'
genome_fasta: 'genome.fa.gz'
gtf: 'annotation.gtf.gz'
outdir: './results/'
<...>
```

`nf-core pipelines launch icbi-lab/nf-rnabsseq -r 1.0.0rc1` creates such a file interactively from the parameter schema.

### Updating the pipeline

When you run the above command, Nextflow automatically pulls the pipeline code from GitHub ([icbi-lab/nf-rnabsseq](https://github.com/icbi-lab/nf-rnabsseq)) and stores it as a cached version. When running the pipeline after this, it will always use the cached version if available - even if the pipeline has been updated since. To make sure that you're running the latest version of the pipeline, make sure that you regularly update the cached version of the pipeline:

```bash
nextflow pull icbi-lab/nf-rnabsseq
```

### Reproducibility

It is a good idea to specify the pipeline version when running the pipeline on your data. This ensures that a specific version of the pipeline code and software are used when you run your pipeline. If you keep using the same tag, you'll be running the same version of the pipeline, even if there have been changes to the code since.

First, go to the [releases (tags) of icbi-lab/nf-rnabsseq](https://github.com/icbi-lab/nf-rnabsseq/tags) and find the latest pipeline version (e.g. `1.0.0rc1`). Then specify this when running the pipeline with `-r` (one hyphen) - eg. `-r 1.0.0rc1`. Of course, you can switch to another version by changing the number after the `-r` flag.

This version number will be logged in reports when you run the pipeline, so that you'll know what you used when you look back in the future. For example, at the bottom of the MultiQC reports.

To further assist in reproducibility, you can use share and reuse [parameter files](#running-the-pipeline) to repeat pipeline runs with the same settings without having to write out a command with every single parameter.

> [!TIP]
> If you wish to share such profile (such as upload as supplementary material for academic publications), make sure to NOT include cluster specific paths to files, nor institutional specific profiles.

## Core Nextflow arguments

> [!NOTE]
> These options are part of Nextflow and use a _single_ hyphen (pipeline parameters use a double-hyphen)

### `-profile`

Use this parameter to choose a configuration profile. Profiles can give configuration presets for different compute environments.

Several generic profiles are bundled with the pipeline which instruct the pipeline to use software packaged using different methods (Docker, Singularity, Podman, Shifter, Charliecloud, Apptainer, Conda) - see below.

> [!IMPORTANT]
> We highly recommend the use of Docker or Singularity containers for full pipeline reproducibility, however when this is not possible, Conda is also supported.

The pipeline also dynamically loads configurations from [https://github.com/nf-core/configs](https://github.com/nf-core/configs) when it runs, making multiple config profiles for various institutional clusters available at run time. For more information and to check if your system is supported, please see the [nf-core/configs documentation](https://github.com/nf-core/configs#documentation).

Note that multiple profiles can be loaded, for example: `-profile test,docker` - the order of arguments is important!
They are loaded in sequence, so later profiles can overwrite earlier profiles.

If `-profile` is not specified, the pipeline will run locally and expect all software to be installed and available on the `PATH`. This is _not_ recommended, since it can lead to different results on different machines dependent on the computer environment.

- `test`
  - A profile with a complete configuration for automated testing: the small synthetic data set of `assets/testdata` with the genome aligner (STAR)
  - Includes the test data so needs no other parameters
- `test_transcriptome`
  - The same data set with the transcriptome aligner (`--aligner bowtie2`)
- `test_full`
  - The synthetic data set with the default (production) thresholds and without resource limits
- `docker`
  - A generic configuration profile to be used with [Docker](https://docker.com/)
- `singularity`
  - A generic configuration profile to be used with [Singularity](https://sylabs.io/docs/)
- `podman`
  - A generic configuration profile to be used with [Podman](https://podman.io/)
- `shifter`
  - A generic configuration profile to be used with [Shifter](https://nersc.gitlab.io/development/shifter/how-to-use/)
- `charliecloud`
  - A generic configuration profile to be used with [Charliecloud](https://charliecloud.io/)
- `apptainer`
  - A generic configuration profile to be used with [Apptainer](https://apptainer.org/)
- `wave`
  - A generic configuration profile to enable [Wave](https://seqera.io/wave/) containers. Use together with one of the above.
- `conda`
  - A generic configuration profile to be used with [Conda](https://conda.io/docs/). Please only use Conda as a last resort i.e. when it's not possible to run the pipeline with Docker, Singularity, Podman, Shifter, Charliecloud, or Apptainer.

### `-resume`

Specify this when restarting a pipeline. Nextflow will use cached results from any pipeline steps where the inputs are the same, continuing from where it got to previously. For input to be considered the same, not only the names must be identical but the files' contents as well. For more info about this parameter, see [this blog post](https://www.nextflow.io/blog/2019/demystifying-nextflow-resume.html).

You can also supply a run name to resume a specific run: `-resume [run-name]`. Use the `nextflow log` command to show previous run names.

### `-c`

Specify the path to a specific config file (this is a core Nextflow command). See the [nf-core website documentation](https://nf-co.re/usage/configuration) for more information.

## Custom configuration

### Resource requests

Whilst the default requirements set within the pipeline will hopefully work for most people and with most input data, you may find that you want to customise the compute resources that the pipeline requests. Each step in the pipeline has a default set of requirements for number of CPUs, memory and time. For most of the pipeline steps, if the job exits with any of the error codes specified [here](https://github.com/nf-core/rnaseq/blob/4c27ef5610c87db00c3c5a3eed10b1d161abf575/conf/base.config#L18) it will automatically be resubmitted with higher resources request (2 x original, then 3 x original). If it still fails after the third attempt then the pipeline execution is stopped.

To change the resource requests, please see the [max resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#set-max-resources) and [customise process resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#customize-process-resources) section of the nf-core website.

### Custom Containers

In some cases, you may wish to change the container or conda environment used by a pipeline steps for a particular tool. The nf-core modules of the pipeline (FastQC, Trim Galore, fastp, samtools, gffread, MultiQC) use containers and software from the [biocontainers](https://biocontainers.pro/) or [bioconda](https://bioconda.github.io/) projects; the meRanTK steps use their own image, see [The meRanTK container](#the-merantk-container) (`--container_merantk`).

To use a different container from the default container or conda environment specified in a pipeline, please see the [updating tool versions](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#update-tool-versions) section of the nf-core website.

### Custom Tool Arguments

A pipeline might not always support every possible argument or option of a particular tool used in pipeline. Fortunately, nf-core pipelines provide some freedom to users to insert additional parameters that the pipeline does not include by default.

To learn how to provide additional arguments to a particular tool of the pipeline, please see the [customising tool arguments](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#modifying-tool-arguments) section of the nf-core website.

### nf-core/configs

In most cases, you will only need to create a custom config as a one-off but if you and others within your organisation are likely to be running nf-core pipelines regularly and need to use the same settings regularly it may be a good idea to request that your custom config file is uploaded to the `nf-core/configs` git repository. Before you do this please can you test that the config file works with your pipeline of choice using the `-c` parameter. You can then create a pull request to the `nf-core/configs` repository with the addition of your config file, associated documentation file (see examples in [`nf-core/configs/docs`](https://github.com/nf-core/configs/tree/master/docs)), and amending [`nfcore_custom.config`](https://github.com/nf-core/configs/blob/master/nfcore_custom.config) to include your custom profile.

See the main [Nextflow documentation](https://www.nextflow.io/docs/latest/config.html) for more information about creating your own configuration files.

If you have any questions or issues please send us a message on [Slack](https://nf-co.re/join/slack) on the [`#configs` channel](https://nfcore.slack.com/channels/configs).

## Running in the background

Nextflow handles job submissions and supervises the running jobs. The Nextflow process must run until the pipeline is finished.

The Nextflow `-bg` flag launches Nextflow in the background, detached from your terminal so that the workflow does not stop if you log out of your session. The logs are saved to a file.

Alternatively, you can use `screen` / `tmux` or similar tool to create a detached session which you can log back into at a later time.
Some HPC setups also allow you to run nextflow within a cluster job submitted your job scheduler (from where it submits more jobs).

## Nextflow memory requirements

In some cases, the Nextflow Java virtual machines can start to request a large amount of memory.
We recommend adding the following line to your environment to limit this (typically in `~/.bashrc` or `~./bash_profile`):

```bash
NXF_OPTS='-Xms1g -Xmx4g'
```
