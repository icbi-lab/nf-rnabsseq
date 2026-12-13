#!/usr/bin/env python3
"""MultiQC custom content table (one row per contrast) from the summary of ``merantk compare``
(compare_<A>_vs_<B>_stats.tsv)."""

import argparse
import csv

KEYS = [
    ("tested", "Tested sites"),
    ("significant", "Significant sites"),
    ("higher in", "Higher in"),
    ("median delta", "Median delta"),
]


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--id", required=True)
    ap.add_argument("--stats", required=True)
    a = ap.parse_args()
    rows = {}
    with open(a.stats) as fh:
        for r in csv.DictReader(fh, delimiter="\t"):
            rows[r["metric"]] = r["value"]
    cols = {"Sites (union)": rows.get("sites (union of the calls)", "")}
    for k, v in rows.items():
        if k == "tested":
            cols["Tested"] = v
        elif k.startswith("significant ("):
            cols["Significant"] = v
        elif k.startswith("higher in "):
            cols[k.replace("higher in ", "Up in ")] = v
        elif k.startswith("median delta"):
            cols["Median delta"] = v
        elif k in ("gained_in_A", "gained_in_B", "uncovered_in_A", "uncovered_in_B", "shared"):
            cols[k] = v
    with open(f"{a.id}_merantk_compare_table_mqc.tsv", "w") as fh:
        fh.write("# id: 'merantk_compare'\n# section_name: 'meRanTK: differential methylation'\n")
        fh.write("# description: 'Sites tested between the groups of a contrast and the significant ones "
                 "(FDR over all tests).'\n# plot_type: 'table'\n# pconfig:\n#     id: 'merantk_compare_table'\n")
        fh.write("Contrast\t" + "\t".join(cols) + "\n")
        fh.write(a.id + "\t" + "\t".join(str(v) for v in cols.values()) + "\n")


if __name__ == "__main__":
    main()
