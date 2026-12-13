process MERANTK_JOINT {
    tag "$meta.id"
    label 'process_single'

    conda "${projectDir}/modules/local/merantk/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
?         'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/18/18343b13b4493d3a2c42cba3e56b2132f65f8f0db4543b10df21f924bdf45a56/data'
:         'community.wave.seqera.io/library/python_star_hisat2_bowtie2_pruned:da12fffcd1c27aee' }"

    input:
    tuple val(meta), path(design), path(counts, stageAs: 'counts/*')
    val contrasts
    tuple val(meta2), path(gtf)

    output:
    tuple val(meta), path("joint/consensus_*.tsv"), emit: consensus
    tuple val(meta), path("joint/diff_*.tsv"), emit: diff, optional: true
    tuple val(meta), path("joint/*.png"), emit: plots, optional: true
    tuple val(meta), path("joint/joint_stats.tsv"), emit: stats
    tuple val(meta), path("joint/joint_hist.tsv"), emit: hist, optional: true
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def gtf_arg = gtf ? "--gtf ${gtf}" : ''
    def contrast_arg = contrasts ? "--contrast ${contrasts}" : ''
    """
    # the design table refers to the counts files as counts/<name>
    merantk joint \\
        --design ${design} \\
        --out-dir joint \\
        ${contrast_arg} ${gtf_arg} \\
        ${args}
    """

    stub:
    """
    mkdir -p joint
    touch joint/consensus_stub.tsv joint/joint_stats.tsv
    """
}
