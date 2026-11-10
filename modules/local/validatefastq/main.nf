process VALIDATEFASTQ {
    tag "${meta.id}"
    label 'process_low'

    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/31/315d2445cd42b0f5512fa37965a9c59bc93ae8614b7d105150caece6c61e2e71/data'
        : 'community.wave.seqera.io/library/htslib_samtools_xz:1595ae0727655963'}"

    input:
    tuple val(meta), path(reads), val(single_end)

    output:
    tuple val(meta), path(reads), emit: reads

    script:
    if (single_end) {
        """
        read_count=\$(bgzip -cd ${reads} | awk 'END { print NR / 4 }')

        if [ "\$read_count" -eq 0 ]; then
            echo "ERROR: ${meta.id} is single-end but has no reads in the 'other' FASTQ file" >&2
            exit 1
        fi
        """
    } else {
        """
        r1_count=\$(bgzip -cd ${reads[0]} | awk 'END { print NR / 4 }')
        r2_count=\$(bgzip -cd ${reads[1]} | awk 'END { print NR / 4 }')

        if [ "\$r1_count" -eq 0 ] || [ "\$r2_count" -eq 0 ]; then
            echo "ERROR: ${meta.id} is paired-end but has no paired reads (R1: \$r1_count, R2: \$r2_count)" >&2
            exit 1
        fi
        """
    }

    stub:
    """
    true
    """
}
