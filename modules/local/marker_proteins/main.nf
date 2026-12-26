process MARKER_PROTEINS {
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/python:3.12'
        : 'quay.io/biocontainers/python:3.12' }"

    input:
    path genomes
    path markers
    path genome_by_marker
    // Every directory is called busco_sequences, so names says which genome each is from
    tuple val(names), path(sequences, stageAs: '?/*')

    output:
    path "proteins/*.faa", emit: proteins
    tuple val("${task.process}"), val('python'), eval("python --version | sed 's/Python //'"), emit: versions_python, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    """
    marker_proteins.py \\
        --genomes ${genomes} \\
        --markers ${markers} \\
        --genome-by-marker ${genome_by_marker} \\
        --names ${names.join(' ')} \\
        --sequences ${sequences}
    """

    stub:
    """
    mkdir proteins
    printf '>a\\n>b\\n>c\\n>d\\n' > proteins/stub.faa
    """
}
