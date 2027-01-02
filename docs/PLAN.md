# genomephylo: plan

Draft, 2026-12-19.

genomephylo estimates phylogenies of eukaryotic genomes, mainly insects and plants, from single-copy marker genes found with BUSCO.
It is not part of nf-core, but keeps the nf-core organisation name and branding of the template for now, with a possible transfer later.
No proposal has been made to nf-core.

![Planned workflow](images/workflow.svg)

Solid boxes are the first release, dashed boxes come later.

## Scope of the first release

- Eukaryotic genomes, given as contigs or scaffolds in FASTA.
- Protein alignments.
- MAFFT or Clustal Omega, BMGE, concatenation, RAxML-NG.

Gene trees with ASTRAL come next, followed by IQ-TREE, placement, MrBayes and nucleotide alignments (see [Milestones](#milestones)).
Prokaryotes are not a target.

## Input

Genomes can be given in three ways:

- a samplesheet with one row per genome,
- a directory of FASTA files,
- a tarball of FASTA files.

Unless the samplesheet names a genome, the file name without its extensions becomes its name.
Names must be unique.
A directory has to be local or in object storage, since `https` cannot list one.

The samplesheet columns are:

| Column   | Required | Content                                                                                         |
| -------- | -------- | ----------------------------------------------------------------------------------------------- |
| `genome` | no       | Unique name, becomes the leaf label in the trees. Default: the file name without its extensions |
| `fasta`  | yes      | Genome assembly, optionally gzipped                                                             |

`--busco_lineage` is required and applies to every genome in a run, since genomes can only be compared on a shared marker set, for example `insecta_odb12` or `embryophyta_odb12`.
BUSCO's auto-lineage mode is therefore not offered.
`--busco_predictor` chooses between `metaeuk` (default) and `miniprot`.
Insects and plants are separate runs.

## Steps

| #   | Step                          | Tool                                    | Component                               |
| --- | ----------------------------- | --------------------------------------- | --------------------------------------- |
| 1   | Gene models and marker search | BUSCO, genome mode (MetaEuk by default) | nf-core `busco/busco`                   |
| 2   | Marker selection              | Python                                  | local                                   |
| 3   | Alignment, per marker         | MAFFT, Clustal Omega                    | nf-core `mafft/align`, `clustalo/align` |
| 4   | Masking, per marker           | BMGE                                    | local, no nf-core module yet            |
| 5   | Concatenation                 | Python                                  | local                                   |
| 6   | Tree                          | RAxML-NG                                | nf-core `raxmlng/all`                   |
| 7   | Report                        | MultiQC                                 | in the template                         |

### Gene models

BUSCO builds gene models itself in genome mode, for the marker genes only.
This replaces a separate gene calling step: annotating whole insect or plant genomes is a much larger task and often needs RNA-seq or protein evidence, while the trees only use the markers.

### Marker selection

Only complete, single-copy BUSCOs are used.
A duplicated or fragmented BUSCO counts as missing in that genome.
Two thresholds then filter the data:

- first, the minimum fraction of the lineage markers a genome must have;
- then, the minimum fraction of the kept genomes a marker must be found in.

The step writes a genome by marker table, so that a dropped genome or marker is visible in the report.

### Scale

The insect and plant lineages have more than a thousand markers (1,367 in `insecta_odb10`, 1,614 in `embryophyta_odb10`).

- Alignment and masking are one task per marker, using the nf-core modules, with job arrays on clusters. Batching markers in a local module is the fallback if this is too slow.
- Gene prediction memory and run time grow with genome size, and plant genomes can be very large.
- A RAxML-NG analysis with one partition per marker is expensive, so an unpartitioned run should also be possible.

### Concatenation

Masked marker alignments are joined into one supermatrix, with gaps where a genome lacks a marker.
A partition file records the range of each marker.
The substitution model is a parameter.
For proteins it defaults to the `Q` model of the organisms of the BUSCO lineage, or LG+G4 where there is none, and for nucleotides to GTR+G4.
Model selection (`raxmlng/moose`) can be added later.

### Gene trees and species tree

Added soon after the first release, as a second estimate of the species tree beside the concatenation tree.
Individual genes can have histories that differ from that of the species (incomplete lineage sorting), which concatenation ignores.

- One tree per marker with RAxML-NG, from the masked alignments.
- ASTRAL combines the gene trees into a species tree. It is distributed in the [ASTER](https://github.com/chaoszhang/ASTER) package, and needs a local module.
- Poorly supported gene tree branches add noise, so they should be collapsed or down-weighted.

The report should show where the two species trees disagree.

Concordance factors show how much of the data supports each branch, which branch support does not.
IQ-TREE computes them on a given tree: the gene concordance factor from the gene trees, and the site concordance factor from the alignment.
They should be computed for both species trees and shown in the report.

### Nucleotide alignments

Postponed: protein alignments avoid extracting coding sequences, back-translation and codon-aware masking.
When added, note that BUSCO in Miniprot mode writes proteins and GFF files, but [no nucleotide sequences](https://busco.ezlab.org/busco_userguide).
The default predictor, MetaEuk, also writes nucleotide sequences.
With Miniprot, the coding sequences have to be cut out of the genome with the GFF coordinates.
The GFF files should be published from the start.

### Placement

Genomes can be placed in one or more reference phylogenies, without estimating a new tree.
A reference package holds, per phylogeny:

- the BUSCO lineage;
- one HMM and alignment per marker, after masking;
- the marker order and partitions;
- the tree and its model.

A tree run should write this package, so that its result can be used as a reference directly.
Query genomes go through steps 1 and 2, are aligned to the reference markers with `hmmalign`, concatenated in the reference order, and placed with EPA-NG and Gappa.
nf-core/phyloplace and the `fasta_newick_epang_gappa` subworkflow already cover the placement itself and should be reused.

## Milestones

1. Genome input (samplesheet, directory or tarball), BUSCO genome mode, marker selection and its table.
2. MAFFT and Clustal Omega, BMGE, concatenation, RAxML-NG. First release.
3. Gene trees, ASTRAL and concordance factors.
4. IQ-TREE.
5. Reference packages and EPA-NG placement.
6. MrBayes.
7. Nucleotide (codon) alignments.

## Testing

- A few related insect genomes plus one outgroup, cut down to the scaffolds that carry a handful of markers.
- A cut-down BUSCO lineage with those markers, to keep CI fast. It has to be built.
- A full-size test with whole genomes, one insect and one plant set, preferably from a published study so the tree can be compared.
- Assertions on values: which markers and genomes are kept, the length of the supermatrix against the partition file, and the grouping of taxa in the tree.

## Prior work

- [BUSCO_phylogenomics](https://github.com/jamiemcg/BUSCO_phylogenomics), wrapped by the nf-core module `busco/phylogenomics`, goes from BUSCO output to supermatrix and gene trees. It aligns with MUSCLE or MAFFT and trims with trimAl, so it offers neither Clustal Omega nor BMGE.
- [busco2phylo-nf](https://github.com/lstevens17/busco2phylo-nf) is a Nextflow pipeline from BUSCO results to species trees.

- [phylociraptor](https://phylociraptor.readthedocs.io/en/latest/introduction/about.html) is a Snakemake pipeline from genomes, downloaded or supplied, through BUSCO to concatenated and ASTRAL species trees. It is the closest match.
- [Phyling](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12324385/) searches annotated proteins against BUSCO-derived HMMs and builds species trees by gene tree consensus (ASTER) or concatenation.
- [BuscoClade](https://www.github.com/tomarovsky/BuscoClade) is a Snakemake pipeline from BUSCO to IQ-TREE or ASTRAL trees.

Maintenance and licences were not checked.
These should be looked at again before a proposal to nf-core, which will need to say what genomephylo adds, for example a Nextflow implementation with a choice of aligner and masking tool, or placement in reference phylogenies.

## Open questions

1. **Duplicated genes.** Plants in particular have whole-genome duplications, so the single-copy filter can drop many markers in polyploids. Is that acceptable, or is a paralog-aware method (for example ASTRAL-Pro, also in ASTER) needed?
2. **Transcriptomes.** Should transcriptome assemblies be accepted as input (BUSCO transcriptome mode)?
3. **Pre-annotated genomes.** Should the samplesheet accept proteins in place of contigs? Isoforms would have to be reduced to one per gene, or BUSCO counts them as duplicates.
