-- Read-only check, run after every load: powerboats filed under sail and the reverse. Builders like Sabre, Hinckley and Cape Dory used the same length for both.
\pset format unaligned
\pset tuples_only on
with d as (select entity_id,label from core.entity e where entity_type='design' and merged_into is null and gold.design_kind(entity_id)='sail'),
u as (select distinct on (official_number) official_number o, hull_shape s, propulsion_type p, length_ft len, breadth_ft br from bronze.uscg_vessel order by official_number, snapshot desc),
b as (select d.entity_id,d.label,h.label hl,u.* from d join core.relationship r on r.to_entity=d.entity_id and r.rel_type='instance_of_design' and r.recorded_to is null and r.status='accepted' join core.entity h on h.entity_id=r.from_entity left join u on u.o=(regexp_match(h.label,'USCG (\d+)'))[1])
select 'SHAPE',label,count(*) boats,count(s) reg,count(*) filter (where s ilike 'sail%') sail,round(min(len),1),round(max(len),1),round(max(br),1),min(left(hl,40)) from b group by entity_id,label having count(*) filter (where s is not null and s not ilike 'sail%')>=1 and count(*) filter (where s ilike 'sail%')=0 order by 3 desc,2;
select 'NAME',label from core.entity e where entity_type='design' and merged_into is null and gold.design_kind(entity_id)='sail' and label ~* '(express|sedan|trawler|flybridge|fly bridge|picnic|power|convertible|sportfish|motor ?yacht|hardtop|hard top|talaria|eastbay|runabout|lobster|cruiser|tug|launch)' order by 2;
\pset format unaligned
\pset tuples_only on
with d as (select entity_id,label,gold.design_kind(entity_id) k from core.entity where entity_type='design' and merged_into is null),
u as (select distinct on (official_number) official_number o, hull_shape s, length_ft len, breadth_ft br, coalesce(nullif(hin,''),hull_number) hn from bronze.uscg_vessel order by official_number, snapshot desc),
b as (select d.entity_id,d.label,d.k,h.label hl,u.* from d join core.relationship r on r.to_entity=d.entity_id and r.rel_type='instance_of_design' and r.recorded_to is null and r.status='accepted' join core.entity h on h.entity_id=r.from_entity join u on u.o=(regexp_match(h.label,'USCG (\d+)'))[1] where u.s is not null),
m as (select entity_id, count(*) filter (where s ilike 'sail%') ns, percentile_cont(0.5) within group (order by br) filter (where s ilike 'sail%') mb, percentile_cont(0.5) within group (order by len) filter (where s ilike 'sail%') ml from b group by 1)
select * from (
select 'POWER_IN_SAIL' t,label,left(hl,48) hl,len,br,round(mb::numeric,1) usual_beam,ns,hn from b join m using(entity_id) where k='sail' and ns>0 and s not ilike 'sail%' and (abs(br-mb)>=0.6 or abs(len-ml)>=1.5)
union all
select 'SAIL_IN_POWER',label,left(hl,48),len,br,null,ns,hn from b join m using(entity_id) where k='power' and s ilike 'sail%') z order by 1,2,3;

