process MERANTK_SITES_UNION {
    tag "$meta.id"
    label 'process_single'

    container 'quay.io/icbi/merantk:2.0.0rc1'

    input:
    tuple val(meta), path(tables, stageAs: 'tables/*')

    output:
    tuple val(meta), path("*.sites.txt"), emit: sites
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    // sites of all meRanCall tables (optionally only those with p-value_mState < p)
    def p = task.ext.p_union ?: 1
    """
    cat tables/* | awk -F'\\t' -v OFS='\\t' -v thr=${p} \\
        '/^#/ || /^No significant/ || NF < 17 { next } (thr >= 1 || (\$17 + 0) < thr) { print \$1, \$2, \$3 }' \\
        | sort -k1,1 -k2,2n -k3,3 -u > ${prefix}.sites.txt
    test -s ${prefix}.sites.txt || { echo "no sites in the meRanCall tables" >&2; exit 1; }
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.sites.txt
    """
}
