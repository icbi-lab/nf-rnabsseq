//
// Prepare the reference: decompress, add extra sequences (e.g. spike-ins), build the bisulfite index
//

include { GUNZIP as GUNZIP_FASTA            } from '../../../modules/nf-core/gunzip/main'
include { GUNZIP as GUNZIP_GTF              } from '../../../modules/nf-core/gunzip/main'
include { GUNZIP as GUNZIP_ADDITIONAL_FASTA } from '../../../modules/nf-core/gunzip/main'
include { SAMTOOLS_FAIDX                   } from '../../../modules/nf-core/samtools/faidx/main'
include { CUSTOM_CATADDITIONALFASTA         } from '../../../modules/nf-core/custom/catadditionalfasta/main'
include { MERANTK_GS_MKBSIDX                } from '../../../modules/local/merantk/gs/mkbsidx/main'
include { MERANTK_GH_MKBSIDX                } from '../../../modules/local/merantk/gh/mkbsidx/main'

workflow PREPARE_GENOME {

    take:
    fasta            // string: genome FASTA (may be gzipped)
    gtf              // string: GTF annotation (may be gzipped)
    additional_fasta // string or null: extra sequences (spike-ins) to add to the genome and annotation
    aligner          // string: star | hisat2
    merangs_index    // string or null: prebuilt meRanGs index
    merangh_index    // string or null: prebuilt meRanGh index

    main:
    def ch_fasta = channel.value([ [ id: 'genome' ], file(fasta, checkIfExists: true) ])
    def ch_gtf   = channel.value([ [ id: 'genome' ], file(gtf, checkIfExists: true) ])

    // decompress
    if (fasta.endsWith('.gz')) {
        ch_fasta = GUNZIP_FASTA(ch_fasta).gunzip
    }
    if (gtf.endsWith('.gz')) {
        ch_gtf = GUNZIP_GTF(ch_gtf).gunzip
    }

    // spike-ins etc.
    if (additional_fasta) {
        def ch_add = channel.value([ [ id: 'additional' ], file(additional_fasta, checkIfExists: true) ])
        if (additional_fasta.endsWith('.gz')) {
            ch_add = GUNZIP_ADDITIONAL_FASTA(ch_add).gunzip
        }
        CUSTOM_CATADDITIONALFASTA(
            ch_fasta.join(ch_gtf),
            ch_add,
            'spikein'
        )
        ch_fasta = CUSTOM_CATADDITIONALFASTA.out.fasta
        ch_gtf   = CUSTOM_CATADDITIONALFASTA.out.gtf
    }

    // FASTA index
    SAMTOOLS_FAIDX(ch_fasta.map { meta, f -> [ meta, f, [] ] }, false)
    def ch_fasta_fai = ch_fasta.join(SAMTOOLS_FAIDX.out.fai)

    // bisulfite index (the C->T and G->A converted references of the selected aligner)
    def ch_index = channel.empty()
    if (aligner == 'star') {
        if (merangs_index) {
            ch_index = channel.value([ [ id: 'merangs_index' ], file(merangs_index, checkIfExists: true, type: 'dir') ])
        } else {
            ch_index = MERANTK_GS_MKBSIDX(ch_fasta, params.index_use_gtf ? ch_gtf : channel.value([ [ id: 'none' ], [] ])).index
        }
    } else if (aligner == 'hisat2') {
        if (merangh_index) {
            ch_index = channel.value([ [ id: 'merangh_index' ], file(merangh_index, checkIfExists: true, type: 'dir') ])
        } else {
            ch_index = MERANTK_GH_MKBSIDX(ch_fasta).index
        }
    } else if (aligner == 'none') {
        // only the prepared FASTA and GTF are needed (transcriptome derivation)
        ch_index = channel.empty()
    } else {
        error("Unknown aligner '${aligner}': use --aligner star, hisat2 or bowtie2")
    }

    // the reference is used by every sample: value channels (a one-item queue channel would
    // limit downstream processes to a single task)
    emit:
    fasta     = ch_fasta.first()     // channel: [ val(meta), path(fasta) ]
    fasta_fai = ch_fasta_fai.first() // channel: [ val(meta), path(fasta), path(fai) ]
    gtf       = ch_gtf.first()       // channel: [ val(meta), path(gtf) ]
    index     = ch_index.first()     // channel: [ val(meta), path(index) ]
}
