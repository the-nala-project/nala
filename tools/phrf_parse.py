# Builds code/console/editorial/phrf.json (with tools/phrf_mapping.py) from US Sailing, "PHRF Fleets by Class", 2017 edition:
# https://www.ussailing.org/wp-content/uploads/2018/03/2017-PHRF-Fleets-By-Class.pdf (pdftotext -raw into /tmp/phrf/raw.txt). BJ Jan 1 2027.
import re, json, collections, sys
lines=[l.strip() for l in open('/tmp/phrf/raw.txt', encoding='utf-8', errors='replace')]
# start at the monohull base handicaps section (second "Section 3" heading)
idx=[i for i,l in enumerate(lines) if l.startswith('Section 3')]
start=idx[-1]
ent=re.compile(r'^(.*?)\s*(-?\d{1,3}) ([A-D])(?: (\d\d))?(?: (\d{1,3}))?$')
# pass 1: regions seen on one line with an entry
regions=collections.Counter()
for l in lines[start:]:
    m=ent.match(l)
    if m and m.group(1): regions[m.group(1)]+=1
known={r for r,c in regions.items() if c>=20}
# regions the layout always wraps over two or three lines: the lines just before an entry that has no region on its line
wrap=collections.Counter()
for i,l in enumerate(lines[start:],start):
    m=ent.match(l)
    if m and not m.group(1):
        for k in (2,3): wrap[' '.join(lines[i-k:i])]+=1
known|={r for r,c in wrap.items() if c>=20 and not any(ch.isdigit() for ch in r)}
data=collections.OrderedDict(); cur=None; pend=[]
for l in lines[start:]:
    if not l: continue
    m=ent.match(l)
    if m:
        reg=m.group(1)
        if not reg:
            # wrapped region: longest tail of pend forming a known region
            for k in range(min(3,len(pend)),0,-1):
                cand=' '.join(pend[-k:])
                if cand in known: reg=cand; pend=pend[:-k]; break
        if pend:
            cur=' '.join(pend); pend=[]
            cur=re.sub(r'^.*?Fleet Sec / Mile Exp\. Code Year Num Boats\s*','',cur)
            for r in sorted(known,key=len,reverse=True):
                mm=re.match(re.escape(r)+r' -?\d{1,3}\s+(.*)$',cur)
                if mm: cur=mm.group(1); break
            data.setdefault(cur,[])
        if cur and reg:
            data[cur].append(dict(region=reg,h=int(m.group(2)),code=m.group(3),yr=m.group(4),n=int(m.group(5)) if m.group(5) else None))
        continue
    if re.match(r'^(PHRF|Page|\d+$|Section|Monohull|Multihull|Class|Region|Handicap)',l): continue
    pend.append(l)
json.dump(data, open('/home/claude/phrfwork/classes.json','w'), indent=0)
print(len(data), 'classes;', sum(len(v) for v in data.values()), 'entries')
print(sorted(known))
for k in ['TARTAN 34','BERMUDA 40','PACIFIC SEACRAFT 32','SHANNON 38']:
    print(k, data.get(k))
