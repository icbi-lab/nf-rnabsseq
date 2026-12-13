process MERANTK_COMPARE {
    tag "$meta.id"
    label 'process_single'

    container 'quay.io/icbi/merantk:2.0.0rc1'

    input:
    tuple val(meta), path(files_a, stageAs: 'a/*'), path(files_b, stageAs: 'b/*'), path(counts_a, stageAs: 'ca/*'), path(counts_b, stageAs: 'cb/*')
    tuple val(meta2), path(gtf)

    output:
    tuple val(meta), path("${meta.id}/*.txt"), emit: results
    tuple val(meta), path("${meta.id}/*.bed"), emit: bed, optional: true
    tuple val(meta), path("${meta.id}/compare_*.tsv"), emit: complete, optional: true
    tuple val(meta), path("${meta.id}/compare_*.png"), emit: plot, optional: true
    tuple val(meta), path("*_mqc.{tsv,png}"), emit: mqc, optional: true
    tuple val(meta), path("${meta.id}/*.merantk.log"), emit: log
    tuple val("${task.process}"), val('merantk'), eval('merantk --version | sed "s/merantk //"'), emit: versions_merantk, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def fa = files_a instanceof List ? files_a.join(',') : files_a
    def fb = files_b instanceof List ? files_b.join(',') : files_b
    def ca = counts_a instanceof List ? counts_a.join(',') : counts_a
    def cb = counts_b instanceof List ? counts_b.join(',') : counts_b
    // counts of every sample at the union of the sites: sites called in one group only get their counts in the other
    def counts_arg = (ca && cb && ca.toString() && cb.toString()) ? "--counts-a ${ca} --counts-b ${cb}" : ''
    def gtf_arg = gtf ? "--gtf ${gtf}" : ''
    """
    mkdir -p ${meta.id}
    merantk compare \
        --files-a ${fa} \
        --files-b ${fb} \
        --name-a ${meta.group_a} \
        --name-b ${meta.group_b} \
        --min-rep ${meta.min_rep ?: 1} \
        --out-dir ${meta.id} \
        ${counts_arg} ${gtf_arg} \
        ${args} \
        2>&1 | tee ${meta.id}/${meta.id}.merantk.log

    # MultiQC: summary table and figure of the contrast
    for f in ${meta.id}/compare_*_stats.tsv; do
        [ -e "\$f" ] && merantk_compare_mqc.py --id ${meta.id} --stats "\$f"
    done
    for f in ${meta.id}/compare_*.png; do
        [ -e "\$f" ] && cp "\$f" ${meta.id}_merantk_compare_mqc.png
    done
    true
    """

    stub:
    """
    mkdir -p ${meta.id}
    touch ${meta.id}/intersect_${meta.group_a}_${meta.group_b}.txt ${meta.id}/${meta.id}.merantk.log
    """
}
