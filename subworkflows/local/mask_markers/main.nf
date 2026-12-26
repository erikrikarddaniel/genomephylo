include { BMGE } from '../../../modules/local/bmge/main'

workflow MASK_MARKERS {

    take:
    ch_alignments // channel: [ val(meta), path(alignment) ]

    main:
    BMGE(ch_alignments)

    // BMGE writes an empty file when it removes every column
    def ch_masked = BMGE.out.alignment
        .toList()
        .flatMap { results ->
            if (results && results.every { _meta, fasta -> fasta.size() == 0 }) {
                error("No marker has a column left after masking")
            }
            results
        }
        .branch { _meta, fasta ->
            kept: fasta.size() > 0
            empty: true
        }

    ch_masked.empty
        .map { meta, _fasta -> meta.id }
        .toSortedList()
        .filter { markers -> markers }
        .subscribe { markers -> log.warn("Markers with no column left after masking: ${markers.join(' ')}") }

    emit:
    alignments = ch_masked.kept // channel: [ val(meta), path(alignment) ]
}
