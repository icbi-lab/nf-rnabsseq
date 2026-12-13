process MERANTK_GS_MKBSIDX {
    tag "$fasta"
    label 'process_high'

    conda "${projectDir}/modules/local/merantk/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
?         'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/18/18343b13b4493d3a2c42cba3e56b2132f65f8f0db4543b10df21f924bdf45a56/data'
:         'community.wave.seqera.io/library/python_star_hisat2_bowtie2_pruned:da12fffcd1c27aee' }"

    input:
    tuple val(meta), path(fasta)
    tuple val(meta2), path(gtf)

    output:
    tuple val(meta), path("merangs_index"), emit: index
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions
    tuple val("${task.process}"), val('star'), eval('STAR --version'), emit: versions_star, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def gtf_arg = gtf ? "--gtf ${gtf}" : ''
    // the C->T and G->A indexes are built at the same time: each STAR (about 35 GB for a mammalian genome
    // with annotation) gets half of the task memory, minus a margin
    def ram = task.memory ? "--limit-genome-generate-ram ${((task.memory.toBytes() - 6_000_000_000) / 2).toLong()}" : ''
    """
    merantk gs mkbsidx \\
        --fasta ${fasta} \\
        --index-dir merangs_index \\
        --threads ${task.cpus} \\
        ${gtf_arg} \\
        ${ram} \\
        ${args}
    """

    stub:
    """
    mkdir -p merangs_index/C2T merangs_index/G2A
    """
}
