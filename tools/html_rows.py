#!/usr/bin/env python3
"""A results web page -> plain text, one table row per line (cells joined by two spaces), for tools/race_pdf.py.
  python3 -I tools/html_rows.py PAGE.html OUT.txt
"""
import html, re, sys
t = open(sys.argv[1], encoding="utf-8", errors="replace").read()
t = re.sub(r"(?is)<(script|style).*?</\1>", "", t)
out = []
for tr in re.findall(r"(?is)<tr[^>]*>(.*?)</tr>", t):
    cells = [re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", c))).strip() for c in re.findall(r"(?is)<t[dh][^>]*>(.*?)</t[dh]>", tr)]
    if any(cells): out.append("  ".join(cells))
open(sys.argv[2], "w").write("\n".join(out) + "\n")
