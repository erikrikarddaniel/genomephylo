process RAXMLNG_CHECKMODEL {
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/d0/d092af5536b6d3c787024fe2936c1fc86d3e8da02f74d78bea389381d7a21f3f/data'
        : 'community.wave.seqera.io/library/raxml-ng:2.0.3--118aed1d80be33ec'}"

    input:
    val model

    output:
    val model, emit: model
    tuple val("${task.process}"), val('raxmlng'), eval("raxml-ng --version 2>&1 | sed '/RAxML-NG v/!d;s/.*v. //;s/ .*//'"), emit: versions_raxmlng, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    """
    printf '>a\\nLEFPQILMKV\\n>b\\nLEFPQILMKI\\n>c\\nLDFPQILMKV\\n>d\\nLEYPQIFMKV\\n' > protein.fas
    echo '${model}, marker = 1-10' > partitions.txt
    if ! raxml-ng --parse --msa protein.fas --data-type AA --model partitions.txt --threads 1 --prefix check; then
        echo 'RAxML-NG rejects --substitution_model ${model} for protein alignments' >&2
        exit 1
    fi
    """

    stub:
    """
    """
}
