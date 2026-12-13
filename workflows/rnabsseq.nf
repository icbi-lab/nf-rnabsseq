/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
include { CAT_FASTQ                  } from '../modules/nf-core/cat/fastq/main'
include { MULTIQC                  } from '../modules/nf-core/multiqc/main'
include { PREPARE_GENOME           } from '../subworkflows/local/prepare_genome/main'
include { PREPARE_TRANSCRIPTOME    } from '../subworkflows/local/prepare_transcriptome/main'
include { FASTQ_QC_TRIM            } from '../subworkflows/local/fastq_qc_trim/main'
include { BAM_STATS_SAMTOOLS       } from '../subworkflows/nf-core/bam_stats_samtools/main'
include { MERANTK_GS_ALIGN         } from '../modules/local/merantk/gs/align/main'
include { MERANTK_GH_ALIGN         } from '../modules/local/merantk/gh/align/main'
include { MERANTK_T_ALIGN          } from '../modules/local/merantk/t/align/main'
include { MERANTK_CALL             } from '../modules/local/merantk/call/main'
include { MERANTK_ANNOTATE         } from '../modules/local/merantk/annotate/main'
include { MERANTK_COMPARE          } from '../modules/local/merantk/compare/main'
include { MERANTK_SITES_UNION      } from '../modules/local/merantk/sites_union/main'
include { MERANTK_CALL_COUNTS      } from '../modules/local/merantk/call_counts/main'
include { MERANTK_JOINT            } from '../modules/local/merantk/joint/main'
include { MERANTK_MQC              } from '../modules/local/merantk/mqc/main'
include { paramsSummaryMap       } from 'plugin/nf-schema'
include { paramsSummaryMultiqc   } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { softwareVersionsToYAML } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { methodsDescriptionText } from '../subworkflows/local/utils_nfcore_rnabsseq_pipeline'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow RNABSSEQ {

    take:
    ch_samplesheet // channel: samplesheet read in from --input
    multiqc_config
    multiqc_logo
    multiqc_methods_description
    outdir

    main:

    def ch_versions = channel.empty()
    def ch_multiqc_files = channel.empty()

    //
    // SUBWORKFLOW: reference preparation. Genome aligners (meRanGs: star, meRanGh: hisat2): genome,
    // annotation, bisulfite index. Transcriptome aligner (meRanT: bowtie2): transcripts, gene map, index.
    //
    def transcriptome = params.aligner == 'bowtie2'
    def ch_ref_fasta
    def ch_ref_fasta_fai
    def ch_ref_gtf = channel.value([ [ id: 'none' ], [] ])
    def ch_annot_gtf          // annotation of the sites (gene symbol, biotype, region) in compare and joint
    def ch_index
    def ch_id2gene = channel.empty()
    if (!transcriptome) {
        PREPARE_GENOME(
            params.genome_fasta,
            params.gtf,
            params.additional_fasta,
            params.aligner,
            params.merangs_index,
            params.merangh_index
        )
        ch_ref_fasta     = PREPARE_GENOME.out.fasta
        ch_ref_fasta_fai = PREPARE_GENOME.out.fasta_fai
        ch_ref_gtf       = PREPARE_GENOME.out.gtf
        ch_index         = PREPARE_GENOME.out.index
        ch_annot_gtf     = ch_ref_gtf
    } else {
        PREPARE_TRANSCRIPTOME(
            params.transcript_fasta,
            params.transcript_map,
            params.bowtie2_index,
            params.genome_fasta,
            params.gtf,
            params.additional_fasta
        )
        ch_ref_fasta     = PREPARE_TRANSCRIPTOME.out.fasta
        ch_ref_fasta_fai = PREPARE_TRANSCRIPTOME.out.fasta_fai
        ch_index         = PREPARE_TRANSCRIPTOME.out.index
        ch_id2gene       = PREPARE_TRANSCRIPTOME.out.id2gene
        ch_annot_gtf     = PREPARE_TRANSCRIPTOME.out.gtf
    }

    //
    // MODULE: concatenate multiple runs of the same sample
    //
    def ch_branched = ch_samplesheet
        .map { meta, fastqs ->
            [ meta + [ strandedness: meta.strandedness ?: params.strandedness ], fastqs ]
        }
        .branch { meta, fastqs ->
            // one run: one file (single-end) or two files (paired-end)
            single:   fastqs.size() == (meta.single_end ? 1 : 2)
            multiple: true
        }
    CAT_FASTQ(ch_branched.multiple)
    def ch_reads = ch_branched.single.mix(CAT_FASTQ.out.reads)

    //
    // SUBWORKFLOW: read QC and trimming
    //
    FASTQ_QC_TRIM(ch_reads, params.skip_fastqc, params.skip_trimming, params.trimmer)
    ch_multiqc_files = ch_multiqc_files.mix(FASTQ_QC_TRIM.out.multiqc_files)

    //
    // MODULE: bisulfite alignment (meRanGs: STAR, meRanGh: HISAT2, meRanT: Bowtie2 transcriptome)
    //
    def ch_bam_bai
    def ch_align_stats
    def ch_align_hist
    if (params.aligner == 'star') {
        MERANTK_GS_ALIGN(FASTQ_QC_TRIM.out.reads, ch_index)
        ch_bam_bai     = MERANTK_GS_ALIGN.out.bam_bai
        ch_align_stats = MERANTK_GS_ALIGN.out.stats
        ch_align_hist  = MERANTK_GS_ALIGN.out.hist
    } else if (params.aligner == 'hisat2') {
        MERANTK_GH_ALIGN(FASTQ_QC_TRIM.out.reads, ch_index, ch_ref_gtf)
        ch_bam_bai     = MERANTK_GH_ALIGN.out.bam_bai
        ch_align_stats = MERANTK_GH_ALIGN.out.stats
        ch_align_hist  = MERANTK_GH_ALIGN.out.hist
    } else {
        MERANTK_T_ALIGN(FASTQ_QC_TRIM.out.reads, ch_index, ch_id2gene)
        ch_bam_bai     = MERANTK_T_ALIGN.out.bam_bai
        ch_align_stats = MERANTK_T_ALIGN.out.stats
        ch_align_hist  = MERANTK_T_ALIGN.out.hist
    }

    //
    // SUBWORKFLOW: samtools statistics of the BAM files
    //
    BAM_STATS_SAMTOOLS(ch_bam_bai, ch_ref_fasta_fai)
    ch_multiqc_files = ch_multiqc_files
        .mix(BAM_STATS_SAMTOOLS.out.stats.map { _meta, f -> f })
        .mix(BAM_STATS_SAMTOOLS.out.flagstat.map { _meta, f -> f })
        .mix(BAM_STATS_SAMTOOLS.out.idxstats.map { _meta, f -> f })

    //
    // MODULE: m5C calling
    //
    MERANTK_CALL(ch_bam_bai, ch_ref_fasta, ch_ref_gtf)

    //
    // MODULE: annotation of the called sites
    //
    // (genomic annotation: not for sites in transcript coordinates, the gene is part of the call table there;
    // these only get the secondary structure, --annotate_structure, folded on the transcript sequence)
    def ch_annot_stats = channel.empty()
    def ch_annot_hist = channel.empty()
    def ch_annot_logo = channel.empty()
    if (!params.skip_annotate && (!transcriptome || params.annotate_structure)) {
        def ch_sites = params.call_fdr ? MERANTK_CALL.out.calls_fdr : MERANTK_CALL.out.calls
        def ch_snps = channel.value(params.known_snps
            ? [ file(params.known_snps, checkIfExists: true),
                file(params.known_snps.endsWith('.bcf') ? "${params.known_snps}.csi" : "${params.known_snps}.tbi", checkIfExists: true) ]
            : [ [], [] ])
        def ch_known = channel.value(params.known_sites ? file(params.known_sites, checkIfExists: true) : [])
        MERANTK_ANNOTATE(ch_sites, ch_ref_gtf, ch_ref_fasta_fai, ch_snps, ch_known)
        ch_annot_stats = MERANTK_ANNOTATE.out.stats
        ch_annot_hist = MERANTK_ANNOTATE.out.hist
        ch_annot_logo = MERANTK_ANNOTATE.out.logo
    }

    //
    // MODULES: counts of every sample at the union of the sites called in any sample; they feed the joint
    // analysis (consensus calls per group, beta-binomial differential methylation) and, with
    // --compare_use_counts, the comparison of the groups (sites called in one group only get their counts
    // in the other one)
    //
    def diff_methods = params.diff_method == 'both' ? ['cmh', 'betabinomial'] : [ params.diff_method ]
    def use_counts = !params.skip_compare && ('betabinomial' in diff_methods || params.compare_use_counts)
    def ch_counts = channel.empty()
    if (use_counts) {
        def ch_grouped_calls = MERANTK_CALL.out.calls.filter { meta, _f -> meta.group }
        MERANTK_SITES_UNION(
            ch_grouped_calls.map { _meta, f -> f }.collect().map { files -> [ [ id: 'union' ], files ] }
        )
        def ch_counts_in = ch_bam_bai
            .filter { meta, _bam, _bai -> meta.group }
            .join(MERANTK_CALL.out.gene_cr, remainder: true)
            .filter { it[1] != null }
            .map { meta, bam, bai, gene_cr -> [ meta, bam, bai, gene_cr ?: [] ] }
        MERANTK_CALL_COUNTS(ch_counts_in, ch_ref_fasta, ch_ref_gtf, MERANTK_SITES_UNION.out.sites)
        ch_counts = MERANTK_CALL_COUNTS.out.counts
    }

    //
    // MODULE: differential methylation between the groups of the samplesheet
    //
    if (!params.skip_compare && 'cmh' in diff_methods) {
        // [ group, [ result files ] ] for the groups with enough samples; the files of a group are sorted by
        // sample, the same way for the calls and for the counts
        def ch_groups = MERANTK_CALL.out.calls
            .filter { meta, _f -> meta.group }
            .map { meta, f -> [ meta.group, [ meta.id, f ] ] }
            .groupTuple()
            .map { group, items -> [ group, items.sort { x, y -> x[0] <=> y[0] }.collect { it[1] } ] }
            .filter { _group, files -> files.size() >= params.compare_min_samples }
            .toSortedList { x, y -> x[0] <=> y[0] }
            .map { groups -> [ groups: groups ] }
        def ch_cgroups = use_counts
            ? ch_counts
                .filter { meta, _f -> meta.group }
                .map { meta, f -> [ meta.group, [ meta.id, f ] ] }
                .groupTuple()
                .map { group, items -> [ group, items.sort { x, y -> x[0] <=> y[0] }.collect { it[1] } ] }
                .toSortedList { x, y -> x[0] <=> y[0] }
                .map { groups -> [ groups: groups ] }
            : channel.value([ groups: [] ])

        // all pairs of groups, or the contrasts of --contrasts (CSV: group_a,group_b)
        def ch_contrasts = ch_groups.combine(ch_cgroups).flatMap { g, c ->
            def groups = g.groups
            def byName = groups.collectEntries { x -> [ (x[0]): x[1] ] }
            def byNameCounts = c.groups.collectEntries { x -> [ (x[0]): x[1] ] }
            def pairs = []
            if (params.contrasts) {
                file(params.contrasts, checkIfExists: true).splitCsv(header: true).each { row ->
                    pairs << [ row.group_a, row.group_b ]
                }
            } else {
                def names = groups.collect { x -> x[0] }
                names.eachWithIndex { a, i -> names.drop(i + 1).each { b -> pairs << [ a, b ] } }
            }
            pairs.findAll { p ->
                def ok = byName.containsKey(p[0]) && byName.containsKey(p[1])
                if (!ok) {
                    log.warn "Skipping contrast ${p[0]} vs ${p[1]}: a group is missing or has fewer than ${params.compare_min_samples} samples"
                }
                ok
            }.collect { p ->
                def fa = byName[p[0]]
                def fb = byName[p[1]]
                def meta = [
                    id: "${p[0]}_vs_${p[1]}", group_a: p[0], group_b: p[1],
                    min_rep: [ params.compare_min_rep, fa.size(), fb.size() ].min()
                ]
                [ meta, fa, fb, byNameCounts[p[0]] ?: [], byNameCounts[p[1]] ?: [] ]
            }
        }
        // the annotation adds gene symbol, biotype and region of the sites (genome or transcript coordinates)
        MERANTK_COMPARE(ch_contrasts, ch_annot_gtf)
        ch_multiqc_files = ch_multiqc_files.mix(MERANTK_COMPARE.out.mqc.map { _meta, f -> f })
    }

    //
    // MODULE: joint analysis of the replicates
    //
    if (!params.skip_compare && 'betabinomial' in diff_methods) {
        def ch_design = ch_counts
            .map { meta, f -> "${meta.id}\t${meta.group}\tcounts/${f.name}" }
            .collectFile(name: 'design.tsv', newLine: true, seed: 'sample\tgroup\tcounts', sort: true)
        def contrasts_str = params.contrasts
            ? file(params.contrasts, checkIfExists: true).splitCsv(header: true).collect { r -> "${r.group_a}:${r.group_b}" }.join(',')
            : ''
        MERANTK_JOINT(
            ch_design.map { d -> [ [ id: 'joint' ], d ] }
                .combine(ch_counts.map { _meta, f -> f }.collect().map { fs -> [ fs ] }),
            contrasts_str,
            ch_annot_gtf
        )
    }

    //
    // MODULE: meRanTK summaries as MultiQC custom content
    //
    MERANTK_MQC(
        ch_align_stats
            .join(ch_align_hist)
            .join(MERANTK_CALL.out.stats)
            .join(MERANTK_CALL.out.hist)
            .join(ch_annot_stats, remainder: true)
            .join(ch_annot_hist, remainder: true)
            .join(ch_annot_logo, remainder: true)
            .map { meta, a_s, a_h, c_s, c_h, n_s, n_h, n_l -> [ meta, a_s, a_h, c_s, c_h, n_s ?: [], n_h ?: [], n_l ?: [] ] }
    )
    ch_multiqc_files = ch_multiqc_files.mix(MERANTK_MQC.out.mqc.map { _meta, f -> f })

    //
    // Collate and save software versions
    //
    def topic_versions = channel.topic("versions")
        .distinct()
        .branch { entry ->
            versions_file: entry instanceof Path
            versions_tuple: true
        }

    def topic_versions_string = topic_versions.versions_tuple
        .map { process, tool, version ->
            [ process[process.lastIndexOf(':')+1..-1], "  ${tool}: ${version}" ]
        }
        .groupTuple(by:0)
        .map { process, tool_versions ->
            tool_versions.unique().sort()
            "${process}:\n${tool_versions.join('\n')}"
        }

    def ch_collated_versions = softwareVersionsToYAML(ch_versions.mix(topic_versions.versions_file))
        .mix(topic_versions_string)
        .collectFile(
            storeDir: "${outdir}/pipeline_info",
            name:  'rnabsseq_software_'  + 'mqc_'  + 'versions.yml',
            sort: true,
            newLine: true
        )

    //
    // MODULE: MultiQC
    //
    ch_multiqc_files = ch_multiqc_files.mix(ch_collated_versions)
    def ch_summary_params = paramsSummaryMap(workflow, parameters_schema: "nextflow_schema.json")
    def ch_workflow_summary = channel.value(paramsSummaryMultiqc(ch_summary_params))
    ch_multiqc_files = ch_multiqc_files.mix(ch_workflow_summary.collectFile(name: 'workflow_summary_mqc.yaml'))
    def ch_multiqc_custom_methods_description = multiqc_methods_description
        ? file(multiqc_methods_description, checkIfExists: true)
        : file("${projectDir}/assets/methods_description_template.yml", checkIfExists: true)
    def ch_methods_description = channel.value(methodsDescriptionText(ch_multiqc_custom_methods_description))
    ch_multiqc_files = ch_multiqc_files.mix(ch_methods_description.collectFile(name: 'methods_description_mqc.yaml', sort: true))
    MULTIQC(
        ch_multiqc_files.flatten().collect().map { files ->
            [
                [id: 'rnabsseq'],
                files,
                multiqc_config
                    ? file(multiqc_config, checkIfExists: true)
                    : file("${projectDir}/assets/multiqc_config.yml", checkIfExists: true),
                multiqc_logo ? file(multiqc_logo, checkIfExists: true) : [],
                [],
                [],
            ]
        }
    )
    emit:multiqc_report = MULTIQC.out.report.map { _meta, report -> [report] }.toList() // channel: /path/to/multiqc_report.html
    versions       = ch_versions                 // channel: [ path(versions.yml) ]
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
