process MERANTK_T_ALIGN {
    tag "$meta.id"
    label 'process_high'

    container 'quay.io/icbi/merantk:2.0.0rc1'

    input:
    tuple val(meta), path(reads)
    tuple val(meta2), path(index)
    tuple val(meta3), path(id2gene)

    output:
    tuple val(meta), path("${meta.id}_sorted.bam"), path("${meta.id}_sorted.bam.bai"), emit: bam_bai
    tuple val(meta), path("*_multimappers_sorted.bam"), emit: multimappers, optional: true
    tuple val(meta), path("*_stats.tsv"), emit: stats
    tuple val(meta), path("*_hist.tsv"), emit: hist
    tuple val(meta), path("*_stats.png"), emit: plot, optional: true
    tuple val(meta), path("*_m-bias_*.{png,txt}"), emit: mbias, optional: true
    tuple val(meta), path("unmapped/*.gz"), emit: unmapped, optional: true
    tuple val(meta), path("*.log"), emit: log
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions
    tuple val("${task.process}"), val('bowtie2'), eval('bowtie2 --version | sed -n "1s/.*version //p"'), emit: versions_bowtie2, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    def fastq = meta.single_end ? "-f ${reads[0]}" : "-f ${reads[0]} -r ${reads[1]}"
    def strandedness = meta.strandedness ?: 'auto'
    """
    # the index name is the bowtie2 index prefix inside of the index directory
    IDX=\$(find -L ${index} -name '*.1.bt2*' ! -name '*.rev.*' | head -n 1 | sed -E 's/\\.1\\.bt2l?\$//')

    merantk t align \\
        ${fastq} \\
        --index \$IDX \\
        --id2gene ${id2gene} \\
        -S ${prefix} \\
        --threads ${task.cpus} \\
        --strandedness ${strandedness} \\
        --tmp-dir . \\
        ${args} \\
        2>&1 | tee ${prefix}.merantk.log
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}_sorted.bam ${prefix}_sorted.bam.bai ${prefix}_stats.tsv ${prefix}_hist.tsv ${prefix}.merantk.log
    """
}
