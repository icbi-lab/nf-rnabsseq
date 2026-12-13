process MERANTK_GH_MKBSIDX {
    tag "$fasta"
    label 'process_high'

    conda "${projectDir}/modules/local/merantk/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
?         'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/18/18343b13b4493d3a2c42cba3e56b2132f65f8f0db4543b10df21f924bdf45a56/data'
:         'community.wave.seqera.io/library/python_star_hisat2_bowtie2_pruned:da12fffcd1c27aee' }"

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
