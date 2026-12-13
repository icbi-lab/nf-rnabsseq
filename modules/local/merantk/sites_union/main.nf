process MERANTK_SITES_UNION {
    tag "$meta.id"
    label 'process_single'

    conda "${projectDir}/modules/local/merantk/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
?         'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/18/18343b13b4493d3a2c42cba3e56b2132f65f8f0db4543b10df21f924bdf45a56/data'
:         'community.wave.seqera.io/library/python_star_hisat2_bowtie2_pruned:da12fffcd1c27aee' }"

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
