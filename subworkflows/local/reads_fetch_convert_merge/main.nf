include { IRODS_IGET            } from '../../../modules/local/irods/iget/main'
include { CAT_FASTQ             } from '../../../modules/nf-core/cat/fastq/main'

include { CRAM_CONVERT_TO_FASTQ } from '../cram_convert_to_fastq/main'

workflow READS_FETCH_CONVERT_MERGE {

    take:
    ch_reads   // channel: [ val(meta), [ reads ] ]
    input_type // string: 'fastq' | 'cram'

    main:
    // Retrieve reads from iRODS (if needed)
    // Note error message deals with following example: ['irods://s1_r1.fq', 's1_r2.fq']
    ch_reads
        .map { meta, reads ->
            def n_irods = reads.count { read_path -> read_path.toString().startsWith('irods://') }
            if (n_irods > 0 && n_irods < reads.size()) {
                error("Sample '${meta.id}': paired reads must be either all iRODS (irods://) or all local!")
            }
            tuple(meta, reads)
        }
        .branch { _meta, reads ->
            irods: reads.any { read_paths -> read_paths.toString().startsWith('irods://') }
            local: true
        }
        .set { ch_split }

    ch_irods = ch_split.irods.map { meta, reads ->
        tuple(meta, reads.collect { read_path -> read_path.toString().replaceFirst('^irods://', '') })
    }
    IRODS_IGET(ch_irods)

    ch_reads_all = ch_split.local.mix(IRODS_IGET.out.local_files)

    // Convert CRAM to FASTQ (if needed)
    if (input_type == 'cram') {
        CRAM_CONVERT_TO_FASTQ(ch_reads_all)
        ch_fastq = CRAM_CONVERT_TO_FASTQ.out.reads
    }
    else if (input_type == 'fastq') {
        ch_fastq = ch_reads_all
    }

    // Group by sample
    // Note: entries for the same sample are not sorted, meaning their order follows groupTuple arrival order (e.g.
    // after iRODS download / CRAM conversion), not samplesheet order. As such, which entry's reads come first in the
    // merged FASTQ may differ between runs.
    ch_fastq
        .map { meta, fastq -> tuple(meta.id, [meta, fastq]) }
        .groupTuple()
        .map { _id, val ->
            def meta = val[0][0]
            def reads = val.collect { row -> row[1] }.flatten()
            tuple(meta, reads)
        }
        .set{ ch_grouped }

    // Merge by sample – note this always runs even when a sample has only one entry
    CAT_FASTQ(ch_grouped)

    emit:
    reads = CAT_FASTQ.out.reads // channel: [ val(meta), [ reads ] ]
}
