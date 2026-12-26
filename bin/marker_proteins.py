#!/usr/bin/env python3
"""Write one protein FASTA file per selected marker, with the kept genomes that have it."""

import argparse
import csv
import sys
from pathlib import Path


def read_tsv(path):
    with open(path) as table:
        return list(csv.DictReader(table, delimiter="\t"))


def read_protein(path):
    with open(path) as fasta:
        lines = fasta.read().split()
    if sum(line.startswith(">") for line in lines) != 1:
        sys.exit(f"Expected one sequence in {path}")
    # MetaEuk writes some residues in lower case, and Miniprot ends a protein with a stop
    sequence = "".join(lines[1:]).upper()
    return sequence.rstrip("*").replace("*", "X")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--genomes", required=True, help="genomes.tsv of the marker selection")
    parser.add_argument("--markers", required=True, help="markers.tsv of the marker selection")
    parser.add_argument("--genome-by-marker", required=True, help="genome_by_marker.tsv of the marker selection")
    parser.add_argument("--names", nargs="*", default=[], help="Genome of each directory in --sequences")
    parser.add_argument("--sequences", nargs="*", default=[], help="busco_sequences directories")
    args = parser.parse_args()

    genomes = [row["genome"] for row in read_tsv(args.genomes) if row["kept"] == "yes"]
    markers = [row["marker"] for row in read_tsv(args.markers) if row["kept"] == "yes"]
    status = {row["genome"]: row for row in read_tsv(args.genome_by_marker)}
    directories = dict(zip(args.names, map(Path, args.sequences), strict=True))

    output = Path("proteins")
    output.mkdir()
    for marker in markers:
        records = [
            f">{genome}\n{read_protein(directories[genome] / 'single_copy_busco_sequences' / f'{marker}.faa')}\n"
            for genome in genomes
            if status[genome][marker] == "Complete"
        ]
        # A marker can be left without genomes when those that have it are dropped
        if records:
            (output / f"{marker}.faa").write_text("".join(records))


if __name__ == "__main__":
    main()
