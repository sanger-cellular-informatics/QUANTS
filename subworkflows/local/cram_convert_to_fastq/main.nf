// Convert CRAM files to single-end or paired-end FASTQ files.

include { SAMTOOLS_COLLATEFASTQ } from '../../../modules/nf-core/samtools/collatefastq/main'
include { VALIDATEFASTQ } from '../../../modules/local/validatefastq/main'

workflow CRAM_CONVERT_TO_FASTQ {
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
            .map { meta, reads -> tuple(meta, reads, false) }

        def single_fastqs = SAMTOOLS_COLLATEFASTQ.out.fastq_other
            .filter { meta, _reads -> meta.single_end }
            .map { meta, reads -> tuple(meta, reads, true) }

        VALIDATEFASTQ(paired_fastqs.mix(single_fastqs))

    emit:
        reads = VALIDATEFASTQ.out.reads
}
