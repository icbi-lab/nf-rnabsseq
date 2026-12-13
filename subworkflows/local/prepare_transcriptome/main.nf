//
// Prepare the transcriptome reference of meRanT: transcript sequences (given, or derived from genome and
// GTF with gffread), the transcript to gene map and the bisulfite (C->T) Bowtie2 index
//

include { PREPARE_GENOME             } from '../prepare_genome/main'
include { GFFREAD                    } from '../../../modules/nf-core/gffread/main'
include { GUNZIP as GUNZIP_TRANSCRIPTS } from '../../../modules/nf-core/gunzip/main'
include { SAMTOOLS_FAIDX             } from '../../../modules/nf-core/samtools/faidx/main'
include { MERANTK_T_ID2GENE          } from '../../../modules/local/merantk/t/id2gene/main'
include { MERANTK_T_MKBSIDX          } from '../../../modules/local/merantk/t/mkbsidx/main'

workflow PREPARE_TRANSCRIPTOME {

    take:
    transcript_fasta // string or null: transcript FASTA (may be gzipped); default: derived from genome + GTF
    transcript_map   // string or null: transcript -> gene map (id<TAB>gene<TAB>length); default: derived from the GTF
    transcript_index // string or null: prebuilt meRanT index directory
    genome_fasta     // string or null: genome FASTA, to derive the transcripts
    gtf              // string or null: GTF annotation
    additional_fasta // string or null: extra sequences (spike-ins) added to genome and annotation

    main:
    if (!transcript_map && !gtf) {
        error("Please give a GTF (--gtf) to derive the transcript to gene map, or the map itself (--transcript_map)")
    }

    def ch_gtf = channel.value([ [ id: 'none' ], [] ])
    def ch_tfa
    if (transcript_fasta) {
        ch_tfa = channel.value([ [ id: 'transcripts' ], file(transcript_fasta, checkIfExists: true) ])
        if (transcript_fasta.endsWith('.gz')) {
            ch_tfa = GUNZIP_TRANSCRIPTS(ch_tfa).gunzip
        }
        if (gtf) {
            ch_gtf = channel.value([ [ id: 'annotation' ], file(gtf, checkIfExists: true) ])
        }
    } else {
        if (!genome_fasta || !gtf) {
            error("Please give a transcript FASTA (--transcript_fasta) or a genome (--genome_fasta) and annotation (--gtf) to derive it")
        }
        PREPARE_GENOME(genome_fasta, gtf, additional_fasta, 'none', null, null)
        ch_gtf = PREPARE_GENOME.out.gtf
        GFFREAD(ch_gtf, PREPARE_GENOME.out.fasta.map { _meta, f -> f })
        ch_tfa = GFFREAD.out.gffread_fasta
    }

    // transcript -> gene map: from the GTF alone (no transcript FASTA needed), unless given directly.
    // The guard above guarantees gtf is set whenever transcript_map isn't.
    def ch_map
    if (transcript_map) {
        ch_map = channel.value([ [ id: 'id2gene' ], file(transcript_map, checkIfExists: true) ])
    } else {
        ch_map = MERANTK_T_ID2GENE(ch_gtf).map
    }

    // FASTA index (samtools stats)
    SAMTOOLS_FAIDX(ch_tfa.map { meta, f -> [ meta, f, [] ] }, false)
    def ch_tfa_fai = ch_tfa.join(SAMTOOLS_FAIDX.out.fai)

    // bisulfite index
    def ch_index
    if (transcript_index) {
        ch_index = channel.value([ [ id: 'merant_index' ], file(transcript_index, checkIfExists: true, type: 'dir') ])
    } else {
        ch_index = MERANTK_T_MKBSIDX(ch_tfa).index
    }

    // value channels (a process fed with value channels gives a value channel); the join gives a queue channel
    emit:
    fasta     = ch_tfa             // channel: [ val(meta), path(transcripts) ]
    fasta_fai = ch_tfa_fai.first() // channel: [ val(meta), path(transcripts), path(fai) ]
    id2gene   = ch_map             // channel: [ val(meta), path(id2gene) ]
    index     = ch_index           // channel: [ val(meta), path(index) ]
    gtf       = ch_gtf             // channel: [ val(meta), path(gtf) ] (empty path without a GTF)
}
