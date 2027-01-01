# Class slug -> report names (exact names plus rig/keel variants, and hand matches in MANUAL); see tools/phrf_parse.py. BJ Jan 1 2027.
import json,re,statistics
d=json.load(open('classes.json')); m=json.load(open('match1.json'))
ours={s:(n,meta) for s,n,meta in json.load(open('ours.json'))}
SKIP={'shannon-50','hylas-49-2000-on','little-harbor-42-2000-on'}
MANUAL={
 'baltic-38':['BALTIC 38 DP','BALTIC 38 DP CB'],
 'baltic-42':['BALTIC 42 DP','BALTIC 42 DP CB','BALTIC 42 DP SM','BALTIC 42 DP TM'],
 'baltic-48':['BALTIC 48 DP'],
 'brewer-12-8':['BREWER 12.8/44','BREWER 12.8/44 TM','BREWER 12.8/44 KTH'],
 'bristol-45-5':['BRISTOL 45.5 SLP','BRISTOL 45.5 KTH','BRISTOL 45.5 KEEL'],
 'cape-dory-36':['CAPE DORY 36 CUT','CAPE DORY 36 KTH'],
 'hallberg-rassy-35':['HALBERG-RASSY 35'],'hallberg-rassy-42':['HALBERG-RASSY 42'],
 'hallberg-rassy-43':['HALBERG-RASSY 43'],'hallberg-rassy-49':['HALBERG-RASSY 49','HALBERG-RASSY 49 KETCH'],
 'hinckley-bermuda-40':['HINCKLEY BRM 40-1 YWL','HINCKLEY BRM 40-2 YWL','HINCKLEY BRM 40-3 SLP','HINCKLEY BRM 40-3 YWL'],
 'hinckley-bermuda-40-mkiii':['HINCKLEY BRM 40-3 SLP','HINCKLEY BRM 40-3 YWL'],
 'hinckley-sou-wester-42':['HINCKLEY SW 42','HINCKLEY SW 42 CB','HINCKLEY SW 42-2 CB'],
 'hinckley-sou-wester-50':['HINCKLEY SW 50'],
 'hinckley-sou-wester-51':['HINCKLEY SW 51','HINCKLEY SW 51 CB'],
 'hinckley-sou-wester-59':['HINCKLEY SW 59 CB','HINCKLEY SW 59 CB TM'],
 'hylas-54-center-cockpit':['HYLAS 54'],
 'lyman-morse-seguin-40':['SEGUIN 40'],'lyman-morse-seguin-44-46':['SEGUIN 44 TM','SEGUIN 44 CB TM'],
 'lyman-morse-seguin-49':['SEGUIN 49'],
 'morris-42':['MORRIS 42 DS ODR','MORRIS 42 DS SD ODR'],'morris-m42':['MORRIS 42 DS ODR','MORRIS 42 DS SD ODR'],
 'morris-46':['MORRIS 44/46'],'morris-46-2000-on':['MORRIS 44/46'],'morris-ocean-series-44':['MORRIS 44/46'],
 'morris-annie':['MORRIS 30 ANNIE'],'morris-linda':['MORRIS 28 LINDA'],'morris-m29':['MORRIS 29'],
 'morris-justine':['MORRIS 36 JUSTINE','MORRIS 36 JUSTINE SD','MORRIS 36 JUSTINE TM'],
 'morris-leigh-30':['LEIGH 30'],
 'nautor-swan-36':['SWAN 36'],'nautor-swan-37':['SWAN 37','SWAN 37 TM'],'nautor-swan-371':['SWAN 371','SWAN 371 SD'],
 'nautor-swan-38':['SWAN 38','SWAN 38 SM'],'nautor-swan-39':['SWAN 39'],'nautor-swan-391':['SWAN 391','SWAN 391 SD'],
 'nautor-swan-40':['SWAN 40','SWAN 40 TM'],'nautor-swan-41':['SWAN 41'],'nautor-swan-411':['SWAN 411'],
 'nautor-swan-44':['SWAN 44','SWAN 44 SM'],'nautor-swan-44-frers':['SWAN 44 MK II'],
 'nautor-swan-441':['SWAN 441','SWAN 441 R'],'nautor-swan-45':['SWAN 45'],
 'nautor-swan-47':['SWAN 47','SWAN 47 CB'],'nautor-swan-48':['SWAN 48','SWAN 48 SM','SWAN 48 TM'],
 'nautor-swan-51':['SWAN 51','SWAN 51 CB'],'nautor-swan-53':['SWAN 53','SWAN 53 CB','SWAN 53 CB SM','SWAN 53 DK SM','SWAN 53 SM SD'],
 'nautor-swan-56':['SWAN 56','SWAN 56 R','SWAN 56 SD'],'nautor-swan-57':['SWAN 57','SWAN 57 CB','SWAN 57 RS','SWAN 57 KTH','SWAN 57 CB KTH'],
 'nautor-swan-59':['SWAN 59','SWAN 59 CB SM'],'nautor-swan-60':['SWAN 60','SWAN 60 R'],'nautor-swan-61':['SWAN 61'],
 'sabre-40':['SABRE 40-2','SABRE 40-2 DK','SABRE 40-2 WK','SABRE 40-2 TM DK'],
 'sabre-42-cn-sloop':['SABRE 42','SABRE 42 CB'],'sabre-386':['SABRE 386 TR','SABRE 386 WK'],
 'shannon-37':['SHANNON 37 CUTTER'],'shannon-38':['SHANNON 38 SLP','SHANNON 38 KTH','SHANNON 38 KTH CB'],
 'shannon-43':['SHANNON 43 CB'],'shannon-51':['SHANNON 51 KTH'],
 'tartan-34c':['TARTAN 34','TARTAN 34 (201+)'],'tartan-37':['TARTAN 37-1','TARTAN 37-1 CB'],
 'tartan-tock-41':['TARTAN 41','TARTAN 41 DK','TARTAN 41 SK','TARTAN 41 TM','TARTAN 41 KET'],
 'taswell-43-all-season':['TASWELL 43'],
 'valiant-40':['VALIANT 40-1 (101-199)','VALIANT 40-1 (200-235)','VALIANT 40-2','VALIANT 40 CUTTER'],
 'valiant-50':['VALIANT 50 SM'],
}
SUF={'SLP','YWL','KTH','KET','CUT','CUTTER','CB','SD','TM','SM','DK','WK','MH','FR','CC','AC','PH','SK','LK','K','KEEL','YAWL','KETCH','SLOOP','VTM','IB','SCH'}
out={}
for slug,name,keys in m['exact']:
    if slug in SKIP: continue
    base=keys[0]; names=[base]+[k for k in d if k.startswith(base+' ') and set(k[len(base)+1:].split())<=SUF]
    out[slug]=names
out.update(MANUAL)
res={}
for slug,names in out.items():
    rows=[]
    for k in names:
        e=[x for x in d.get(k,[]) if x['region'] and x['h'] is not None]
        if not e: continue
        hs=[x['h'] for x in e]
        ne=[x['h'] for x in e if x['region']=='NEW ENGLAND']
        rows.append(dict(listed=k,fleets=len(e),low=min(hs),high=max(hs),median=int(statistics.median(hs)),new_england=ne[0] if ne else None,
                         boats=sum(x['n'] or 0 for x in e)))
    if rows: res[slug]=dict(label=ours[slug][0],rows=rows)
json.dump(res,open('phrf_by_class.json','w'),indent=1)
print(len(res),'classes with PHRF of',len(ours))
for s in ['tartan-34c','hinckley-bermuda-40','nautor-swan-44','cape-dory-36','sabre-38']: print(s,res.get(s))
