process SAMTOOLS_FASTQ {
    tag "$meta.id"
    label 'process_low'

    conda params.enable_conda ? 'bioconda::samtools=1.22.1' : ''
    container 'quay.io/biocontainers/samtools:1.22.1--h96c455f_0'

    input:
    tuple val(meta), path(input_cram)

    output:
    tuple val(meta), path("*_{1,2}.fastq.gz"), emit: reads
    tuple val(meta), path("*_other.fastq.gz"), emit: other_reads, optional: true
    tuple val(meta), path("*_singleton.fastq.gz"), emit: singleton_reads, optional: true
    path 'versions.yml', emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: meta.id
    def singleEnd = meta.single_end.toString().toBoolean()

    if (singleEnd) {
        """
        samtools fastq \\
            $args \\
            -@ $task.cpus \\
            -F 0x900 \\
            "$input_cram" \\
            | gzip --no-name > ${prefix}_1.fastq.gz

        cat <<-END_VERSIONS > versions.yml
        "${task.process}":
            samtools: \$(samtools --version | sed -n '1s/^samtools //p')
        END_VERSIONS
        """
    } else {
        """
        samtools collate \\
            -@ $task.cpus \\
            -u \\
            -O \\
            "$input_cram" \\
            | samtools fastq \\
                $args \\
                -@ $task.cpus \\
                -F 0x900 \\
                -1 ${prefix}_1.fastq \\
                -2 ${prefix}_2.fastq \\
                -0 ${prefix}_other.fastq \\
                -s ${prefix}_singleton.fastq \\
                -

        gzip --no-name ${prefix}_1.fastq ${prefix}_2.fastq ${prefix}_other.fastq ${prefix}_singleton.fastq

        cat <<-END_VERSIONS > versions.yml
        "${task.process}":
            samtools: \$(samtools --version | sed -n '1s/^samtools //p')
        END_VERSIONS
        """
    }

    stub:
    def prefix = task.ext.prefix ?: meta.id
    def singleEnd = meta.single_end.toString().toBoolean()
    def outputs = singleEnd ? ["${prefix}_1.fastq.gz"] : ["${prefix}_1.fastq.gz", "${prefix}_2.fastq.gz", "${prefix}_other.fastq.gz", "${prefix}_singleton.fastq.gz"]
    def createOutputs = outputs.collect { "printf '' | gzip --no-name > ${it}" }.join('\n')

    """
    $createOutputs
    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: stub
    END_VERSIONS
    """
}
