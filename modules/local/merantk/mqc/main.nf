process MERANTK_MQC {
    tag "$meta.id"
    label 'process_single'

    container 'quay.io/icbi/merantk:2.0.0rc1'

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
