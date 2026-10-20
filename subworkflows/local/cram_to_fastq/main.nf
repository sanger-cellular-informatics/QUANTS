// Convert CRAM files to single-end or paired-end FASTQ files.

include { SAMTOOLS_COLLATEFASTQ } from '../../../modules/nf-core/samtools/collatefastq/main'

process COUNT_FASTQ_SINGLETONS {
    tag "${meta.id}"
    label 'process_low'

    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/31/315d2445cd42b0f5512fa37965a9c59bc93ae8614b7d105150caece6c61e2e71/data'
        : 'community.wave.seqera.io/library/htslib_samtools_xz:1595ae0727655963'}"

    input:
    tuple val(meta), path(singleton_fastq)

    output:
    tuple val(meta), path('singleton_count.tsv'), emit: counts

    script:
    """
    singleton_count=\$(bgzip -cd ${singleton_fastq} | awk 'END { print NR / 4 }')
    printf 'sample\\tsingleton_reads\\n%s\\t%s\\n' '${meta.id}' "\$singleton_count" > singleton_count.tsv
    if [ "\$singleton_count" -gt 0 ]; then
        echo "WARNING: ${meta.id} has \$singleton_count read(s) without a mate; see singleton_count.tsv" >&2
    fi
    """

    stub:
    """
    printf 'sample\\tsingleton_reads\\n%s\\t0\\n' '${meta.id}' > singleton_count.tsv
    """
}

workflow CRAM_TO_FASTQ {
    take:
        crams // channel: [ val(meta), path(cram) ]; meta.single_end selects output mode

    main:
        def no_reference = channel.value([[id: 'reference'], [], []])
        // Collate records within each CRAM as part of conversion; this does not combine CRAMs.
        SAMTOOLS_COLLATEFASTQ(crams, no_reference, false)

        def samtools_versions = SAMTOOLS_COLLATEFASTQ.out.versions_samtools
            .map { process_name, tool, version -> "${process_name}:\n  ${tool}: ${version}\n" }
            .collectFile(name: 'versions.yml')

        // Emit only the expected read layout on `reads`: category 0 for SE, paired R1/R2 for PE.
        def converted_reads = SAMTOOLS_COLLATEFASTQ.out.fastq_other.filter { meta, reads -> meta.single_end }
            .mix(SAMTOOLS_COLLATEFASTQ.out.fastq.filter { meta, reads -> !meta.single_end })

        // Keep non-primary categories available separately rather than mixing or dropping them.
        def singleton_reads = SAMTOOLS_COLLATEFASTQ.out.fastq_singleton
        COUNT_FASTQ_SINGLETONS(singleton_reads)
        def paired_end_other = SAMTOOLS_COLLATEFASTQ.out.fastq_other
            .filter { meta, reads -> !meta.single_end }
        def se_flagged_reads = SAMTOOLS_COLLATEFASTQ.out.fastq
            .filter { meta, reads -> meta.single_end }

    emit:
        reads                  = converted_reads
        singletons             = singleton_reads
        singleton_counts      = COUNT_FASTQ_SINGLETONS.out.counts
        other                  = paired_end_other
        unexpected_single_end  = se_flagged_reads
        versions               = samtools_versions
}
