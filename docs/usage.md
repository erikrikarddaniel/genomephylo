# nf-core/genomephylo: Usage

## :warning: Please read this documentation on the nf-core website: [https://nf-co.re/genomephylo/usage](https://nf-co.re/genomephylo/usage)

> _Documentation of pipeline parameters is generated automatically from the pipeline schema and can no longer be found in markdown files._

## Introduction

<!-- TODO nf-core: Add documentation about anything specific to running your pipeline. For general topics, please point to (and add to) the main nf-core website. -->

## Genome input

A tree needs at least 4 genomes, and the pipeline stops at once if given fewer.
It also stops if no marker is left with sequences from 4 or more genomes.

`--input` takes the genomes in one of three forms:

- a samplesheet with one row per genome,
- a directory of FASTA files,
- a tarball of FASTA files, ending in `.tar`, `.tar.gz` or `.tgz`.

```bash
--input '[path to samplesheet, directory or tarball]'
```

FASTA files must end in `.fa`, `.fas`, `.fna` or `.fasta`, optionally followed by `.gz`.
Genome names become the leaf labels in the trees, so they must be unique.
They can contain letters `A-Z`, digits and `. _ + @ # -`, and must start with a letter, a digit or `_`.
The pipeline stops with an error otherwise.
The extensions may be written in any case.

### Directory or tarball

Each FASTA file becomes one genome, named after the file without the FASTA extension.
Other files, hidden files and subdirectories are ignored.
A tarball without FASTA files at its top level, but with a single directory there, is read from that directory.
A directory has to be local or in object storage, since `https` cannot list one.

### Samplesheet

The samplesheet is a comma-separated file with a header row.

```csv title="samplesheet.csv"
genome,fasta
Drosophila_melanogaster,/path/to/genomes/dmel.fna.gz
,/path/to/genomes/Dyak.fna.gz
```

| Column   | Description                                                                                                                                                                   |
| -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `genome` | Optional. Name of the genome, without spaces. Default: the file name without the FASTA extension, so `Dyak` in the second row above. Names must be unique.                    |
| `fasta`  | Path or URL of the genome assembly. Its extension must be `.fa`, `.fas`, `.fna` or `.fasta`, optionally followed by `.gz`, and neither path nor file name can contain spaces. |

An [example samplesheet](../assets/samplesheet.csv) has been provided with the pipeline.

## Marker search

