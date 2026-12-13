process MERANTK_T_ID2GENE {
    tag "$meta.id"
    label 'process_single'

    container 'quay.io/icbi/merantk:2.0.0rc1'

    input:
    tuple val(meta), path(gtf)

    output:
    tuple val(meta), path("*.id2gene.txt"), emit: map
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    merantk t id2gene \\
        --gtf ${gtf} \\
        --out ${prefix}.id2gene.txt \\
        ${args}
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.id2gene.txt
    """
}
