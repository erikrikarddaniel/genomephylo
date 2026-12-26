process CONCATENATE_MARKERS {
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/python:3.12'
        : 'quay.io/biocontainers/python:3.12' }"

    input:
    path genomes
    path markers
    path alignments, stageAs: 'alignments/*'
    val model

    output:
    path "supermatrix.fas"    , emit: supermatrix
    path "partitions.txt"     , emit: partitions
    path "empty_genomes.txt"  , emit: empty_genomes
    path "supermatrix_mqc.tsv", emit: multiqc
    tuple val("${task.process}"), val('python'), eval("python --version | sed 's/Python //'"), emit: versions_python, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    """
    concatenate_markers.py \\
        --genomes ${genomes} \\
        --markers ${markers} \\
        --alignments alignments \\
        --model '${model}'
    """

    stub:
    """
    touch supermatrix.fas partitions.txt empty_genomes.txt supermatrix_mqc.tsv
    """
}
