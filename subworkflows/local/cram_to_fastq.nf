// Convert CRAM files to single-end or paired-end FASTQ files.

include { SAMTOOLS_COLLATEFASTQ } from '../../modules/nf-core/samtools/collatefastq/main'

workflow CRAM_TO_FASTQ {
    take:
        crams // channel: [ val(meta), path(cram) ]; meta.single_end selects output mode

    main:
        def no_reference = Channel.value([[id: 'reference'], [], []])
        SAMTOOLS_COLLATEFASTQ(crams, no_reference, false)

        def samtools_versions = SAMTOOLS_COLLATEFASTQ.out.versions_samtools
            .map { process_name, tool, version -> "${process_name}:\n  ${tool}: ${version}\n" }
            .collectFile(name: 'versions.yml')

        // Keep each conversion output separate; grouping and merging belongs to DATA_FETCH.
        def converted_reads = SAMTOOLS_COLLATEFASTQ.out.fastq
            .mix(SAMTOOLS_COLLATEFASTQ.out.fastq_other.filter { meta, reads -> meta.single_end.toString().toBoolean() })
            .mix(SAMTOOLS_COLLATEFASTQ.out.fastq_singleton.filter { meta, reads -> meta.single_end.toString().toBoolean() })

    emit:
        reads    = converted_reads
        versions = samtools_versions
}
