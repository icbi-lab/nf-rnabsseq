process MERANTK_T_MKBSIDX {
    tag "$fasta"
    label 'process_high'

    conda "${projectDir}/modules/local/merantk/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
?         'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/d2/d284aeaf0bc3c57ce6ff5d11b497113978663fdeb4bb5a02ad94a3501598aaa9/data'
:         'community.wave.seqera.io/library/python_star_hisat2_bowtie2_pruned:b547f1c1f8599c72' }"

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
