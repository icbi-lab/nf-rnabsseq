process MERANTK_GH_MKBSIDX {
    tag "$fasta"
    label 'process_high'

    container 'quay.io/icbi/merantk:2.0.0rc1'

    input:
    tuple val(meta), path(fasta)

    output:
    tuple val(meta), path("merangh_index"), emit: index
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions
    tuple val("${task.process}"), val('hisat2'), eval('hisat2 --version | sed -n "1s/.*version //p"'), emit: versions_hisat2, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    merantk gh mkbsidx \\
        --fasta ${fasta} \\
        --index-dir merangh_index \\
        --threads ${task.cpus} \\
        ${args}
    """

    stub:
    """
    mkdir -p merangh_index
    """
}
