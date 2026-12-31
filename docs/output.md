# nf-core/genomephylo: Output

## Introduction

This document describes the output produced by the pipeline. Most of the plots are taken from the MultiQC report, which summarises results at the end of the pipeline.

The directories listed below will be created in the results directory after the pipeline has finished. All paths are relative to the top-level results directory.

<!-- TODO nf-core: Write this documentation describing your workflow's output -->

## Pipeline overview

The pipeline is built using [Nextflow](https://www.nextflow.io/) and processes data using the following steps:

- [BUSCO](#busco) - Gene models and marker search per genome
- [Marker selection](#marker-selection) - Markers and genomes for the trees
- [Alignment](#alignment) - One alignment per marker
- [Masking](#masking) - Alignments without gappy and variable columns
- [Supermatrix](#supermatrix) - All markers in one alignment
- [Tree](#tree) - Maximum likelihood tree of the supermatrix
- [MultiQC](#multiqc) - Aggregate report describing results and QC from the whole pipeline
- [Pipeline information](#pipeline-information) - Report metrics generated during the workflow execution

### BUSCO

<details markdown="1">
<summary>Output files</summary>

- `busco/`
  - `short_summary.*.{txt,json}`: counts of complete, duplicated, fragmented and missing markers per genome.
  - `<genome>-<lineage>-busco/`: full BUSCO output, including the marker table (`full_table.tsv`) and the sequences found.
  - `<genome>-<lineage>-busco.log`: BUSCO log.
  - `<genome>-<lineage>-busco.batch_summary.txt`: one-line summary.

</details>

[BUSCO](https://busco.ezlab.org) searches each genome for the marker genes of the chosen lineage.

### Marker selection

<details markdown="1">
<summary>Output files</summary>

- `marker_selection/`
  - `genomes.tsv`: number and fraction of the selected markers per genome, and whether the genome is kept.
  - `markers.tsv`: number and fraction of the genomes that have each marker, and whether the marker is selected.
  - `genome_by_marker.tsv`: BUSCO status of every marker in every genome.
  - `marker_selection_mqc.tsv`: the table shown in the MultiQC report.
  - `proteins/<marker>.faa`: proteins of a selected marker from the kept genomes that have it, named by genome.

</details>

Only complete, single-copy BUSCOs are counted, see [marker selection](usage.md#marker-selection).
The proteins are unaligned, in upper case, and without the final stop.
A stop within a protein is written as `X`.
A selected marker has no file if all genomes that have it are dropped, which cannot happen with the default thresholds.

### Alignment

<details markdown="1">
<summary>Output files</summary>

- `alignment/`
  - `<marker>.fas`: alignment from MAFFT.
  - `<marker>.aln`: alignment from Clustal Omega.

</details>

Aligned proteins in FASTA format, one file per selected marker with at least 4 sequences.

### Masking

<details markdown="1">
<summary>Output files</summary>

- `masking/`
  - `<marker>.bmge.fas`: alignment from BMGE.

</details>

The alignments without the columns that [BMGE removes](usage.md#masking), in FASTA format.
The file of a marker with no column left is empty.

### Supermatrix

<details markdown="1">
<summary>Output files</summary>

- `supermatrix/`
  - `supermatrix.fas`: one sequence per genome, the masked alignments of all markers after each other.
  - `partitions.txt`: the model and columns of each marker, in [RAxML-NG partition format](https://github.com/amkozlov/raxml-ng/wiki/Input-data#multiple-models).
  - `empty_genomes.txt`: genomes left out for lack of residues, usually none.
  - `supermatrix_mqc.tsv`: genomes and columns of each selected marker, also shown in the report.

</details>

A selected marker with 0 columns in the report had fewer than 4 sequences, or no column left after [masking](usage.md#masking).

### Tree

<details markdown="1">
<summary>Output files</summary>

- `tree/`
  - `genomephylo.raxml.bestTree`: the maximum likelihood tree in Newick format, unrooted and without branch support values.
  - `genomephylo.raxml.support*`: the same tree with a support value on each inner branch. The suffix names the method of `--branch_support`: `supportSH`, `supportEBG`, or `support` for `fbp`.
  - `genomephylo.raxml.bootstraps`: the bootstrap trees, only with `--branch_support fbp`.
  - `genomephylo.raxml.bestTreeCollapsed`: the tree with branches of near zero length collapsed, only if there are any.
  - `genomephylo.raxml.rba`: binary copy of the alignment and model, for reuse by RAxML-NG.
  - `genomephylo.raxml.reduced.phy` and `.reduced.partition`: the alignment and partitions without duplicate sequences or empty columns, only if there are any.
  - `genomephylo.raxml.bestModel`: the estimated model parameters of each partition.
  - `genomephylo.raxml.mlTrees`: the tree of each search, from different starting trees.
  - `genomephylo.raxml.startTree`: the starting trees.
  - `genomephylo.raxml.log`: RAxML-NG log.

</details>

The first pair of parentheses of the Newick file is not a root: root the tree on an outgroup before reading relationships from it.

### MultiQC

<details markdown="1">
<summary>Output files</summary>

- `multiqc/`
  - `multiqc_report.html`: a standalone HTML file that can be viewed in your web browser.
  - `multiqc_data/`: directory containing parsed statistics from the different tools used in the pipeline.
  - `multiqc_plots/`: directory containing static images from the report in various formats.

</details>

[MultiQC](http://multiqc.info) is a visualization tool that generates a single HTML report summarising all samples in your project. Most of the pipeline QC results are visualised in the report and further statistics are available in the report data directory.

Results generated by MultiQC collate pipeline QC from supported tools e.g. FastQC. The pipeline has special steps which also allow the software versions to be reported in the MultiQC output for future traceability. For more information about how to use MultiQC reports, see <http://multiqc.info>.

### Pipeline information

<details markdown="1">
<summary>Output files</summary>

- `pipeline_info/`
  - Reports generated by Nextflow: `execution_report.html`, `execution_timeline.html`, `execution_trace.txt` and `pipeline_dag.dot`/`pipeline_dag.svg`.
  - Reports generated by the pipeline: `pipeline_report.html`, `pipeline_report.txt` and `software_versions.yml`. The `pipeline_report*` files will only be present if the `--email` / `--email_on_fail` parameter's are used when running the pipeline.
  - Reformatted samplesheet files used as input to the pipeline: `samplesheet.valid.csv`.
  - Parameters used by the pipeline run: `params.json`.

</details>

[Nextflow](https://docs.seqera.io/platform-cloud/reports/overview) provides excellent functionality for generating various reports relevant to the running and execution of the pipeline. This will allow you to troubleshoot errors with the running of the pipeline, and also provide you with other information such as launch commands, run times and resource usage.
