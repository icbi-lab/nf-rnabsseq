process MERANTK_CALL {
    tag "$meta.id"
    label 'process_high'

    container 'quay.io/icbi/merantk:2.0.0dev'

    input:
    tuple val(meta), path(bam), path(bai)
    tuple val(meta2), path(fasta)
    tuple val(meta3), path(gtf)

    output:
    tuple val(meta), path("${meta.id}.txt"), emit: calls
    tuple val(meta), path("${meta.id}_FDR_*.txt"), emit: calls_fdr, optional: true
    tuple val(meta), path("${meta.id}*.bed"), emit: bed, optional: true
    tuple val(meta), path("${meta.id}_gene_cr.tsv"), emit: gene_cr, optional: true
    tuple val(meta), path("${meta.id}_stats.tsv"), emit: stats
    tuple val(meta), path("${meta.id}_hist.tsv"), emit: hist
    tuple val(meta), path("${meta.id}_stats.png"), emit: plot, optional: true
    tuple val(meta), path("*.log"), emit: log
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    def gtf_arg = gtf ? "--gtf ${gtf}" : ''
    """
    merantk call \\
        --fasta ${fasta} \\
        --bam ${bam} \\
        --out ${prefix}.txt \\
        ${gtf_arg} \\
        --procs ${task.cpus} \\
        ${args} \\
        2>&1 | tee ${prefix}.merantk.log
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.txt ${prefix}_stats.tsv ${prefix}_hist.tsv ${prefix}.merantk.log
    """
}
