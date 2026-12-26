process BMGE {
    tag "${meta.id}"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/bmge:1.12--hdfd78af_1'
        : 'quay.io/biocontainers/bmge:1.12--hdfd78af_1' }"

    input:
    tuple val(meta), path(alignment)

    output:
    tuple val(meta), path("*.bmge.fas"), emit: alignment
    tuple val("${task.process}"), val('bmge'), eval("bmge '-?' 2>&1 | sed -n 's/.*BMGE (version \\(.*\\)) arguments.*/\\1/p'"), emit: versions_bmge, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    # The bmge wrapper asks for a 128 GB heap
    export _JAVA_OPTIONS="-Xmx${(task.memory.toMega() * 0.8) as long}M"

    bmge -i ${alignment} -t AA -of ${prefix}.bmge.fas ${args}
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    printf '>a\\n' > ${prefix}.bmge.fas
    """
}
