#!/usr/bin/env python3
"""Hull-number decoder report. Input: csv from tools/hin_report.sh. Output: report.html + csv files. Changes nothing."""
import sys, csv, re, html, collections as C, statistics as S, datetime
src, out, db = sys.argv[1:4]
def num(x):
    try: return float(x)
    except (TypeError, ValueError): return None
base = lambda c: c.replace(' (2000 on)', '')
H = {}
for r in csv.DictReader(open(src)):
    h = H.setdefault(r['hull'], dict(id=r['hull'], cls=set(), full=set(), yard=r['yard'], name=r['name'], len=None, br=None, year=None, hin=''))
    h['cls'].add(base(r['cls'])); h['full'].add(r['cls'])
    h['len'] = h['len'] or num(r['len']); h['br'] = h['br'] or num(r['br']); h['year'] = h['year'] or num(r['year'])
    h['hin'] = h['hin'] or re.sub(r'[^A-Z0-9]', '', (r['hin'] or '').upper())
for h in H.values():
    m = re.match(r'([A-Z]{3})([A-Z0-9]{2})', h['hin'])
    h['mic'], h['code'] = (m[1], m[1] + (m[2][0] if m[1] == 'CPD' and m[2][1].isdigit() else m[2])) if m else (None, None)
hulls = list(H.values())
single = [h for h in hulls if len(h['cls']) == 1]
one = lambda h: next(iter(h['cls']))
# what each code means, from boats filed in exactly one class
code_cls = C.defaultdict(C.Counter); code_h = C.defaultdict(list); cls_code = C.defaultdict(C.Counter); cls_len = C.defaultdict(list)
for h in hulls:
    if h['code']: code_h[h['code']].append(h)
for h in single:
    if h['len']: cls_len[one(h)].append(h['len'])
    if h['code']: code_cls[h['code']][one(h)] += 1; cls_code[one(h)][h['code']] += 1
def home(code):                       # (class, n, total) when the code points at one class
    c = code_cls.get(code)
    if not c: return None
    k, n = c.most_common(1)[0]; t = sum(c.values())
    return (k, n, t) if t >= 5 and n / t >= .8 else None
# 1 double-listed boats
dbl = []
for h in hulls:
    if len(h['cls']) < 2: continue
    c = home(h['code']) if h['code'] else None
    if c and c[0] in h['cls']: sug, why = c[0], f"code {h['code']}: {c[1]} of {c[2]} single-class boats"
    else:
        ds = sorted((abs(h['len'] - S.median(cls_len[k])), k) for k in h['cls'] if h['len'] and len(cls_len[k]) >= 3)
        if len(ds) == len(h['cls']) and ds[1][0] - ds[0][0] >= .3: sug, why = ds[0][1], f"length {h['len']} nearest {ds[0][1]}"
        else: sug, why = '', 'undecided'
    dbl.append((' + '.join(sorted(h['cls'])), h, sug, why))
pairs = C.defaultdict(list)
for p, h, s, w in dbl: pairs[p].append((h, s, w))
# 2 code disagrees with the class
dis = []
for h in single:
    c = home(h['code']) if h['code'] else None
    if c and c[0] != one(h): dis.append((h, c))
# 3 mixed classes
mixed = [(k, sum(c.values()), c) for k, c in cls_code.items() if sum(c.values()) >= 8 and c.most_common(1)[0][1] / sum(c.values()) < .6]
mixed.sort(key=lambda t: -t[1])
# 4 inferred class for boats with no hull number; tested by hiding the number of boats that have one
ref = C.defaultdict(list)
for h in single:
    if h['code'] and h['len'] and h['br'] and h['year']: ref[h['yard']].append(h)
def infer(h):
    n = C.Counter()
    for r in ref[h['yard']]:
        if r is not h and abs(r['len'] - h['len']) <= .3 and abs(r['br'] - h['br']) <= .4 and abs(r['year'] - h['year']) <= 2: n[r['code']] += 1
    t = sum(n.values())
    if t < 3: return None
    k, v = n.most_common(1)[0]
    return (k, v, t) if v / t >= .8 else None
tst = [(h, infer(h)) for hs in ref.values() for h in hs]
ans = [(h, g) for h, g in tst if g]; right = sum(g[0] == h['code'] for h, g in ans)
nohin = [h for h in hulls if not h['code']]
inf = [(h, g) for h in nohin if h['len'] and h['br'] and h['year'] for g in [infer(h)] if g]
infdis = [(h, g, home(g[0])) for h, g in inf if home(g[0]) and len(h['cls']) == 1 and home(g[0])[0] != one(h)]
# 5 codes that spell the model number, against the number in the class name
lit = C.Counter(); litx = C.defaultdict(list)
for h in hulls:
    m = re.fullmatch(r'(?:VKY|HWS|THC|HRH|EGH)(\d\d)', h['code'] or '')
    if not m: continue
    for k in h['cls']:
        n = re.search(r'\b(\d\d)\d?\b', k)
        if n and n[1] != m[1]: lit[(k, h['code'])] += 1
# output
def w(fn, head, rows):
    with open(f'{out}/{fn}', 'w', newline='') as f: c = csv.writer(f); c.writerow(head); c.writerows(rows)
