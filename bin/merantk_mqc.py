#!/usr/bin/env python3
"""Convert the meRanTK summaries (<name>_stats.tsv, <name>_hist.tsv of the aligner and of meRanCall)
of one sample to MultiQC custom content files (general statistics columns, a bar graph, line graphs).
Files of the same section id are merged by MultiQC over all samples."""

import argparse
import csv
import json


def read_stats(path):
    rows = {}
    with open(path) as fh:
        for r in csv.DictReader(fh, delimiter="\t"):
            rows[(r["section"], r["metric"])] = r
    return rows


def read_hist(path):
    h = {}
    with open(path) as fh:
        for r in csv.DictReader(fh, delimiter="\t"):
            h.setdefault(r["histogram"], []).append((r["x"], float(r["y"])))
    return h


def find(stats, metric_start, section_start=""):
    for (s, m), r in stats.items():
        if s.startswith(section_start) and m.startswith(metric_start):
            return r
    return None


def num(r, key="value"):
    try:
        return float(r[key])
    except (TypeError, ValueError, KeyError):
        return None


def write_yaml(path, obj):
    # JSON is valid YAML
    with open(path, "w") as fh:
        fh.write(json.dumps(obj, indent=1) + "\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--sample", required=True)
    ap.add_argument("--align-stats", required=True)
    ap.add_argument("--align-hist", required=True)
    ap.add_argument("--call-stats", required=True)
    ap.add_argument("--call-hist", required=True)
    ap.add_argument("--annot-stats")
    ap.add_argument("--annot-hist")
    a = ap.parse_args()
    s = a.sample
    ast, ahi = read_stats(a.align_stats), read_hist(a.align_hist)
    cst, chi = read_stats(a.call_stats), read_hist(a.call_hist)

    # ---- alignment outcome bar graph
    outcome = ahi.get("outcome", [])
    tot = sum(y for _, y in outcome) or 1.0
    cats = [k for k, _ in outcome]
    with open(f"{s}_merantk_align_outcome_mqc.tsv", "w") as fh:
        fh.write("# id: 'merantk_align_outcome'\n# section_name: 'meRanTK: alignment outcome'\n")
        fh.write("# description: 'Outcome of each read (pair) in the bisulfite alignment (meRanGs / meRanGh).'\n")
        fh.write("# plot_type: 'bargraph'\n# pconfig:\n#     id: 'merantk_align_outcome_plot'\n")
        fh.write("#     title: 'meRanTK: alignment outcome'\n#     ylab: 'Reads (pairs)'\n")
        fh.write("Sample\t" + "\t".join(cats) + "\n")
        fh.write(s + "\t" + "\t".join(f"{y:.0f}" for _, y in outcome) + "\n")

    # ---- general statistics
    pct_unique = sum(y for k, y in outcome if k.startswith("unique")) * 100.0 / tot
    pct_multi = sum(y for k, y in outcome if k.startswith("multi")) * 100.0 / tot
    cols = {"pct_unique": pct_unique, "pct_multi": pct_multi}
    mm = find(ast, "mismatch + indel rate", "Unique alignments")
    if mm is not None and num(mm) is not None:
        cols["mismatch_rate"] = num(mm)
    sc = find(ast, "soft clipped bases", "Unique alignments")
    if sc is not None and num(sc) is not None:
        cols["softclip"] = num(sc)
    cr = find(cst, "gene conversion rate, median") or find(cst, "conversion rate, all covered", "Conversion")
    if cr is not None and num(cr) is not None:
        cols["conversion"] = num(cr) * 100.0
    cand = find(cst, "candidate sites", "Calls")
    if cand is not None:
        cols["sites"] = num(cand)
    sig = find(cst, "significant at FDR", "Calls")
    if sig is not None:
        cols["sites_fdr"] = num(sig)
    if a.annot_stats:
        st = find(read_stats(a.annot_stats), "in a stable structure", "Secondary structure")
        if st is not None and num(st, "percent") is not None:
            cols["struct"] = num(st, "percent")
    meta = {
        "pct_unique": ("Unique", "Uniquely aligned reads (pairs) [%]", 0, 100, "Greens", "%"),
        "pct_multi": ("Multi", "Multi-mapping reads (pairs) [%]", 0, 100, "Oranges", "%"),
        "mismatch_rate": ("Mismatch", "Mismatches + indels per aligned base [%] (conversions excluded)", 0, None, "Reds", "%"),
        "softclip": ("Soft clip", "Soft clipped bases [%]", 0, None, "Reds", "%"),
        "conversion": ("C->T conv.", "C->T conversion rate [%] (gene median)", 90, 100, "Blues", "%"),
        "sites": ("m5C sites", "Candidate m5C sites", 0, None, "Purples", ""),
        "sites_fdr": ("m5C FDR", "m5C sites significant at the FDR threshold", 0, None, "Purples", ""),
        "struct": ("Struct.", "Sites in a stable secondary structure (struct_flag), candidates for incomplete "
                   "conversion [%]", 0, 100, "Oranges", "%"),
    }
    with open(f"{s}_merantk_genstats_mqc.tsv", "w") as fh:
        fh.write("# id: 'merantk_genstats'\n# plot_type: 'generalstats'\n# pconfig:\n")
        for k in cols:
            t, d, lo, hi, scale, suf = meta[k]
            fh.write(f"#     - {k}:\n#         title: '{t}'\n#         description: '{d}'\n")
            fh.write(f"#         min: {lo}\n")
            if hi is not None:
                fh.write(f"#         max: {hi}\n")
            fh.write(f"#         scale: '{scale}'\n#         format: '{{:,.2f}}'\n" if suf else
                     f"#         scale: '{scale}'\n#         format: '{{:,.0f}}'\n")
            if suf:
                fh.write(f"#         suffix: '{suf}'\n")
        fh.write("Sample\t" + "\t".join(cols) + "\n")
        fh.write(s + "\t" + "\t".join(f"{v:.4f}" for v in cols.values()) + "\n")

    # ---- line graphs
    def line(sid, title, xlab, ylab, data, **extra):
        pconfig = {"id": sid + "_plot", "title": title, "xlab": xlab, "ylab": ylab}
        pconfig.update(extra)
        write_yaml(f"{s}_{sid}_mqc.yaml", {"id": sid, "section_name": title, "plot_type": "linegraph",
                                           "pconfig": pconfig, "data": {s: data}})

    nm = ahi.get("nm_per_alignment", [])
    nmtot = sum(y for _, y in nm)
    if nmtot:
        line("merantk_align_nm", "meRanTK: mismatches per unique alignment", "mismatches + indels (NM)",
             "% of alignment records", {i: 100.0 * y / nmtot for i, (_, y) in enumerate(nm)},
             categories=True)
        # categories=True treats x as labels, so the last bin (>=10) keeps its name
    cov = chi.get("c_coverage", [])
    ntot = sum(y for _, y in cov)
    if ntot:
        acc, rest = {}, ntot
        for x, y in sorted(((int(x), y) for x, y in cov)):
            acc[x] = 100.0 * rest / ntot  # share of Cs with coverage >= x
            rest -= y
        line("merantk_call_coverage", "meRanCall: coverage of reference Cs", "coverage (reads)",
             "% of covered Cs with at least this coverage", acc, xLog=True, ymin=0, ymax=100)
    gcr = chi.get("gene_conversion_rate", [])
    if gcr:
        line("merantk_call_gene_cr", "meRanCall: gene conversion rates", "conversion rate", "genes",
             {float(x): y for x, y in gcr})
    mr = chi.get("m_sites_meth_rate", [])
    if mr and sum(y for _, y in mr):
        data = {float(x): y for x, y in mr}
        line("merantk_call_meth_rate", "meRanCall: methylation rate of M sites", "methylation rate",
             "sites", data, xmin=0, xmax=1)

    # ---- call summary table
    base = chi.get("bases", [])
    bt = sum(y for _, y in base) or 1.0
    if base:
        with open(f"{s}_merantk_call_bases_mqc.tsv", "w") as fh:
            fh.write("# id: 'merantk_call_bases'\n# section_name: 'meRanCall: fate of the aligned bases'\n")
            fh.write("# description: 'Aligned bases in the called regions: counted vs. filtered (quality, mate overlap, "
                     "duplicates, C cutoff).'\n# plot_type: 'bargraph'\n# pconfig:\n")
            fh.write("#     id: 'merantk_call_bases_plot'\n#     title: 'meRanCall: fate of the aligned bases'\n")
            fh.write("#     ylab: 'Bases'\n")
            fh.write("Sample\t" + "\t".join(k for k, _ in base) + "\n")
            fh.write(s + "\t" + "\t".join(f"{y:.0f}" for _, y in base) + "\n")

    # ---- annotation of the sites
    if a.annot_hist:
        ann = read_hist(a.annot_hist)
        reg = [(k, y) for k, y in ann.get("region", []) if y]
        if reg:
            with open(f"{s}_merantk_annot_region_mqc.tsv", "w") as fh:
                fh.write("# id: 'merantk_annot_region'\n# section_name: 'meRanTK: region of the sites'\n")
                fh.write("# description: 'Region of the called sites: CDS, UTRs, non-coding exons, introns, intergenic.'\n")
                fh.write("# plot_type: 'bargraph'\n# pconfig:\n#     id: 'merantk_annot_region_plot'\n")
                fh.write("#     title: 'meRanTK: region of the sites'\n#     ylab: 'Sites'\n")
                fh.write("Sample\t" + "\t".join(k for k, _ in reg) + "\n")
                fh.write(s + "\t" + "\t".join(f"{y:.0f}" for _, y in reg) + "\n")
        meta_h = ann.get("metagene", [])
        if sum(y for _, y in meta_h):
            tot_m = sum(y for _, y in meta_h)
            line("merantk_annot_metagene", "meRanTK: position of the sites along the mRNA",
                 "5'UTR (0-1), CDS (1-2), 3'UTR (2-3)", "% of sites in mRNA",
                 {float(x): 100.0 * y / tot_m for x, y in meta_h})
        bio = [(k, y) for k, y in ann.get("biotype", []) if y]
        if bio:
            with open(f"{s}_merantk_annot_biotype_mqc.tsv", "w") as fh:
                fh.write("# id: 'merantk_annot_biotype'\n# section_name: 'meRanTK: gene biotype of the sites'\n")
                fh.write("# description: 'Gene biotype of the called sites in genes (top 10, the rest as other).'\n")
                fh.write("# plot_type: 'bargraph'\n# pconfig:\n#     id: 'merantk_annot_biotype_plot'\n")
                fh.write("#     title: 'meRanTK: gene biotype of the sites'\n#     ylab: 'Sites'\n")
                fh.write("Sample\t" + "\t".join(k for k, _ in bio) + "\n")
                fh.write(s + "\t" + "\t".join(f"{y:.0f}" for _, y in bio) + "\n")
        dens = ann.get("metagene_density", [])
        if dens:
            line("merantk_annot_density", "meRanTK: density of the m5C sites along the mRNA",
                 "5'UTR (0-1), CDS (1-2), 3'UTR (2-3)", "density", {float(x): y for x, y in dens}, ymin=0)
        su = ann.get("struct_unpaired", [])
        stot = sum(y for _, y in su)
        if stot:
            line("merantk_annot_struct", "meRanTK: secondary structure at the sites",
                 "probability that the site is unpaired (ViennaRNA)", "% of folded sites",
                 {float(x): 100.0 * y / stot for x, y in su}, xmin=0, xmax=1, ymin=0)
        mot = [(k, y) for k, y in ann.get("motif", []) if y]
        if mot:
            with open(f"{s}_merantk_annot_motif_mqc.tsv", "w") as fh:
                fh.write("# id: 'merantk_annot_motif'\n# section_name: 'meRanTK: motif class of the sites'\n")
                fh.write("# plot_type: 'bargraph'\n# pconfig:\n#     id: 'merantk_annot_motif_plot'\n")
                fh.write("#     title: 'meRanTK: motif class of the sites'\n#     ylab: 'Sites'\n")
                fh.write("Sample\t" + "\t".join(k for k, _ in mot) + "\n")
                fh.write(s + "\t" + "\t".join(f"{y:.0f}" for _, y in mot) + "\n")


if __name__ == "__main__":
    main()
