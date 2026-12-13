"""Positions for the home ports named on the registers -> code/console/src/places.tsv (read by story.rs).

  python3 tools/port_places.py <folder> <places.tsv to write>

<folder> holds ports.txt ("PORT, ST|number of boats" per line) and the USGS names list
gnis/x/Text/PopulatedPlaces_National.txt. A port name with two towns in one state is left out
unless one was settled by hand below; a port that is left out shows without a pin.
"""
import csv,re,collections,sys
S,OUT=sys.argv[1:3]
ST=dict(zip("Alabama Alaska Arizona Arkansas California Colorado Connecticut Delaware Florida Georgia Hawaii Idaho Illinois Indiana Iowa Kansas Kentucky Louisiana Maine Maryland Massachusetts Michigan Minnesota Mississippi Missouri Montana Nebraska Nevada Ohio Oklahoma Oregon Pennsylvania Tennessee Texas Utah Vermont Virginia Washington Wisconsin Wyoming Guam".split(),"AL AK AZ AR CA CO CT DE FL GA HI ID IL IN IA KS KY LA ME MD MA MI MN MS MO MT NE NV OH OK OR PA TN TX UT VT VA WA WI WY GU".split()))
ST.update({"New Hampshire":"NH","New Jersey":"NJ","New Mexico":"NM","New York":"NY","North Carolina":"NC","North Dakota":"ND","Rhode Island":"RI","South Carolina":"SC","South Dakota":"SD","West Virginia":"WV","District of Columbia":"DC","Puerto Rico":"PR","U.S. Virgin Islands":"VI","United States Virgin Islands":"VI","Virgin Islands":"VI","American Samoa":"AS","Commonwealth of the Northern Mariana Islands":"MP"})
import unicodedata
def n(s):
    s=unicodedata.normalize('NFKD',s).encode('ascii','ignore').decode().lower()
    s=re.sub(r"\(.*?\)"," ",s); s=re.sub(r"['’.]","",s); s=re.sub(r"[^a-z0-9]+"," ",s).strip()
    w=s.split(); m={'st':'saint','ste':'sainte','ft':'fort','mt':'mount','pt':'point','hbr':'harbor','bch':'beach','n':'north','s':'south','e':'east','w':'west','is':'island','spgs':'springs','hts':'heights','vlg':'village','pk':'park'}
    return ' '.join(m.get(x,x) for x in w)
G=collections.defaultdict(list); un=set()
for r in csv.DictReader(open(S+'/gnis/x/Text/PopulatedPlaces_National.txt',encoding='utf-8-sig'),delimiter='|'):
    st=ST.get(r['state_name']); 
    if not st: un.add(r['state_name']); continue
    nm=r['feature_name']
    if '(historical)' in nm: continue
    la,lo=float(r['prim_lat_dec'] or 0),float(r['prim_long_dec'] or 0)
    if la and lo: G[(n(nm).replace(' ',''),st)].append((la,lo,nm,r['county_name'],int(r['feature_id'])))
print('unmapped states',un)
import math
def nm(a,b):
    return math.hypot(a[0]-b[0],(a[1]-b[1])*math.cos(math.radians(a[0])))*60
ok=amb=miss=0; A=[];M=[];out=[]
for l in open(S+'/ports.txt'):
    v,c=l.rstrip('\n').rsplit('|',1); c=int(c)
    m=re.match(r'^(.*?),?\s+([A-Z]{2})$',v.strip().upper())
    if not m: miss+=c; M.append((c,v)); continue
    k=(n(m[1]).replace(' ',''),m[2]); g=G.get(k) or []
    if not g: miss+=c; M.append((c,v)); continue
    if max(nm(g[0],x) for x in g)<6: ok+=c; out.append((v,g[0],c)); continue
    amb+=c; A.append((c,v,[(x[3],round(x[0],2),round(x[1],2),x[4]) for x in g]))
