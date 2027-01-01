#!/usr/bin/env python3
"""Select markers and genomes from BUSCO full tables, counting complete single-copy hits."""

import argparse
import sys
from pathlib import Path

SUFFIX = ".full_table.tsv"


def read_table(path):
    with open(path) as table:
        rows = (line.rstrip("\n").split("\t") for line in table if not line.startswith("#"))
        return {row[0]: row[1] for row in rows}


def write_tsv(path, rows, comments=()):
    with open(path, "w") as out:
        out.writelines(f"# {comment}\n" for comment in comments)
        out.writelines("\t".join(str(value) for value in row) + "\n" for row in rows)


def fraction(count, total):
    # Rounded down, so that a value below a threshold is never shown as equal to it
    # total is 0 if BUSCO wrote no table at all
    return f"{count * 1000 // max(total, 1) / 1000:.3f}"


def fail(status, complete, message):
    for genome, table in status.items():
        duplicated = sum(value == "Duplicated" for value in table.values())
        print(f"{genome}: {len(complete[genome])} complete, {duplicated} duplicated markers", file=sys.stderr)
    # Last, since Nextflow shows the end of stderr
    sys.exit(message)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--genomes", nargs="+", required=True, help="All genomes of the run")
    parser.add_argument("--tables", nargs="*", default=[], help=f"BUSCO full tables, named <genome>{SUFFIX}")
    parser.add_argument("--min-marker-occupancy", type=float, required=True)
    parser.add_argument("--min-genome-occupancy", type=float, required=True)
    args = parser.parse_args()

    # A genome for which BUSCO wrote no table has no markers
    status = {genome: {} for genome in args.genomes}
    for path in map(Path, args.tables):
        status[path.name.removesuffix(SUFFIX)] = read_table(path)
    markers = sorted(set().union(*status.values()))
    complete = {genome: {m for m, s in table.items() if s == "Complete"} for genome, table in status.items()}

    # Genomes first: a dropped genome must not count against the markers
    genome_rows, kept_genomes = [], []
    for genome, found in complete.items():
        count = len(found)
        kept = count > 0 and count / len(markers) >= args.min_genome_occupancy
        if kept:
            kept_genomes.append(genome)
        genome_rows.append([genome, count, fraction(count, len(markers)), "yes" if kept else "no"])
    if not kept_genomes:
        best = max(row[1] for row in genome_rows)
        fail(
            status,
            complete,
            "No genome has enough complete single-copy markers: "
            f"the best one has {best} of {len(markers)}. See --min_genome_occupancy.",
        )

    marker_rows, selected = [], set()
    for marker in markers:
        count = sum(marker in complete[genome] for genome in kept_genomes)
        kept = count > 0 and count / len(kept_genomes) >= args.min_marker_occupancy
        if kept:
            selected.add(marker)
        marker_rows.append([marker, count, fraction(count, len(kept_genomes)), "yes" if kept else "no"])
    if not selected:
        best = max(row[1] for row in marker_rows)
        fail(
            status,
            complete,
            "No marker is complete and single-copy in enough genomes: "
            f"the best one is in {best} of {len(kept_genomes)} kept genomes. See --min_marker_occupancy.",
        )

    header = ["genome", "markers", "occupancy", "kept"]
    write_tsv("genomes.tsv", [header, *genome_rows])
    write_tsv("markers.tsv", [["marker", "genomes", "occupancy", "kept"], *marker_rows])
    write_tsv(
        "genome_by_marker.tsv",
        [["genome", *markers]] + [[g, *(table.get(m, "Missing") for m in markers)] for g, table in status.items()],
    )
    write_tsv(
        "marker_selection_mqc.tsv",
        [header, *genome_rows],
        comments=[
            "id: 'marker_selection'",
            "section_name: 'Marker selection'",
            f"description: '{len(selected)} of {len(markers)} markers selected. "
            "Per genome: complete single-copy BUSCOs among all markers, which decides whether it is kept.'",
            "plot_type: 'table'",
            "headers:",
            "    markers:",
            "        format: '{:,.0f}'",
            "    occupancy:",
            "        format: '{:,.3f}'",
        ],
    )


if __name__ == "__main__":
    main()