yr = lambda h: int(h['year']) if h['year'] else ''
w('double_listed.csv', ['classes', 'boat', 'year', 'hin', 'length', 'suggested', 'why', 'hull_id'], [(p, h['name'], yr(h), h['hin'], h['len'], s, y, h['id']) for p, h, s, y in sorted(dbl, key=lambda t: t[0])])
w('code_disagrees.csv', ['filed_under', 'code_says', 'boat', 'year', 'hin', 'length', 'evidence', 'hull_id'], [(one(h), c[0], h['name'], yr(h), h['hin'], h['len'], f'{c[1]} of {c[2]}', h['id']) for h, c in sorted(dis, key=lambda t: one(t[0]))])
w('inferred_no_hin.csv', ['filed_under', 'inferred_code', 'boat', 'year', 'length', 'beam', 'sisters', 'hull_id'], [(' + '.join(sorted(h['cls'])), g[0], h['name'], yr(h), h['len'], h['br'], f'{g[1]} of {g[2]}', h['id']) for h, g in inf])
key = []
for k, hs in code_h.items():
    if len(hs) < 5: continue
    L = [x['len'] for x in hs if x['len']]; Y = [x['year'] for x in hs if x['year']]; B = [x['br'] for x in hs if x['br']]
    c = C.Counter(y for x in hs for y in x['cls'])
    q = sorted(L); spread = (q[int(.9 * (len(q) - 1))] - q[int(.1 * (len(q) - 1))]) if q else 0
    key.append((hs[0]['yard'] or '', k, len(hs), int(min(Y)) if Y else '', int(max(Y)) if Y else '', S.median(L) if L else '', round(spread, 1), S.median(B) if B else '', ', '.join(f'{a} {n}' for a, n in c.most_common(4)), home(k)[0] if home(k) else ''))
key.sort(key=lambda t: (t[0], t[5] or 0))
w('code_key.csv', ['builder', 'code', 'boats', 'first', 'last', 'median_length', 'length_spread', 'median_beam', 'filed_under_now', 'points_at', 'BJ_name'], [k + ('',) for k in key])
e = lambda x: html.escape(str(x))
def tab(head, rows): return '<div class="s"><table><tr>' + ''.join(f'<th>{e(x)}</th>' for x in head) + '</tr>' + ''.join('<tr>' + ''.join(f'<td>{e(x)}</td>' for x in r) + '</tr>' for r in rows) + '</table></div>'
dp = [(p, len(v), sum(1 for x in v if x[1]), ', '.join(f'{a} {n}' for a, n in C.Counter(x[1] for x in v if x[1]).most_common())) for p, v in sorted(pairs.items(), key=lambda t: -len(t[1]))]
dg = C.Counter((one(h), c[0], h['code'], f'{c[1]} of {c[2]}') for h, c in dis)
ig = C.Counter((one(h), c[0], g[0]) for h, g, c in infdis)
P = lambda a, b: f'{100 * a / b:.0f}%' if b else '-'
open(f'{out}/report.html', 'w').write(f'''<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Hull number report</title>
<style>body{{font:15px/1.5 system-ui;max-width:1000px;margin:2em auto;padding:0 16px;background:#fff;color:#222}}table{{border-collapse:collapse}}td,th{{border:1px solid #ccc;padding:3px 8px;text-align:left;vertical-align:top}}th{{background:#f3ece2}}.s{{overflow-x:auto}}</style>
<h1>Hull number report</h1><p>{db}, {datetime.date.today()}. Read-only: nothing was changed. "(2000 on)" classes count with their older class. Full lists are in the csv files beside this page.</p>
{tab(['What', 'Boats'], [('Boats in classes', len(hulls)), ('With a usable hull number', len(hulls) - len(nohin)), ('In two or more classes', len(dbl)), ('... of those, with a suggested home', sum(1 for d in dbl if d[2])), ('Filed against their code', len(dis)), ('Without a hull number', len(nohin)), ('... of those, code inferred from sister boats', len(inf)), ('... of those, disagreeing with their class', len(infdis))])}
<h2>How good is the inference?</h2><p>Hiding the hull number of {len(tst)} boats that have one: it answered for {len(ans)} ({P(len(ans), len(tst))}) and was right on {right} ({P(right, len(ans))}).</p>
<h2>1. Boats in two or more classes</h2>{tab(['Classes', 'Boats', 'With a suggestion', 'Suggested home'], dp)}
<h2>2. Code disagrees with the class</h2>{tab(['Filed under', 'Code says', 'Code', 'Evidence', 'Boats'], [(*k, n) for k, n in dg.most_common()])}
<h2>3. Classes holding several codes</h2>{tab(['Class', 'Numbered boats', 'Codes'], [(k, n, ', '.join(f'{a} {b}' for a, b in c.most_common(8))) for k, n, c in mixed])}
<h2>4. No hull number, sisters point elsewhere</h2>{tab(['Filed under', 'Sisters say', 'Code', 'Boats'], [(*k, n) for k, n in ig.most_common()])}
<h2>5. Code spells a different number than the class name</h2><p>Viking, Sabre, Hinckley and Egg Harbor put the length or model number in the code. A whole class here suggests the class name came from a rounded length.</p>{tab(['Class', 'Code', 'Boats'], [(*k, n) for k, n in lit.most_common() if n >= 3])}
<h2>6. Code key</h2><p>Every code with 5 or more boats. Names for BJ to fill in (code_key.csv).</p>{tab(['Builder', 'Code', 'Boats', 'First', 'Last', 'Length', 'Spread', 'Beam', 'Filed under now', 'Points at'], key)}''')
print('hulls', len(hulls), 'coded', len(hulls) - len(nohin), 'double', len(dbl), 'suggested', sum(1 for d in dbl if d[2]), 'disagree', len(dis), 'mixed', len(mixed), 'codes', len(key))
print('inference test', len(tst), 'answered', len(ans), 'right', right, '| nohin', len(nohin), 'inferred', len(inf), 'disagree', len(infdis))
for r in dp[:25]: print(r)
print('LIT'); [print(k, n) for k, n in lit.most_common(24)]
print('DIS'); [print(k, n) for k, n in dg.most_common(20)]
print('INF'); [print(k, n) for k, n in ig.most_common(15)]
