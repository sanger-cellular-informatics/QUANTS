// Convert CRAM files to single-end or paired-end FASTQ files.

include { SAMTOOLS_COLLATEFASTQ } from '../../../modules/nf-core/samtools/collatefastq/main'
include { VALIDATE_PAIRED_FASTQ; VALIDATE_SINGLE_END_FASTQ } from '../../../modules/local/validate_fastq/main'

workflow CRAM_TO_FASTQ {
    take:
        crams // channel: [ val(meta), path(cram) ]; meta.single_end selects output mode

    main:
        def no_reference = channel.value([[id: 'reference'], [], []])
        // Collate records within each CRAM as part of conversion; this does not combine CRAMs.
        // TODO: Report paired-end reads routed to singleton (or other) and unexpected single-end R1/R2 records.
        SAMTOOLS_COLLATEFASTQ(crams, no_reference, false)

        // Emit only the expected read layout on `reads`: category 0 for SE, paired R1/R2 for PE.
        def paired_fastqs = SAMTOOLS_COLLATEFASTQ.out.fastq
            .filter { meta, _reads -> !meta.single_end }
        VALIDATE_PAIRED_FASTQ(paired_fastqs)

        def single_fastqs = SAMTOOLS_COLLATEFASTQ.out.fastq_other
            .filter { meta, _reads -> meta.single_end }
        VALIDATE_SINGLE_END_FASTQ(single_fastqs)

        def ch_expected_reads = VALIDATE_SINGLE_END_FASTQ.out.reads
            .mix(VALIDATE_PAIRED_FASTQ.out.reads)

    emit:
        reads = ch_expected_reads
}