print('ok',ok,'ambiguous',amb,len(A),'missing',miss,len(M))
A.sort(key=lambda x:-x[0]); M.sort(key=lambda x:-x[0])
for a in A[:45]: print('AMB',a[0],a[1],a[2][:4])
print('MISS',M[:70])
# --- write the table: sure matches, then the ones with one plain answer, then harbors and islands the town list has no town for
IDS={285506:'LIGHTHOUSE POINT, FL',1667934:'VENTURA, CA',590135:'EDGEWATER, MD',586872:'ROCK HALL, MD',1783503:'BROOKLYN, NY',277468:'ALAMEDA, CA',989291:'MANTEO, NC',879394:'POINT PLEASANT, NJ',1247888:'GEORGETOWN, SC',959162:'OAKDALE, NY',1658031:'BELVEDERE, CA',210206:'RIVERSIDE, CT',1609637:'BOQUERON, PR',1020603:'HAMPSTEAD, NC',566750:'GEORGETOWN, ME',1492456:'ALEXANDRIA, VA',597939:'QUEENSTOWN, MD',284214:'HOMESTEAD, FL',1609841:'CEIBA, PR',1476645:'WHITE STONE, VA',1496841:'CHESAPEAKE, VA',591272:'SHERWOOD, MD',946210:'CENTERPORT, NY',1494947:'FREDERICKSBURG, VA',284369:'HUDSON, FL',882548:'RED BANK, NJ',282217:'ENGLEWOOD, FL',1783506:'ARLINGTON, VA'}
byid={x[4]:x for g in G.values() for x in g}
for i,v in IDS.items(): out.append((v,byid[i],0))
same={('PT PLEASANT, NJ'):879394,'ROCKHALL, MD':586872}
for v,i in same.items(): out.append((v,byid[i],0))
def alias(v,name,st):
    g=G.get((n(name).replace(' ',''),st))
    assert g and len(g)==1,(v,name,g and [(x[2],x[3],x[4]) for x in g]); out.append((v,g[0],0))
for v,name,st in [('HILTON HEAD, SC','Hilton Head Island','SC'),('KONA, HI','Kailua-Kona','HI'),('KAILUA KONA, HI','Kailua-Kona','HI')]:
    try: alias(v,name,st)
    except AssertionError as e: print('no alias',e)
HAND='''CHANNEL ISLANDS, CA|34.17|-119.22
CHANNEL ISLANDS HARBOR, CA|34.17|-119.22
ST THOMAS, VI|18.34|-64.93
ST CROIX, VI|17.73|-64.73
BLOCK ISLAND, RI|41.17|-71.57
HILTON HEAD, SC|32.18|-80.74
KONA, HI|19.64|-155.99
KAILUA-KONA, HI|19.64|-155.99
PORT CANAVERAL, FL|28.41|-80.61
MARCO ISLAND, FL|25.94|-81.72
PADANARAM, MA|41.59|-70.94
MANCHESTER, MA|42.57|-70.77
KENT ISLAND, MD|38.93|-76.33
OCEAN REEF, FL|25.32|-80.28
SANIBEL ISLAND, FL|26.44|-82.08
SOLOMONS ISLAND, MD|38.32|-76.45
SINGER ISLAND, FL|26.79|-80.03
VANCOUVER, CANADA|49.28|-123.12
TORONTO, CANADA|43.65|-79.38
VICTORIA, CANADA|48.43|-123.37
MONTREAL, CANADA|45.50|-73.56
OTTAWA, CANADA|45.42|-75.70
LUNENBURG, CANADA|44.38|-64.31
NARRAGANSETT, RI|41.43|-71.46
HARPSWELL, ME|43.76|-69.98
WESTPORT, MA|41.51|-71.08'''
rows={}
for v,g,c in out: rows.setdefault(v.strip().upper(),(g[0],g[1]))
for l in HAND.split('\n'):
    v,a,b=l.split('|'); rows.setdefault(v,(float(a),float(b)))
with open(OUT,'w') as f:
    for v in sorted(rows): f.write(f"{v}\t{rows[v][0]:.3f}\t{rows[v][1]:.3f}\n")
tot=sum(int(l.rsplit('|',1)[1]) for l in open(S+'/ports.txt')); hit=sum(int(l.rstrip().rsplit('|',1)[1]) for l in open(S+'/ports.txt') if l.rsplit('|',1)[0].strip().upper() in rows)
print('rows',len(rows),'boats placed',hit,'of',tot)
