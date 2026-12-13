process MERANTK_MQC {
    tag "$meta.id"
    label 'process_single'

    conda "${projectDir}/modules/local/merantk/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
?         'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/18/18343b13b4493d3a2c42cba3e56b2132f65f8f0db4543b10df21f924bdf45a56/data'
:         'community.wave.seqera.io/library/python_star_hisat2_bowtie2_pruned:da12fffcd1c27aee' }"

    input:
    tuple val(meta), path(align_stats, stageAs: 'align/*'), path(align_hist, stageAs: 'align/*'), path(call_stats, stageAs: 'call/*'), path(call_hist, stageAs: 'call/*'), path(annot_stats, stageAs: 'annot/*'), path(annot_hist, stageAs: 'annot/*'), path(annot_logo, stageAs: 'annot/*')

    output:
    tuple val(meta), path("*_mqc.{tsv,yaml,png}"), emit: mqc

    when:
    task.ext.when == null || task.ext.when

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    merantk_mqc.py \\
        --sample ${prefix} \\
        --align-stats ${align_stats} \\
        --align-hist ${align_hist} \\
        --call-stats ${call_stats} \\
        --call-hist ${call_hist} \\
        ${annot_stats ? "--annot-stats ${annot_stats} --annot-hist ${annot_hist}" : ''}
    ${annot_logo ? "cp ${annot_logo} ${prefix}_merantk_logo_mqc.png" : ''}
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}_merantk_stats_mqc.tsv
    """
}
