process SELECT_MARKERS {
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/python:3.12'
        : 'quay.io/biocontainers/python:3.12' }"

    input:
    val genomes
    path tables
    val min_marker_occupancy
    val min_genome_occupancy

    output:
    path "genomes.tsv"             , emit: genomes
    path "markers.tsv"             , emit: markers
    path "genome_by_marker.tsv"    , emit: genome_by_marker
    path "marker_selection_mqc.tsv", emit: multiqc
    tuple val("${task.process}"), val('python'), eval("python --version | sed 's/Python //'"), emit: versions_python, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    """
    select_markers.py \\
        --genomes ${genomes.join(' ')} \\
        --tables ${tables} \\
        --min-marker-occupancy ${min_marker_occupancy} \\
        --min-genome-occupancy ${min_genome_occupancy}
    """

    stub:
    """
    printf 'genome\\tmarkers\\toccupancy\\tkept\\n' > genomes.tsv
    touch markers.tsv genome_by_marker.tsv marker_selection_mqc.tsv
    """
}
