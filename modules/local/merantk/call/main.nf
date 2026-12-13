process MERANTK_CALL {
    tag "$meta.id"
    label 'process_high'

    conda "${projectDir}/modules/local/merantk/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
?         'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/d2/d284aeaf0bc3c57ce6ff5d11b497113978663fdeb4bb5a02ad94a3501598aaa9/data'
:         'community.wave.seqera.io/library/python_star_hisat2_bowtie2_pruned:b547f1c1f8599c72' }"

    input:
    tuple val(meta), path(bam), path(bai)
    tuple val(meta2), path(fasta)
    tuple val(meta3), path(gtf)

    output:
    tuple val(meta), path("${meta.id}.txt"), emit: calls
    tuple val(meta), path("${meta.id}_FDR_*.txt"), emit: calls_fdr, optional: true
    tuple val(meta), path("${meta.id}*.bed"), emit: bed, optional: true
    tuple val(meta), path("${meta.id}_gene_cr.tsv"), emit: gene_cr, optional: true
    tuple val(meta), path("${meta.id}_stats.tsv"), emit: stats
    tuple val(meta), path("${meta.id}_hist.tsv"), emit: hist
    tuple val(meta), path("${meta.id}_stats.png"), emit: plot, optional: true
    tuple val(meta), path("*.log"), emit: log
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    def gtf_arg = gtf ? "--gtf ${gtf}" : ''
    """
    merantk call \\
        --fasta ${fasta} \\
        --bam ${bam} \\
        --out ${prefix}.txt \\
        ${gtf_arg} \\
        --procs ${task.cpus} \\
        ${args} \\
        2>&1 | tee ${prefix}.merantk.log
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.txt ${prefix}_stats.tsv ${prefix}_hist.tsv ${prefix}.merantk.log
    """
}
