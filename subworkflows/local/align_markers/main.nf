include { CLUSTALO_ALIGN } from '../../../modules/nf-core/clustalo/align/main'
include { MAFFT_ALIGN    } from '../../../modules/nf-core/mafft/align/main'

workflow ALIGN_MARKERS {

    take:
    ch_proteins // channel: path or list of paths, one FASTA file per marker
    aligner     // string: 'mafft' or 'clustalo'

    main:
    def ch_markers = ch_proteins
        .flatMap { files ->
            def fastas = [ files ].flatten()
            if (fastas.every { fasta -> fasta.countFasta() < 4 }) {
                error("No marker has sequences from 4 or more genomes, see genomes.tsv and markers.tsv in marker_selection/")
            }
            fastas
        }
        .branch { fasta ->
            align: fasta.countFasta() >= 4
            skip: true
        }

    // Fewer than 4 sequences have no branching order to estimate
    ch_markers.skip
        .map { fasta -> fasta.baseName }
        .toSortedList()
        .filter { markers -> markers }
        .subscribe { markers -> log.warn("Markers not aligned, fewer than 4 sequences: ${markers.join(' ')}") }

    def ch_input = ch_markers.align.map { fasta -> [ [ id: fasta.baseName ], fasta ] }
    def ch_alignments
    if (aligner == 'clustalo') {
        CLUSTALO_ALIGN(ch_input, [ [:], [] ], [], [], [], [], false)
        ch_alignments = CLUSTALO_ALIGN.out.alignment
    } else {
        MAFFT_ALIGN(ch_input, [ [:], [] ], [ [:], [] ], [ [:], [] ], [ [:], [] ], [ [:], [] ], false)
        ch_alignments = MAFFT_ALIGN.out.fas
    }

    emit:
    alignments = ch_alignments // channel: [ val(meta), path(alignment) ]
}
