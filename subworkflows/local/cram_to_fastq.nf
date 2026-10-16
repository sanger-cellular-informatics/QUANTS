// Convert CRAM files to single-end or paired-end FASTQ files.

include { SAMTOOLS_COLLATEFASTQ } from '../../modules/nf-core/samtools/collatefastq/main'
include { SAMTOOLS_FASTQ } from '../../modules/nf-core/samtools/fastq/main'
include { CAT_FASTQ } from '../../modules/nf-core/cat/fastq/main'

workflow CRAM_TO_FASTQ {
    take:
        crams // channel: [ val(meta), path(cram) ]; meta.single_end selects output mode

    main:
        def split_crams = crams.branch { meta, cram ->
            single_end: meta.single_end.toString().toBoolean()
            paired_end: !meta.single_end.toString().toBoolean()
        }

        // samtools/fastq routes unpaired reads to its "other" output. Combine that
        // channel with its R1 output so SE reads with different SAM flags are retained.
        SAMTOOLS_FASTQ(split_crams.single_end, false)
        def single_end_read_files = SAMTOOLS_FASTQ.out.fastq
            .map { meta, reads -> [meta, reads instanceof List ? reads : [reads]] }
            .mix(SAMTOOLS_FASTQ.out.other.map { meta, reads -> [meta, [reads]] })
            .groupTuple()
            .map { meta, read_sets -> [meta, read_sets.flatten()] }
        CAT_FASTQ(single_end_read_files)

        // Paired-end samples use nf-core's combined collate+fastq module.
        def no_reference = Channel.value([[id: 'reference'], [], []])
        SAMTOOLS_COLLATEFASTQ(split_crams.paired_end, no_reference, false)

        def samtools_versions = SAMTOOLS_FASTQ.out.versions_samtools
            .mix(SAMTOOLS_COLLATEFASTQ.out.versions_samtools)
            .mix(CAT_FASTQ.out.versions_cat)
            .unique()
            .map { process_name, tool, version -> "${process_name}:\n  ${tool}: ${version}\n" }
            .collectFile(name: 'versions.yml')

        def converted_reads = CAT_FASTQ.out.reads.mix(SAMTOOLS_COLLATEFASTQ.out.fastq)

    emit:
        reads    = converted_reads
        versions = samtools_versions
}
