#!/usr/bin/env python3
"""Join the masked marker alignments into one supermatrix with a RAxML-NG partition file."""

import argparse
import csv
import sys
from pathlib import Path

SUFFIX = ".bmge.fas"


def kept(path, column):
    with open(path) as table:
        return [row[column] for row in csv.DictReader(table, delimiter="\t") if row["kept"] == "yes"]


def read_fasta(path):
    records = {}
    for record in path.read_text().split(">")[1:]:
        name, *lines = record.split("\n")
        records[name] = "".join(lines)
    return records


def has_residue(sequence):
    return any(residue not in "-X" for residue in sequence)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--genomes", required=True, help="genomes.tsv of the marker selection")
    parser.add_argument("--markers", required=True, help="markers.tsv of the marker selection")
    parser.add_argument("--alignments", type=Path, required=True, help=f"Directory of <marker>{SUFFIX} files")
    parser.add_argument("--model", required=True, help="Substitution model of every partition")
    args = parser.parse_args()

    selected = sorted(kept(args.markers, "marker"))
    alignments = {}
    for marker in selected:
        path = args.alignments / f"{marker}{SUFFIX}"
        if path.exists():
            alignments[marker] = read_fasta(path)
            if len({len(sequence) for sequence in alignments[marker].values()}) > 1:
                sys.exit(f"Sequences of unequal length in {path.name}")

    # RAxML-NG stops at a genome that is only gaps and X
    genomes, empty = [], []
    for genome in kept(args.genomes, "genome"):
        found = any(has_residue(records.get(genome, "")) for records in alignments.values())
        (genomes if found else empty).append(genome)
    if len(genomes) < 4:
        sys.exit(f"Only {len(genomes)} genomes have any residue in the supermatrix, a tree needs at least 4")

    sequences = {genome: [] for genome in genomes}
    partitions, rows, end = [], [], 0
    for marker in selected:
        records = alignments.get(marker, {})
        columns = len(next(iter(records.values()), ""))
        rows.append([marker, sum(has_residue(records.get(genome, "")) for genome in genomes), columns])
        if not columns:
            continue
        for genome in genomes:
            sequences[genome].append(records.get(genome, "-" * columns))
        partitions.append(f"{args.model}, {marker} = {end + 1}-{end + columns}\n")
        end += columns

    Path("supermatrix.fas").write_text("".join(f">{genome}\n{''.join(sequences[genome])}\n" for genome in genomes))
    Path("partitions.txt").write_text("".join(partitions))
    Path("empty_genomes.txt").write_text("".join(f"{genome}\n" for genome in empty))

    description = (
        f"{len(partitions)} of {len(selected)} selected markers, {len(genomes)} genomes, {end} columns. "
        "A marker with 0 columns had fewer than 4 sequences, or no column left after masking."
    )
    if empty:
        description += f" Left out, without any residue: {', '.join(empty)}."
    description += f" Substitution model: {args.model}."
    comments = [
        "id: 'supermatrix'",
        "section_name: 'Supermatrix'",
        f"description: '{description}'",
        "plot_type: 'table'",
        "headers:",
        "    genomes:",
        "        format: '{:,.0f}'",
        "    columns:",
        "        format: '{:,.0f}'",
    ]
    with open("supermatrix_mqc.tsv", "w") as out:
        out.writelines(f"# {comment}\n" for comment in comments)
        out.writelines(f"{marker}\t{count}\t{columns}\n" for marker, count, columns in [["marker", "genomes", "columns"], *rows])


if __name__ == "__main__":
    main()
