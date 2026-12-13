#!/usr/bin/env python3
"""Generate the small synthetic RNA-BSseq data set of the test profile (deterministic).

* genome.fa / genes.gtf: a 240 kb random "genome" with 40 genes (3 exons each, both strands)
* spikein.fa:            a short unmethylated control sequence (added with --additional_fasta)
* genes.gtf also has CDS features (5'UTR, CDS, 3'UTR), known_sites.bed the first 120 planted sites and
  snps.vcf.gz (+ .tbi) five SNVs at planted sites
* <sample>_R{1,2}.fastq.gz: 4 samples (WT_1, WT_2, KO_1, KO_2), reverse stranded paired-end reads, 99.5% C->T
  conversion, adapter read-through in short fragments, 300 planted methylated sites
  (50% methylated in WT, 10% in KO for the first 100 sites -> differential methylation)
"""
import gzip
import random

rng = random.Random(7)
COMP = str.maketrans("ACGTN", "TGCAN")
rc = lambda s: s.translate(COMP)[::-1]  # noqa: E731
AD1, AD2 = "AGATCGGAAGAGCACACGTCTGAACTCCAGTCAC", "AGATCGGAAGAGCGTCGTGTAGGGAAAGA"
LEN, NPAIRS = 100, 10_000

genome = "".join(rng.choice("ACGT") for _ in range(240_000))
spike = "".join(rng.choice("ACGT") for _ in range(2_000))

genes, exons = [], []  # exons: (start, end, strand, gene)
for g in range(40):
    start = 2_000 + g * 5_500
    strand = "+" if g % 2 == 0 else "-"
    pos = start
    ex = []
    for _ in range(3):
        ex.append((pos, pos + 1_500))
        pos += 1_500 + 500
    genes.append((f"gene{g + 1}", start, ex[-1][1], strand))
    exons += [(a, b, strand, f"gene{g + 1}") for a, b in ex]

with open("genome.fa", "w") as fh:
    fh.write(">chrT\n" + "\n".join(genome[i:i + 60] for i in range(0, len(genome), 60)) + "\n")
with open("spikein.fa", "w") as fh:
    fh.write(">SPIKE1\n" + "\n".join(spike[i:i + 60] for i in range(0, len(spike), 60)) + "\n")
with open("genes.gtf", "w") as fh:
    for name, a, b, strand in genes:
        attr = f'gene_id "{name}"; transcript_id "{name}.1"; gene_name "{name}"; gene_type "protein_coding";'
        fh.write(f"chrT\ttest\tgene\t{a + 1}\t{b}\t.\t{strand}\t.\t{attr}\n")
        fh.write(f"chrT\ttest\ttranscript\t{a + 1}\t{b}\t.\t{strand}\t.\t{attr}\n")
    for a, b, strand, name in exons:
        attr = f'gene_id "{name}"; transcript_id "{name}.1"; gene_name "{name}"; gene_type "protein_coding";'
        fh.write(f"chrT\ttest\texon\t{a + 1}\t{b}\t.\t{strand}\t.\t{attr}\n")
    for name, a, b, strand in genes:  # CDS: starts 300 nt into the first exon, ends 300 nt before the last
        attr = f'gene_id "{name}"; transcript_id "{name}.1"; gene_name "{name}"; gene_type "protein_coding";'
        for ea, eb, st_, gn in exons:
            if gn == name:
                ca, cb = max(ea, a + 300), min(eb, b - 300)
                if cb > ca:
                    fh.write(f"chrT\ttest\tCDS\t{ca + 1}\t{cb}\t.\t{strand}\t0\t{attr}\n")

# methylated sites: C in the RNA at these (position, strand)
cand = []
for a, b, strand, _ in exons:
    for p in range(a, b):
        if (strand == "+" and genome[p] == "C") or (strand == "-" and genome[p] == "G"):
            cand.append((p, strand))
meth = rng.sample(cand, 300)
level = {s: (0.5, 0.1) if i < 100 else (0.5, 0.5) for i, s in enumerate(meth)}  # (WT, KO)


# known sites (BED, 0-based) and SNVs (VCF) at planted sites; a separate generator keeps the reads unchanged
rng2 = random.Random(11)
with open("known_sites.bed", "w") as fh:
    for p, strand in sorted(meth[:120]):
        fh.write(f"chrT\t{p}\t{p + 1}\tknown\t0\t{strand}\n")
snp_pos = sorted(p for p, _ in rng2.sample(meth, 5))
with open("snps.vcf", "w") as fh:
    fh.write("##fileformat=VCFv4.2\n##contig=<ID=chrT,length=%d>\n#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\n"
             % len(genome))
    for p in snp_pos:
        ref_b = genome[p]
        fh.write(f"chrT\t{p + 1}\t.\t{ref_b}\t{'A' if ref_b != 'A' else 'C'}\t.\t.\t.\n")
import pysam  # noqa: E402

pysam.tabix_index("snps.vcf", preset="vcf", force=True)  # snps.vcf.gz + snps.vcf.gz.tbi


def qual(n):
    return "".join(chr(33 + max(2, min(40, int(rng.gauss(36, 4))))) for _ in range(n))


def sample(name, cond, seed):
    r = random.Random(seed)
    with gzip.open(f"{name}_R1.fastq.gz", "wt", compresslevel=9) as f1, gzip.open(f"{name}_R2.fastq.gz", "wt", compresslevel=9) as f2:
        for i in range(NPAIRS):
            a, b, strand, _ = exons[r.randrange(len(exons))]
            fl = r.randrange(70, 280)
            s = r.randrange(a, b - fl)
            rna = [(genome[p], p) for p in range(s, s + fl)]
            if strand == "-":
                rna = [(c.translate(COMP), p) for c, p in rna][::-1]
            conv = []
            for c, p in rna:
                if c == "C":
                    keep = level[(p, strand)][cond] if (p, strand) in level else 0.005
                    conv.append("C" if r.random() < keep else "T")
                else:
                    conv.append(c)
            conv = "".join(conv)
            d = rc(conv)  # cDNA (complementary to the RNA): reverse stranded library
            s1 = (d + AD1 + "A" * LEN)[:LEN]
            s2 = (conv + AD2 + "A" * LEN)[:LEN]
            h = f"@{name}:1:FC:1:{i // 1000}:{i % 1000}:{i}"
            f1.write(f"{h} 1:N:0:ACGT\n{s1}\n+\n{qual(LEN)}\n")
            f2.write(f"{h} 2:N:0:ACGT\n{s2}\n+\n{qual(LEN)}\n")


for k, (name, cond) in enumerate([("WT_1", 0), ("WT_2", 0), ("KO_1", 1), ("KO_2", 1)]):
    sample(name, cond, 100 + k)
