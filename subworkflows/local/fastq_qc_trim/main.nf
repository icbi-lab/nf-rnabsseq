//
// Read QC, adapter / quality trimming and QC of the trimmed reads
//

include { FASTQC as FASTQC_RAW  } from '../../../modules/nf-core/fastqc/main'
include { FASTQC as FASTQC_TRIM } from '../../../modules/nf-core/fastqc/main'
include { TRIMGALORE            } from '../../../modules/nf-core/trimgalore/main'
include { FASTP                 } from '../../../modules/nf-core/fastp/main'

workflow FASTQ_QC_TRIM {

    take:
    reads        // channel: [ val(meta), [ reads ] ]
    skip_fastqc  // boolean
    skip_trimming // boolean
    trimmer      // string: trimgalore | fastp

    main:
    def ch_multiqc_files = channel.empty()
    def ch_reads_out = reads

    if (!skip_fastqc) {
        FASTQC_RAW(reads)
        ch_multiqc_files = ch_multiqc_files.mix(FASTQC_RAW.out.zip.map { _meta, f -> f })
    }

    if (!skip_trimming) {
        if (trimmer == 'trimgalore') {
            TRIMGALORE(reads)
            ch_reads_out = TRIMGALORE.out.reads
            ch_multiqc_files = ch_multiqc_files.mix(TRIMGALORE.out.log.map { _meta, f -> f })
        } else if (trimmer == 'fastp') {
            FASTP(reads.map { meta, r -> [ meta, r, [] ] }, false, false, false)
            ch_reads_out = FASTP.out.reads
            ch_multiqc_files = ch_multiqc_files.mix(FASTP.out.json.map { _meta, f -> f })
        } else {
            error("Unknown trimmer '${trimmer}': use --trimmer trimgalore or --trimmer fastp")
        }
        if (!skip_fastqc) {
            FASTQC_TRIM(ch_reads_out)
            ch_multiqc_files = ch_multiqc_files.mix(FASTQC_TRIM.out.zip.map { _meta, f -> f })
        }
    }

    emit:
    reads         = ch_reads_out     // channel: [ val(meta), [ reads ] ]
    multiqc_files = ch_multiqc_files // channel: [ path(files) ]
}
