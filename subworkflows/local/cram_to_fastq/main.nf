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
    r1_count=\$(bgzip -cd ${reads[0]} | awk 'END { print NR / 4 }')
    r2_count=\$(bgzip -cd ${reads[1]} | awk 'END { print NR / 4 }')

    if [ "\$r1_count" -eq 0 ] || [ "\$r2_count" -eq 0 ]; then
        echo "ERROR: ${meta.id} is paired-end but has no usable paired reads (R1: \$r1_count, R2: \$r2_count)" >&2
        exit 1
    fi
    """

    stub:
    """
    true
    """
}

process VALIDATE_SINGLE_END_FASTQ {
    tag "${meta.id}"
    label 'process_low'

    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/31/315d2445cd42b0f5512fa37965a9c59bc93ae8614b7d105150caece6c61e2e71/data'
        : 'community.wave.seqera.io/library/htslib_samtools_xz:1595ae0727655963'}"

    input:
    tuple val(meta), path(fastq)

    output:
    tuple val(meta), path(fastq), emit: reads

    script:
    """
    read_count=\$(bgzip -cd ${fastq} | awk 'END { print NR / 4 }')

    if [ "\$read_count" -eq 0 ]; then
        echo "ERROR: ${meta.id} is single-end but has no usable reads in the expected 'other' FASTQ" >&2
        exit 1
    fi
    """

    stub:
    """
    true
    """
}

workflow CRAM_TO_FASTQ {
    take:
        crams // channel: [ val(meta), path(cram) ]; meta.single_end selects output mode

    main:
        def no_reference = channel.value([[id: 'reference'], [], []])
        // Collate records within each CRAM as part of conversion; this does not combine CRAMs.
        // Follow-up: report paired-end reads routed to singleton (or other) and unexpected single-end R1/R2 records.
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
