process MERANTK_T_MKBSIDX {
    tag "$fasta"
    label 'process_high'

    container 'quay.io/icbi/merantk:2.0.0dev'

    input:
    tuple val(meta), path(fasta)

    output:
    tuple val(meta), path("merant_index"), emit: index
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions
    tuple val("${task.process}"), val('bowtie2'), eval('bowtie2 --version | sed -n "1s/.*version //p"'), emit: versions_bowtie2, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    merantk t mkbsidx \\
        --fasta ${fasta} \\
        --index-dir merant_index \\
        --threads ${task.cpus} \\
        ${args}
    """

    stub:
    """
    mkdir -p merant_index
    """
}
