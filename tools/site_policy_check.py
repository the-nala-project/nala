#!/usr/bin/env python3
"""Site policy checker for The Nala Project's collector (decision 33, research/BROKERS.md §4).

For each broker site in data/rosters/brokers.csv it:
  1. fetches robots.txt and asks whether our crawler may fetch the listing pages;
  2. detects bot protection (403 / Cloudflare challenge) or an unreachable site;
  3. finds the site's terms page and flags clauses about scraping/crawling/automated access.

It writes data/site_policy.csv with a verdict per site:
  YELLOW_OK     robots allows, no bot wall, no ToS flags found  -> polite fact-only fetch permitted
  REVIEW        ToS mention automated access, or no ToS found -> a human (Bernard) reads before any fetch
  RED_ROBOTS    robots.txt disallows our crawler for listings  -> never automate
  RED_MANUAL    bot protection or unreachable                  -> manual reading or a licensed/partner feed only

This only reads robots.txt, the home page and the terms page. It collects no listing data.
Standard library only. Prototype in Python; the production collector is planned in Rust.
"""
import csv, html, re, sys, time, urllib.parse, urllib.request, urllib.robotparser
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ROSTER = ROOT / "data/rosters/brokers.csv"
OUT = ROOT / "data/site_policy.csv"
UA = "NalaProjectBot/0.1 (+https://github.com/the-nala-project; research; polite)"
DELAY = 2.0  # seconds between requests to the same site
TOS_LINK = re.compile(r'<a[^>]+href="([^"#]+)"[^>]*>(.*?)</a>', re.I | re.S)
TOS_WORDS = re.compile(r"terms|conditions|legal|terms of (use|service)", re.I)
FLAG = re.compile(r"[^.]{0,160}\b(scrap\w*|crawl\w*|spider\w*|robot\w*|automated (means|access|systems?)|data[- ]mining|harvest\w*|extract\w*)\b[^.]{0,160}\.", re.I)


def get(url, timeout=15):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, r.read(400_000).decode("utf-8", "replace"), r.geturl()
    except urllib.error.HTTPError as e:
        body = ""
        try:
            body = e.read(20_000).decode("utf-8", "replace")
        except Exception:
            pass
        return e.code, body, url
    except Exception as e:
        return 0, str(e), url


def check(row):
    site = row["website"].rstrip("/")
    target = row.get("listing_base_url") or site + "/"
    res = {"firm": row["firm"], "website": site, "checked_on": date.today().isoformat(),
           "robots": "", "bot_protection": "no", "tos_url": "", "tos_flags": "", "verdict": ""}

    code, body, _ = get(site + "/")
    time.sleep(DELAY)
    if code == 0:
        res.update(robots="unreachable", verdict="RED_MANUAL")
        return res
    if code in (403, 429, 503) or re.search(r"cloudflare|just a moment|attention required", body[:5000], re.I):
        res.update(bot_protection="yes", verdict="RED_MANUAL")

    rc, rbody, _ = get(site + "/robots.txt")
    time.sleep(DELAY)
    if rc == 200 and rbody.strip():
        rp = urllib.robotparser.RobotFileParser()
        rp.parse(rbody.splitlines())
        res["robots"] = "allowed" if rp.can_fetch(UA, target) else "disallowed"
    else:
        res["robots"] = f"none ({rc})"  # no robots.txt: not a prohibition, ToS still decides

    if res["verdict"]:
        return res
    if res["robots"] == "disallowed":
        res["verdict"] = "RED_ROBOTS"
        return res

    tos = None
    for href, text in TOS_LINK.findall(body):
        if TOS_WORDS.search(re.sub("<[^>]+>", "", text)) or re.search(r"terms|legal", href, re.I):
            tos = urllib.parse.urljoin(site + "/", html.unescape(href))
            break
    if re.search(r"termly\.io|iubenda|termsfeed|policy-viewer", body, re.I):
        res["tos_flags"] = "terms likely embedded via third-party policy iframe (e.g. Termly); human/browser read required"
    if not tos:
        res["verdict"] = "REVIEW"
        res["tos_flags"] = res["tos_flags"] or "no terms page found on home page (could be in an iframe or JS; human check)"
        return res
    res["tos_url"] = tos
    tc, tbody, _ = get(tos)
    time.sleep(DELAY)
    tbody = re.sub(r"<(script|style|noscript)[^>]*>.*?</\1>", " ", tbody, flags=re.I | re.S)
    text = re.sub(r"\s+", " ", re.sub("<[^>]+>", " ", tbody))
    hits = [m.group(0).strip() for m in FLAG.finditer(text)][:3]
    res["tos_flags"] = " | ".join(h[:240] for h in hits)
    res["verdict"] = "REVIEW" if hits or tc != 200 else "YELLOW_OK"
    return res


def main():
    rows = list(csv.DictReader(open(ROSTER)))
    results = []
    for row in rows:
        if not row.get("website"):
            continue
        r = check(row)
        results.append(r)
        print(f"{r['verdict']:<11} {r['firm']:<42} robots={r['robots']:<12} bot={r['bot_protection']}")
    with open(OUT, "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(results[0].keys()))
        w.writeheader()
        w.writerows(results)
    print(f"\nWrote {OUT} ({len(results)} sites)")


if __name__ == "__main__":
    sys.exit(main())
