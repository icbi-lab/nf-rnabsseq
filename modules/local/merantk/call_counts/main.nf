process MERANTK_CALL_COUNTS {
    tag "$meta.id"
    label 'process_high'

    conda "${projectDir}/modules/local/merantk/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
?         'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/18/18343b13b4493d3a2c42cba3e56b2132f65f8f0db4543b10df21f924bdf45a56/data'
:         'community.wave.seqera.io/library/python_star_hisat2_bowtie2_pruned:da12fffcd1c27aee' }"

    input:
    tuple val(meta), path(bam), path(bai), path(gene_cr)
    tuple val(meta2), path(fasta)
    tuple val(meta3), path(gtf)
    tuple val(meta4), path(sites)

    output:
    tuple val(meta), path("${meta.id}.counts.txt"), emit: counts
    tuple val(meta), path("*.log"), emit: log
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    def gtf_arg = gtf ? "--gtf ${gtf}" : ''
    def gene_cr_arg = gene_cr ? "--gene-cr-table ${gene_cr}" : ''
    """
    merantk call \\
        --fasta ${fasta} \\
        --bam ${bam} \\
        --out ${prefix}.counts.txt \\
        --counts-only \\
        --sites ${sites} \\
        ${gtf_arg} \\
        ${gene_cr_arg} \\
        --procs ${task.cpus} \\
        ${args} \\
        2>&1 | tee ${prefix}.counts.log
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.counts.txt ${prefix}.counts.log
    """
}
