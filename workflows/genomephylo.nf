/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
include { MULTIQC                } from '../modules/nf-core/multiqc/main'
include { BUSCO_BUSCO            } from '../modules/nf-core/busco/busco/main'
include { BUSCO_DOWNLOAD         } from '../modules/nf-core/busco/download/main'
include { SELECT_MARKERS         } from '../modules/local/select_markers/main'
include { MARKER_PROTEINS        } from '../modules/local/marker_proteins/main'
include { CONCATENATE_MARKERS    } from '../modules/local/concatenate_markers/main'
include { RAXMLNG_CHECKMODEL     } from '../modules/local/raxmlng_checkmodel/main'
include { RAXMLNG_ALL            } from '../modules/nf-core/raxmlng/all/main'
include { UNTAR as UNTAR_LINEAGE } from '../modules/nf-core/untar/main'
include { ALIGN_MARKERS          } from '../subworkflows/local/align_markers/main'
include { MASK_MARKERS           } from '../subworkflows/local/mask_markers/main'
include { paramsSummaryMap       } from 'plugin/nf-schema'
include { paramsSummaryMultiqc   } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { softwareVersionsToYAML } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { methodsDescriptionText } from '../subworkflows/local/utils_nfcore_genomephylo_pipeline'
include { lineageModel           } from '../subworkflows/local/utils_nfcore_genomephylo_pipeline'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow GENOMEPHYLO {

    take:
    ch_genomes     // channel: [ val(meta), path(fasta) ]
    busco_lineage
    busco_lineage_path
    min_marker_occupancy
    min_genome_occupancy
    aligner
    substitution_model
    unpartitioned
    multiqc_config
    multiqc_logo
    multiqc_methods_description
    outdir

    main:

    def ch_versions = channel.empty()
    def ch_multiqc_files = channel.empty()

    //
    // MODULE: BUSCO gene models and marker search
    //
    def lineage = busco_lineage
    def ch_lineage_dir
    if (busco_lineage_path) {
        // BUSCO only treats the lineage as a local one if it is given as a path
        lineage = "./${busco_lineage}"
        def source = file(busco_lineage_path, checkIfExists: true)
        if (busco_lineage_path ==~ /.*\.(tar|tar\.gz|tgz)$/) {
            UNTAR_LINEAGE(channel.value([ [ id: busco_lineage ], source ]))
            ch_lineage_dir = UNTAR_LINEAGE.out.untar.map { _meta, dir -> dir }
        } else {
            if (source.name != busco_lineage) {
                error("--busco_lineage ${busco_lineage} does not match the directory name of --busco_lineage_path: ${source.name}")
            }
            ch_lineage_dir = channel.value(source)
        }
    } else {
        BUSCO_DOWNLOAD(channel.value(busco_lineage))
        ch_lineage_dir = BUSCO_DOWNLOAD.out.download_dir
    }

    // Checked before BUSCO, which can run for days
    def ch_enough_genomes = ch_genomes
        .toList()
        .flatMap { genomes ->
            if (genomes.size() < 4) {
                error("At least 4 genomes are needed for a tree, --input has ${genomes.size()}")
            }
            genomes
        }
    def model = substitution_model
    if (!model) {
        model = lineageModel(busco_lineage, file("${projectDir}/assets/lineage_models.tsv", checkIfExists: true))
        log.info("Substitution model: ${model}, the default for --busco_lineage ${busco_lineage}")
    }
    RAXMLNG_CHECKMODEL(model)
    def ch_busco_genomes = ch_enough_genomes
        .combine(RAXMLNG_CHECKMODEL.out.model)
        .map { meta, fasta, _model -> [ meta, fasta ] }
    BUSCO_BUSCO(ch_busco_genomes, 'genome', lineage, ch_lineage_dir, [], true)
    ch_multiqc_files = ch_multiqc_files.mix(BUSCO_BUSCO.out.short_summaries_txt.map { _meta, txt -> txt })

    //
    // MODULE: Select markers and genomes for the alignments
    //
    // Every table is called full_table.tsv, so each gets the name of its genome
    def ch_full_tables = BUSCO_BUSCO.out.full_table
        .collectFile { meta, table -> [ "${meta.id}.full_table.tsv", table ] }
        .toSortedList { a, b -> a.name <=> b.name }
    SELECT_MARKERS(
        ch_genomes.map { meta, _fasta -> meta.id }.toSortedList(),
        ch_full_tables,
        min_marker_occupancy,
        min_genome_occupancy
    )
    ch_multiqc_files = ch_multiqc_files.mix(SELECT_MARKERS.out.multiqc)
    SELECT_MARKERS.out.genomes
        .splitCsv(sep: '\t', header: true)
        .filter { row -> row.kept == 'no' }
        .subscribe { row -> log.warn("Genome dropped by --min_genome_occupancy: ${row.genome}") }

    //
    // MODULE: Proteins of each selected marker, for the alignments
    //
    def ch_sequences = BUSCO_BUSCO.out.seq_dir
        .toSortedList { a, b -> a[0].id <=> b[0].id }
        .map { pairs -> [ pairs.collect { meta, _dir -> meta.id }, pairs.collect { _meta, dir -> dir } ] }
    MARKER_PROTEINS(
        SELECT_MARKERS.out.genomes,
        SELECT_MARKERS.out.markers,
        SELECT_MARKERS.out.genome_by_marker,
        ch_sequences
    )

    //
    // SUBWORKFLOW: Align the proteins of each marker
    //
    ALIGN_MARKERS(MARKER_PROTEINS.out.proteins, aligner)

    //
    // SUBWORKFLOW: Remove the columns of each alignment that are too gappy or variable
    //
    MASK_MARKERS(ALIGN_MARKERS.out.alignments)

    //
    // MODULE: Join the masked alignments into one supermatrix with a partition per marker
    //
    CONCATENATE_MARKERS(
        SELECT_MARKERS.out.genomes,
        SELECT_MARKERS.out.markers,
        MASK_MARKERS.out.alignments
            .map { _meta, fasta -> fasta }
            .toSortedList { a, b -> a.name <=> b.name },
        model
    )
    ch_multiqc_files = ch_multiqc_files.mix(CONCATENATE_MARKERS.out.multiqc)
    CONCATENATE_MARKERS.out.empty_genomes
        .splitText()
        .subscribe { genome -> log.warn("Genome left out of the supermatrix, without any residue: ${genome.trim()}") }

    //
    // MODULE: Maximum likelihood tree of the supermatrix, with branch support
    //
    // The command line gives the string 'false', which is true
    def one_model = unpartitioned.toString().toBoolean()
    RAXMLNG_ALL(
        CONCATENATE_MARKERS.out.supermatrix
            .combine(CONCATENATE_MARKERS.out.partitions)
            .map { fasta, partitions -> [ [ id: 'genomephylo' ], fasta, [], model, [], one_model ? [] : partitions, [], 42 ] }
    )

    //
    // Collate and save software versions
    //
    def topic_versions = channel.topic("versions")
        .distinct()
        .branch { entry ->
            versions_file: entry instanceof Path
            versions_tuple: true
        }

    def topic_versions_string = topic_versions.versions_tuple
        .map { process, tool, version ->
            [ process[process.lastIndexOf(':')+1..-1], "  ${tool}: ${version}" ]
        }
        .groupTuple(by:0)
        .map { process, tool_versions ->
            tool_versions.unique().sort()
            "${process}:\n${tool_versions.join('\n')}"
        }

    def ch_collated_versions = softwareVersionsToYAML(ch_versions.mix(topic_versions.versions_file))
        .mix(topic_versions_string)
        .collectFile(
            storeDir: "${outdir}/pipeline_info",
            name: 'nf_core_'  +  'genomephylo_software_'  + 'mqc_'  + 'versions.yml',
            sort: true,
            newLine: true
        )

    //
    // MODULE: MultiQC
    //
    ch_multiqc_files = ch_multiqc_files.mix(ch_collated_versions)
    def ch_summary_params = paramsSummaryMap(workflow, parameters_schema: "nextflow_schema.json")
    def ch_workflow_summary = channel.value(paramsSummaryMultiqc(ch_summary_params))
    ch_multiqc_files = ch_multiqc_files.mix(ch_workflow_summary.collectFile(name: 'workflow_summary_mqc.yaml'))
    def ch_multiqc_custom_methods_description = multiqc_methods_description
        ? file(multiqc_methods_description, checkIfExists: true)
        : file("${projectDir}/assets/methods_description_template.yml", checkIfExists: true)
    def ch_methods_description = channel.value(methodsDescriptionText(ch_multiqc_custom_methods_description))
    ch_multiqc_files = ch_multiqc_files.mix(ch_methods_description.collectFile(name: 'methods_description_mqc.yaml', sort: true))
    MULTIQC(
        ch_multiqc_files.flatten().collect().map { files ->
            [
                [id: 'genomephylo'],
                files,
                multiqc_config
                    ? file(multiqc_config, checkIfExists: true)
                    : file("${projectDir}/assets/multiqc_config.yml", checkIfExists: true),
                multiqc_logo ? file(multiqc_logo, checkIfExists: true) : [],
                [],
                [],
            ]
        }
    )
    emit:multiqc_report = MULTIQC.out.report.map { _meta, report -> [report] }.toList() // channel: /path/to/multiqc_report.html
    versions       = ch_versions                 // channel: [ path(versions.yml) ]
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
