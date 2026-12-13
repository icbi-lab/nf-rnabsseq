process MERANTK_CALL_COUNTS {
    tag "$meta.id"
    label 'process_high'

    container 'quay.io/icbi/merantk:2.0.0dev'

    input:
    tuple val(meta), path(bam), path(bai), path(gene_cr)
    tuple val(meta2), path(fasta)
    tuple val(meta3), path(gtf)
    tuple val(meta4), path(sites)

    output:
    tuple val(meta), path("${meta.id}.counts.txt"), emit: counts
    tuple val(meta), path("*.log"), emit: log
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    def gtf_arg = gtf ? "--gtf ${gtf}" : ''
    def gene_cr_arg = gene_cr ? "--gene-cr-table ${gene_cr}" : ''
    """
    merantk call \\
        --fasta ${fasta} \\
        --bam ${bam} \\
        --out ${prefix}.counts.txt \\
        --counts-only \\
        --sites ${sites} \\
        ${gtf_arg} \\
        ${gene_cr_arg} \\
        --procs ${task.cpus} \\
        ${args} \\
        2>&1 | tee ${prefix}.counts.log
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.counts.txt ${prefix}.counts.log
    """
}
