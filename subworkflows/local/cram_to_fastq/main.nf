// Convert CRAM files to single-end or paired-end FASTQ files.

include { SAMTOOLS_COLLATEFASTQ } from '../../../modules/nf-core/samtools/collatefastq/main'

process VALIDATE_PAIRED_FASTQ {
    tag "${meta.id}"
    label 'process_low'

    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/31/315d2445cd42b0f5512fa37965a9c59bc93ae8614b7d105150caece6c61e2e71/data'
        : 'community.wave.seqera.io/library/htslib_samtools_xz:1595ae0727655963'}"

    input:
    tuple val(meta), path(reads)

    output:
    tuple val(meta), path(reads), emit: reads

    script:
    """
    if [ ${reads.size()} -ne 2 ]; then
        echo "ERROR: ${meta.id} is paired-end but did not produce both R1 and R2 FASTQ files" >&2
        exit 1
    fi

    r1_count=\$(bgzip -cd ${reads[0]} | awk 'END { print NR / 4 }')
    r2_count=\$(bgzip -cd ${reads[1]} | awk 'END { print NR / 4 }')

    if [ "\$r1_count" -eq 0 ] || [ "\$r2_count" -eq 0 ]; then
        echo "ERROR: ${meta.id} is paired-end but has no usable paired reads (R1: \$r1_count, R2: \$r2_count)" >&2
        exit 1
    fi
    if [ "\$r1_count" -ne "\$r2_count" ]; then
        echo "ERROR: ${meta.id} has unequal paired FASTQ read counts (R1: \$r1_count, R2: \$r2_count)" >&2
        exit 1
    fi
    """

    stub:
    """
    true
    """
}

process COUNT_FASTQ_CATEGORIES {
    tag "${meta.id}:${category}"
    label 'process_low'

    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/31/315d2445cd42b0f5512fa37965a9c59bc93ae8614b7d105150caece6c61e2e71/data'
        : 'community.wave.seqera.io/library/htslib_samtools_xz:1595ae0727655963'}"

    input:
    tuple val(meta), val(category), path(fastq)

    output:
    tuple val(meta), val(category), path('fastq_category_count.tsv'), emit: counts

    script:
    """
    read_count=\$(bgzip -cd ${fastq} | awk 'END { print NR / 4 }')
    printf 'sample\\tcategory\\treads\\n%s\\t%s\\t%s\\n' '${meta.id}' '${category}' "\$read_count" > fastq_category_count.tsv
    if [ "\$read_count" -gt 0 ]; then
        echo "WARNING: ${meta.id} has \$read_count read(s) in samtools ${category} output; see fastq_category_count.tsv" >&2
    fi
    """

    stub:
    """
    printf 'sample\\tcategory\\treads\\n%s\\t%s\\t0\\n' '${meta.id}' '${category}' > fastq_category_count.tsv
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
        def paired_fastqs = SAMTOOLS_COLLATEFASTQ.out.fastq
            .filter { meta, reads -> !meta.single_end }
        VALIDATE_PAIRED_FASTQ(paired_fastqs)
        def converted_reads = SAMTOOLS_COLLATEFASTQ.out.fastq_other
            .filter { meta, reads -> meta.single_end }
            .mix(VALIDATE_PAIRED_FASTQ.out.reads)

        // Keep non-primary categories available separately rather than mixing or dropping them.
        def singleton_reads = SAMTOOLS_COLLATEFASTQ.out.fastq_singleton
        def paired_end_other = SAMTOOLS_COLLATEFASTQ.out.fastq_other
            .filter { meta, reads -> !meta.single_end }
        def fastq_categories = singleton_reads
            .map { meta, reads -> tuple(meta, 'singleton', reads) }
            .mix(paired_end_other.map { meta, reads -> tuple(meta, 'other', reads) })
        COUNT_FASTQ_CATEGORIES(fastq_categories)
        def se_flagged_reads = SAMTOOLS_COLLATEFASTQ.out.fastq
            .filter { meta, reads -> meta.single_end }
        def singleton_count_reports = COUNT_FASTQ_CATEGORIES.out.counts
            .filter { meta, category, count_file -> category == 'singleton' }
            .map { meta, category, count_file -> tuple(meta, count_file) }
        def other_count_reports = COUNT_FASTQ_CATEGORIES.out.counts
            .filter { meta, category, count_file -> category == 'other' }
            .map { meta, category, count_file -> tuple(meta, count_file) }

    emit:
        reads                  = converted_reads
        singletons             = singleton_reads
        singleton_counts      = singleton_count_reports
        other                  = paired_end_other
        other_counts           = other_count_reports
        unexpected_single_end  = se_flagged_reads
        versions               = samtools_versions
}
