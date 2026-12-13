#!/usr/bin/env python3
"""Rolling archive of the live backups (BJ Dec 12 2026: age out the old ones, keep the major releases).

  python3 -I tools/roll_backups.py                 show what stays and what would go; changes nothing
  python3 -I tools/roll_backups.py --plan FILE     the same, and write the list to FILE for BJ to approve
  python3 -I tools/roll_backups.py --apply FILE    remove exactly what FILE lists, nothing else
  python3 -I tools/roll_backups.py --auto          after each backup, once BJ has approved the rule: at most 3 backups a run

What stays: every major release (moved to archive/, never aged out), the newest 10, the last one of each day for 14 days,
the last one of each month for good. A backup is a pair: flashback_<time> + dev_<time>_<word>.
Second copies in mac_copy/ go: they sit on the same drive as the originals, so they protect nothing.
Before anything is removed, every backup that stays is read back against its checksums; one bad file stops the run.
Only folders of those exact names are ever touched: never logs, state files, database dumps or the copies in Azure.
"""
import datetime, hashlib, os, pathlib, re, shutil, subprocess, sys

ROOT = pathlib.Path(os.environ.get("ROLL_ROOT", "/Volumes/yachtpedigree/nala-backups"))
ARCHIVE, COPY = ROOT / "archive", ROOT / "mac_copy"
NEWEST, DAYS, AUTO_MOST = 10, 14, 3
MAJORS = {  # add a line when BJ calls a release major
    "2026-12-03_0032": "first complete backup; map of where she has been",
    "2026-12-03_0235": "map open to everyone, Shannon videos, tier 2 builders",
    "2026-12-03_0835": "scraper and daily AIS",
    "2026-12-03_1557": "release 1 (live-2026-12-03)",
    "2026-12-11_1505": "AIS history (live-2026-12-11)",
    "2026-12-11_1950": "boat page AIS line; first video batches",
    "2026-12-12_0008": "Tartan and Morris 38 data",
    "2026-12-12_0609": "selling release and the buyer's guide",
    "2026-12-13_1449": "story page, sail and power fleets apart, Alberg and Bristol",
}
STAMP = r"(\d{4}-\d\d-\d\d_\d{4})"


def stop(why):
    sys.exit(f"STOP: {why}. Nothing more was removed.")


def backups(folder):
    """{time of the dev half: (dev folder, flashback folder)}; only finished pairs, anything else is left alone"""
    found = {}
    for dev in sorted(folder.glob("dev_*")) if folder.is_dir() else []:
        m = re.fullmatch(rf"dev_{STAMP}_\w+", dev.name)
        log = dev / "flashback.log"
        if not m or dev.is_symlink() or not dev.is_dir() or not log.is_file():
            continue
        done = re.findall(rf"DONE: \S*/(flashback_{STAMP}) ", log.read_text(errors="replace"))
        flash = folder / done[-1][0] if done else None
        if flash and flash.is_dir() and not flash.is_symlink() and (dev / "SHA256SUMS").is_file() and (flash / "SHA256SUMS").is_file():
            found[m[1]] = (dev, flash)
    return found


def kept(times, today):
    """{time: why it stays}"""
    why, times = {}, sorted(times)
    by_day, by_month = {t[:10]: t for t in times}, {t[:7]: t for t in times}
    for t in by_month.values():
        why[t] = "last of the month"
    for day, t in by_day.items():
        if (today - datetime.date.fromisoformat(day)).days <= DAYS:
            why[t] = "last of the day"
    for t in times[-NEWEST:]:
        why[t] = f"newest {NEWEST}"
    for t in times:
        if t in MAJORS:
            why[t] = "MAJOR: " + MAJORS[t]
    return why


def size(folders):
    return int(subprocess.run(["du", "-skc", *map(str, folders)], capture_output=True, text=True, check=True).stdout.split("\n")[-2].split()[0]) / 1048576 if folders else 0


def verify(folder):
    for line in (folder / "SHA256SUMS").read_text().splitlines():
        want, name = line.split(None, 1)
        h, f = hashlib.sha256(), folder / name.lstrip("*")
        if not f.is_file():
            stop(f"{f} is missing")
        with open(f, "rb") as fh:
            while block := fh.read(1 << 22):
                h.update(block)
        if h.hexdigest() != want:
            stop(f"{f} does not match its checksum")


def remove(folder):
    if folder.parent not in (ROOT, COPY) or folder.is_symlink() or not re.fullmatch(rf"(dev_{STAMP}_\w+|flashback_{STAMP})", folder.name):
        stop(f"{folder} is not a backup folder")
    shutil.rmtree(folder)


def main():
    args = sys.argv[1:]
    mode, name = (args + ["", ""])[:2]
    if mode not in ("", "--plan", "--apply", "--auto") or (mode in ("--plan", "--apply")) != bool(name):
        stop(__doc__)
    if not ROOT.is_dir():
        stop(f"{ROOT} is not there (is the drive plugged in?)")
    here, old = backups(ROOT), backups(ARCHIVE)
    why = kept(here, datetime.date.today())
    go = [t for t in sorted(here) if t not in why]
    # a second copy goes only when its original is still here (or archived) or is going by the rule itself
    copies = [f for pair in backups(COPY).values() for f in pair if (ROOT / f.name).is_dir() or (ARCHIVE / f.name).is_dir()]
    going = [f for t in go for f in here[t]] + sorted(copies)
    print(f"STAY ({len(why)}, {size([f for t in why for f in here[t]]):.0f} GB; plus {len(old)} already in archive/)")
    for t in sorted(why):
        print(f"  {t}  {why[t]}")
    print(f"GO, aged out ({len(go)}, {size([f for t in go for f in here[t]]):.0f} GB)")
    for t in go:
        print(f"  {here[t][0].name}")
    print(f"GO, second copies on the same drive ({len(copies) // 2}, {size(copies):.0f} GB)")
    listed = "".join(f"{f.relative_to(ROOT)}\n" for f in going)
    if mode == "--plan":
        pathlib.Path(name).write_text(listed)
    if mode not in ("--apply", "--auto"):
        return
    if mode == "--apply":   # only what was approved, and only if today's rule still lets all of it go
        wanted = pathlib.Path(name).read_text().splitlines()
        if not wanted or not set(wanted) <= set(listed.splitlines()):
            stop("the approved list holds something that is gone or that should now stay")
        going = [ROOT / w for w in wanted]
    if mode == "--auto" and (len(go) > AUTO_MOST or len(copies) // 2 > AUTO_MOST):
        stop(f"more than {AUTO_MOST} backups would go in one run; show BJ the list")
    if any(COPY.glob(".mutation_*")) or any(COPY.glob(".copying_*")):
        stop("a live change or a backup is running")
    if len(why) < min(NEWEST, len(here)):
        stop("too few would stay")
    for t in sorted(why) if going else []:
        for f in here[t]:
            verify(f)
    if going:
        print(f"checked: all {len(why)} that stay match their checksums")
    for f in going:
        remove(f)
    for t in why:
        if t in MAJORS:
            ARCHIVE.mkdir(mode=0o700, exist_ok=True)
            for f in here[t]:
                f.rename(ARCHIVE / f.name)
    print(f"ROLLED: {len(going)} folders removed, {len(backups(ARCHIVE))} major releases in archive/, {shutil.disk_usage(ROOT).free / 2**30:.0f} GB free")


main()
