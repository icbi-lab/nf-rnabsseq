process MERANTK_ANNOTATE {
    tag "$meta.id"
    label 'process_single'

    conda "${projectDir}/modules/local/merantk/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
?         'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/18/18343b13b4493d3a2c42cba3e56b2132f65f8f0db4543b10df21f924bdf45a56/data'
:         'community.wave.seqera.io/library/python_star_hisat2_bowtie2_pruned:da12fffcd1c27aee' }"

    input:
    tuple val(meta), path(sites)
    tuple val(meta2), path(gtf)
    tuple val(meta3), path(fasta), path(fai)
    tuple path(snp_vcf), path(snp_index)
    path known_sites

    output:
    tuple val(meta), path("*.annotated.txt"), emit: annotated
    tuple val(meta), path("*_annot_stats.tsv"), emit: stats, optional: true
    tuple val(meta), path("*_annot_hist.tsv"), emit: hist, optional: true
    tuple val(meta), path("*_annot_stats.png"), emit: plot, optional: true
    tuple val(meta), path("*_logo.png"), emit: logo, optional: true
    tuple val(meta), path("*_logo_pfm.tsv"), emit: logo_pfm, optional: true
    tuple val(meta), path("*_logo_unflagged.png"), emit: logo_unflagged, optional: true
    tuple val(meta), path("*_logo_unflagged_pfm.tsv"), emit: logo_unflagged_pfm, optional: true
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    // secondary structure (ViennaRNA): unpaired probability and struct_flag of every site
    def structure = task.ext.structure ? "--structure ${task.ext.structure} --genome ${fasta} --parallel ${task.cpus} ${task.ext.structure_args ?: ''}" : ''
    if (!gtf) {
        // no annotation (sites in transcript coordinates): structure only, folded on the transcript sequence
        """
        merantk annotate \\
            --tab ${sites} \\
            --out ${prefix}.annotated.txt \\
            --summary ${prefix} \\
            ${structure}
        """
    } else {
        // classification of the sites: gene, region, mRNA position, motif (+ SNPs, known sites, structure)
        def classify = task.ext.classify ? "--classify --summary ${prefix}" : ''
        def struct_arg = task.ext.classify ? structure : ''
        def snp_arg = task.ext.classify && snp_vcf ? "--snp-vcf ${snp_vcf}" : ''
        def known_arg = task.ext.classify && known_sites ? "--known-sites ${known_sites}" : ''
        """
        merantk annotate \\
            --tab ${sites} \\
            --gff ${gtf} \\
            --gtf \\
            --out ${prefix}.annotated.txt \\
            ${classify} ${struct_arg} ${snp_arg} ${known_arg} \\
            ${args}
        """
    }

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.annotated.txt
    """
}
