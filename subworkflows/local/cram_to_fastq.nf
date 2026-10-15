// Convert CRAM files to single-end or paired-end FASTQ files.

include { SAMTOOLS_FASTQ } from '../../modules/local/samtools/fastq/main'

workflow CRAM_TO_FASTQ {
    take:
        crams // channel: [ val(meta), path(cram) ]; meta.single_end selects output mode

    main:
        SAMTOOLS_FASTQ(crams)

    emit:
        reads    = SAMTOOLS_FASTQ.out.reads
        versions = SAMTOOLS_FASTQ.out.versions
}