[BUSCO](https://busco.ezlab.org) builds gene models for its marker genes in each genome and reports which ones it finds.

| Parameter              | Description                                                                                                                                   |
| ---------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| `--busco_lineage`      | Required. Lineage used for all genomes, for example `insecta_odb12` or `embryophyta_odb12`.                                                   |
| `--busco_predictor`    | Gene predictor, `metaeuk` (default) or `miniprot`.                                                                                            |
| `--busco_lineage_path` | Local copy of the lineage: its directory, named as `--busco_lineage`, or a tarball of it. Without it, the lineage is downloaded once per run. |
| `--busco_download_url` | Server to download the lineage from, ending in `/`, instead of the BUSCO download server.                                                     |

For runs without internet access, give a local copy.

If the BUSCO download server cannot be reached, BUSCO's [storage on AWS Open Data](https://github.com/awslabs/open-data-registry/blob/main/datasets/busco-data.yaml) can be used instead:

```bash
--busco_download_url https://busco-data.s3.amazonaws.com/
```

The pipeline stops if BUSCO fails on any genome, so that no genome is silently left out of the results.
A BUSCO run that is killed, for instance by running out of memory, is first retried with more resources.

## Marker selection

Only BUSCOs that are complete and single-copy in a genome count.
A duplicated or fragmented BUSCO counts as missing in that genome.

| Parameter                | Default | Description                                                                                                            |
| ------------------------ | ------- | ---------------------------------------------------------------------------------------------------------------------- |
| `--min_genome_occupancy` | 0.25    | A genome is kept if at least this fraction of the lineage markers is complete and single-copy in it, and at least one. |
| `--min_marker_occupancy` | 0.75    | A marker is selected if at least this fraction of the kept genomes have it.                                            |

Genomes are filtered first, so that a dropped genome does not count against any marker.
Polyploid genomes often have most markers duplicated and are dropped.
A dropped genome is listed in a warning and in the report.
The pipeline stops if no marker or no genome passes.

## Alignment

The proteins of each selected marker are aligned separately.

| Parameter   | Default | Description                            |
| ----------- | ------- | -------------------------------------- |
| `--aligner` | `mafft` | `mafft` or `clustalo` (Clustal Omega). |

A marker with fewer than 4 sequences is not aligned, and is named in a warning.
MAFFT runs with `--auto`, which picks the method from the number and length of the sequences.
Arguments set with `ext.args` for `MAFFT_ALIGN` replace the pipeline's, so keep `--anysymbol`, without which MAFFT stops at `U` (selenocysteine), and `--threadit 0` for repeatable results.

## Masking

BMGE removes the columns of each alignment that have too many gaps or are too variable, with its default settings.
It also removes columns that do not form a block of at least 5 kept columns (`-b`).
With the default gap limit of 0.2, a single gap removes a column when a marker has only 4 sequences.
Other settings can be given with `ext.args` for `BMGE` in a config file, for example `-g 0.5 -h 0.6`.
BMGE writes `U` (selenocysteine) and other rare residue letters as `X`.
A marker with no column left is named in a warning, and the pipeline stops if no marker has any column left.

## Supermatrix

The masked alignments are joined in the order of the marker names, with gaps where a genome lacks a marker.

| Parameter              | Default          | Description                                               |
| ---------------------- | ---------------- | --------------------------------------------------------- |
| `--substitution_model` | From the lineage | Model of every partition, in RAxML-NG notation, for trees |

Without `--substitution_model`, the model follows `--busco_lineage`, and the run prints which one it took.

| Lineages         | Model         |
| ---------------- | ------------- |
| Land plants      | `Q.PLANT+G4`  |
| Insects          | `Q.INSECT+G4` |
| Birds            | `Q.BIRD+G4`   |
| Mammals          | `Q.MAMMAL+G4` |
| Budding yeasts   | `Q.YEAST+G4`  |
| All other groups | `LG+G4`       |

The [`Q` models](https://doi.org/10.1093/sysbio/syab010) were each estimated from proteins of one group of organisms.
The lineages of each group are listed in [`assets/lineage_models.tsv`](../assets/lineage_models.tsv).
`Q.INSECT+G4` is also used for `hexapoda`, which holds some animals that are not insects.
`Q.PLANT+G4` was estimated from seed plants, and is used for all of `embryophyta`.
Green algae, and `viridiplantae`, which holds them, get `LG+G4`.

A genome without any residue in the supermatrix is left out with a warning, since tree programs cannot use it.
The pipeline stops if fewer than 4 genomes are left.

## Tree

RAxML-NG searches for the maximum likelihood tree of the supermatrix.
Each marker is a partition with its own estimate of the model parameters.

| Parameter          | Default | Description                                                |
| ------------------ | ------- | ---------------------------------------------------------- |
| `--unpartitioned`  | `false` | One model for the whole supermatrix, instead of per marker |
| `--branch_support` | `sh`    | Support value of each branch: `sh`, `ebg` or `fbp`         |

RAxML-NG checks `--substitution_model` when the run starts, so a model it rejects for proteins stops the run before BUSCO.
`sh` is the SH-like approximate likelihood ratio test (SH-aLRT) and `ebg` is the Educated Bootstrap Guesser, which predicts bootstrap values.
Both are much faster than `fbp`, the Felsenstein bootstrap, which runs a tree search per replicate.
The values of different methods have different scales and are not interchangeable.
Large datasets can need more memory or time than the defaults of `RAXMLNG_ALL`, which can be raised in a config file.

## Running the pipeline

The typical command for running the pipeline is as follows:

```bash
nextflow run nf-core/genomephylo --input ./samplesheet.csv --busco_lineage insecta_odb12 --outdir ./results -profile docker
```

This will launch the pipeline with the `docker` configuration profile. See below for more information about profiles.

Note that the pipeline will create the following files in your working directory:

```bash
work                # Directory containing the nextflow working files
<OUTDIR>            # Finished results in specified location (defined with --outdir)
.nextflow_log       # Log file from Nextflow
# Other nextflow hidden files, eg. history of pipeline runs and old logs.
```

If you wish to repeatedly use the same parameters for multiple runs, rather than specifying each flag in the command, you can specify these in a params file.

Pipeline settings can be provided in a `yaml` or `json` file via `-params-file <file>`.

> [!WARNING]
> Do not use `-c <file>` to specify parameters as this will result in errors. Custom config files specified with `-c` must only be used for [tuning process resource specifications](https://nf-co.re/docs/running/run-pipelines#configuring-pipelines), other infrastructural tweaks (such as output directories), or module arguments (args).

The above pipeline run specified with a params file in yaml format:

```bash
nextflow run nf-core/genomephylo -profile docker -params-file params.yaml
```

with:

```yaml title="params.yaml"
input: './samplesheet.csv'
outdir: './results/'
<...>
```

You can also generate such `YAML`/`JSON` files via [nf-core/launch](https://nf-co.re/launch).

### Updating the pipeline

When you run the above command, Nextflow automatically pulls the pipeline code from GitHub and stores it as a cached version. When running the pipeline after this, it will always use the cached version if available - even if the pipeline has been updated since. To make sure that you're running the latest version of the pipeline, make sure that you regularly update the cached version of the pipeline:

```bash
nextflow pull nf-core/genomephylo
```

### Reproducibility

It is a good idea to specify the pipeline version when running the pipeline on your data. This ensures that a specific version of the pipeline code and software are used when you run your pipeline. If you keep using the same tag, you'll be running the same version of the pipeline, even if there have been changes to the code since.

First, go to the [nf-core/genomephylo releases page](https://github.com/nf-core/genomephylo/releases) and find the latest pipeline version - numeric only (eg. `1.3.1`). Then specify this when running the pipeline with `-r` (one hyphen) - eg. `-r 1.3.1`. Of course, you can switch to another version by changing the number after the `-r` flag.

This version number will be logged in reports when you run the pipeline, so that you'll know what you used when you look back in the future. For example, at the bottom of the MultiQC reports.

To further assist in reproducibility, you can use share and reuse [parameter files](#running-the-pipeline) to repeat pipeline runs with the same settings without having to write out a command with every single parameter.

> [!TIP]
> If you wish to share such profile (such as upload as supplementary material for academic publications), make sure to NOT include cluster specific paths to files, nor institutional specific profiles.

## Core Nextflow arguments

> [!NOTE]
> These options are part of Nextflow and use a _single_ hyphen (pipeline parameters use a double-hyphen)

### `-profile`

Use this parameter to choose a configuration profile. Profiles can give configuration presets for different compute environments.

Several generic profiles are bundled with the pipeline which instruct the pipeline to use software packaged using different methods (Docker, Singularity, Podman, Shifter, Charliecloud, Apptainer, Conda) - see below.

> [!IMPORTANT]
> We highly recommend the use of Docker or Singularity containers for full pipeline reproducibility, however when this is not possible, Conda is also supported.

The pipeline also dynamically loads configurations from [https://github.com/nf-core/configs](https://github.com/nf-core/configs) when it runs, making multiple config profiles for various institutional clusters available at run time. For more information and to check if your system is supported, please see the [nf-core/configs documentation](https://github.com/nf-core/configs#documentation).

Note that multiple profiles can be loaded, for example: `-profile test,docker` - the order of arguments is important!
They are loaded in sequence, so later profiles can overwrite earlier profiles.

If `-profile` is not specified, the pipeline will run locally and expect all software to be installed and available on the `PATH`. This is _not_ recommended, since it can lead to different results on different machines dependent on the computer environment.

- `test`
  - A profile with a complete configuration for automated testing
  - Includes links to test data so needs no other parameters
- `docker`
  - A generic configuration profile to be used with [Docker](https://docker.com/)
- `singularity`
  - A generic configuration profile to be used with [Singularity](https://sylabs.io/docs/)
- `podman`
  - A generic configuration profile to be used with [Podman](https://podman.io/)
- `shifter`
  - A generic configuration profile to be used with [Shifter](https://nersc.gitlab.io/development/shifter/how-to-use/)
- `charliecloud`
  - A generic configuration profile to be used with [Charliecloud](https://charliecloud.io/)
- `apptainer`
  - A generic configuration profile to be used with [Apptainer](https://apptainer.org/)
- `wave`
  - A generic configuration profile to enable [Wave](https://seqera.io/wave/) containers. Use together with one of the above (requires Nextflow `24.03.0-edge` or later).
- `conda`
  - A generic configuration profile to be used with [Conda](https://conda.io/docs/). Please only use Conda as a last resort i.e. when it's not possible to run the pipeline with Docker, Singularity, Podman, Shifter, Charliecloud, or Apptainer.

### `-resume`

Specify this when restarting a pipeline. Nextflow will use cached results from any pipeline steps where the inputs are the same, continuing from where it got to previously. For input to be considered the same, not only the names must be identical but the files' contents as well. For more info about this parameter, see [this blog post](https://www.nextflow.io/blog/2019/demystifying-nextflow-resume.html).

You can also supply a run name to resume a specific run: `-resume [run-name]`. Use the `nextflow log` command to show previous run names.

### `-c`

Specify the path to a specific config file (this is a core Nextflow command). See the [nf-core website documentation](https://nf-co.re/usage/configuration) for more information.

## Custom configuration

### Resource requests

Whilst the default requirements set within the pipeline will hopefully work for most people and with most input data, you may find that you want to customise the compute resources that the pipeline requests. Each step in the pipeline has a default set of requirements for number of CPUs, memory and time. For most of the pipeline steps, if the job exits with any of the error codes specified [here](https://github.com/nf-core/rnaseq/blob/4c27ef5610c87db00c3c5a3eed10b1d161abf575/conf/base.config#L18) it will automatically be resubmitted with higher resources request (2 x original, then 3 x original). If it still fails after the third attempt then the pipeline execution is stopped.

To change the resource requests, please see the [max resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#set-max-resources) and [customise process resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#customize-process-resources) section of the nf-core website.

### Custom Containers

In some cases, you may wish to change the container or conda environment used by a pipeline steps for a particular tool. By default, nf-core pipelines use containers and software from the [biocontainers](https://biocontainers.pro/) or [bioconda](https://bioconda.github.io/) projects. However, in some cases the pipeline specified version maybe out of date.

To use a different container from the default container or conda environment specified in a pipeline, please see the [updating tool versions](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#update-tool-versions) section of the nf-core website.

### Custom Tool Arguments

A pipeline might not always support every possible argument or option of a particular tool used in pipeline. Fortunately, nf-core pipelines provide some freedom to users to insert additional parameters that the pipeline does not include by default.

To learn how to provide additional arguments to a particular tool of the pipeline, please see the [customising tool arguments](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#modifying-tool-arguments) section of the nf-core website.

### nf-core/configs

In most cases, you will only need to create a custom config as a one-off but if you and others within your organisation are likely to be running nf-core pipelines regularly and need to use the same settings regularly it may be a good idea to request that your custom config file is uploaded to the `nf-core/configs` git repository. Before you do this please can you test that the config file works with your pipeline of choice using the `-c` parameter. You can then create a pull request to the `nf-core/configs` repository with the addition of your config file, associated documentation file (see examples in [`nf-core/configs/docs`](https://github.com/nf-core/configs/tree/master/docs)), and amending [`nfcore_custom.config`](https://github.com/nf-core/configs/blob/master/nfcore_custom.config) to include your custom profile.

See the main [Nextflow documentation](https://www.nextflow.io/docs/latest/config.html) for more information about creating your own configuration files.

If you have any questions or issues please send us a message on [Slack](https://nf-co.re/join/slack) on the [`#configs` channel](https://nfcore.slack.com/channels/configs).

## Running in the background

Nextflow handles job submissions and supervises the running jobs. The Nextflow process must run until the pipeline is finished.

The Nextflow `-bg` flag launches Nextflow in the background, detached from your terminal so that the workflow does not stop if you log out of your session. The logs are saved to a file.

Alternatively, you can use `screen` / `tmux` or similar tool to create a detached session which you can log back into at a later time.
Some HPC setups also allow you to run nextflow within a cluster job submitted your job scheduler (from where it submits more jobs).

## Nextflow memory requirements

In some cases, the Nextflow Java virtual machines can start to request a large amount of memory.
We recommend adding the following line to your environment to limit this (typically in `~/.bashrc` or `~./bash_profile`):

```bash
NXF_OPTS='-Xms1g -Xmx4g'
```
