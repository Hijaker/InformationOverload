-- Information Overload: the Classes page's Blitz, PBB, BLO and Crystalline Will figures, read from what is already saved.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local Nav=mod:io_dofile(base.."dashboard_navigation")
local Model=mod:io_dofile(base.."dashboard_model")
local Overview=mod:io_dofile(base.."io_overview")
local K=mod:io_dofile(base.."io_data_career")
local Blitz=mod:io_dofile(base.."blitz_sources")
local Private=mod:io_dofile(base.."private_games")
local commas=Overview.commas
local X={}
-- each class's blitzes in order: Brain Burst and Assail by their kill events, the rest by the weapon template their records are saved under
X.blitz_ids={psyker={"brain_burst","assail"},ogryn={"ogryn_grenade_friend_rock","ogryn_grenade_frag","ogryn_grenade_box","ogryn_grenade_box_cluster"},veteran={"frag_grenade","krak_grenade"},zealot={"shock_grenade","fire_grenade"},adamant={"adamant_grenade","shock_mine"},broker={"missile_launcher","tox_grenade"},cryptic={"arc_grenade"},dauntless={"holy_grenade"}}
local KILLS={brain_burst=true,assail=true,ogryn_grenade_friend_rock=true}
local function events(tracker,patch,mode,class)local e=tracker.data.class_events;e=e and e[patch];e=e and e[mode];e=e and e[class];return type(e)=="table"and e or {}end
local function run(s,key)local r=s.record_runs and s.record_runs[key];return r or nil end
-- a best on All Patches names the patch it was set in
function X.tag(v,p)return p and commas(v).." · "..K.patch_name(p)or commas(v)end
local function run_patch(tracker,id,s,key)
 local r=Overview.run_by_id(tracker,id);if r then return r.context and r.context.patch end
 return s and s.sources[key]and s.sources[key].patch
end
-- every patch's events in one: a best the highest any patch holds, with that patch, a total added up
local function merged(tracker,mode,class)
 local out={}
 for _,p in ipairs(K.patch_list(tracker))do for id,e in pairs(events(tracker,p,mode,class))do if type(e)=="table"then local o=out[id]or {at={}};out[id]=o
  for k,n in pairs(e)do if type(n)=="number"and not k:find("total",1,true)and n>(o[k]or 0)then o[k]=n;o.at[k]=p end end end end end
 for id,o in pairs(out)do
  local sums=K.sum_patches(tracker,"class",class,function(p)local e=events(tracker,p,mode,class)[id];if type(e)~="table"then return end
   local t={};for k,n in pairs(e)do if k:find("total",1,true)then t[k]=n end end;return t end)
  for k,n in pairs(sums)do o[k]=n end
 end
 return out
end
-- a nil patch is All Patches
function X.blitz(tracker,patch,mode,class)
 local list,ev={},patch and events(tracker,patch,mode,class)or merged(tracker,mode,class)
 -- a blitz record saved under a template not listed above still shows, after the listed ones
 local ids,seen,more={},{},{};for _,id in ipairs(X.blitz_ids[class]or {})do ids[#ids+1]=id;seen[id]=true end
 for _,row in pairs(tracker.data.rows or {})do local c=row.context or {};local w=c.weapon
  if not row.aggregate and c.class==class and type(w)=="string"and not seen[w]and (c.grenade==true or Blitz.context(c))then seen[w]=true;more[#more+1]=w end end
 table.sort(more);for _,id in ipairs(more)do ids[#ids+1]=id end
 for _,id in ipairs(ids)do
  local s=Nav.summary(tracker,{patch=patch,class=class,weapon=id,mode=mode});local hit=(s.best.explosive_hit or 0)>0 and s.best.explosive_hit or nil
  local e=KILLS[id]and type(ev[id])=="table"and ev[id]or nil;if e and (e.kills_game or 0)<=0 and (e.total_kills or 0)<=0 then e=nil end
  local r=hit and run(s,"explosive_hit")
  if hit or e then list[#list+1]={id=id,label=K.weapon(id),hit=hit,run=r,game=e and e.kills_game,total=e and e.total_kills,
   hit_at=hit and not patch and run_patch(tracker,r,s,"explosive_hit")or nil,game_at=e and e.at and e.at.kills_game}end
 end
 return list
end
function X.pbb(tracker,patch,mode)
 local all=Nav.summary(tracker,{patch=patch,class="ogryn",mode=mode});local n=all.best.pbb_ammo_mission or 0;local list,seen={}, {}
 local function at(s,r)return not patch and run_patch(tracker,r,s,"pbb_ammo_mission")or nil end
 for _,row in pairs(tracker.data.rows or {})do local c=row.context or {};local w=c.weapon
  if not row.aggregate and c.class=="ogryn"and (not patch or c.patch==patch)and (not mode or Private.mode(c)==mode)and w and not seen[w]and (row.best and row.best.pbb_ammo_mission or 0)>0 then seen[w]=true
   local s=Nav.summary(tracker,{patch=patch,class="ogryn",weapon=w,mode=mode});local r=run(s,"pbb_ammo_mission");list[#list+1]={id=w,label=K.weapon(w),value=s.best.pbb_ammo_mission,run=r,at=at(s,r)}end
 end
 table.sort(list,function(a,b)return a.label<b.label end)
 if n<=0 and #list==0 then return nil end
 local r=n>0 and run(all,"pbb_ammo_mission")or nil
 return {value=n>0 and n or nil,run=r,at=n>0 and at(all,r)or nil,list=list}
end
local prefix=Model.blo_prefix
X.prefix=prefix
-- shots fired with the melee talent's bonus up are kept apart as boosted, so the two are added; a streak runs on across both, as the melee
-- bucket keeps it where the talent is picked
local function blo_bucket(store,patch)
 local p=store and store.blo_global and store.blo_global[tostring(patch)];local a,b=p and p.base,p and p.boosted;if not b then return a end
 a=a or {};local counts={};for _,x in ipairs({a,b})do for n,v in pairs(x.prefix_counts or {})do counts[n]=(counts[n]or 0)+v end end
 return {best=math.max(a.best or 0,b.best or 0,p.melee and p.melee.best or 0),shots=(a.shots or 0)+(b.shots or 0),procs=(a.procs or 0)+(b.procs or 0),prefix_counts=counts}
end
-- every patch's bucket in one: the best streak with the patch it was set in, the counts added up
local function blo_merged(tracker,get)
 local m={best=0,shots=0,procs=0,prefix_counts={}};local any=false
 for _,p in ipairs(K.patch_list(tracker))do local b=get(p);if b then any=true;if (b.best or 0)>m.best then m.best=b.best;m.at=p end end end
 if not any then return nil end
 local sums=K.sum_patches(tracker,"class","ogryn",function(p)local b=get(p);if not b then return end
  local t={shots=b.shots,procs=b.procs};for n,v in pairs((prefix(b)))do t[n]=v end;return t end)
 for k,v in pairs(sums)do if k=="shots"or k=="procs"then m[k]=v else m.prefix_counts[k]=v end end
 return m
end
local function blo_rows(bucket)
 if not bucket then return nil end
 local rows={{"Best Burst Limiter Override Streak",bucket.at and X.tag(bucket.best or 0,bucket.at)or tostring(bucket.best or 0)}}
 local shots=bucket.shots or 0;if shots>0 then rows[#rows+1]={"Procs",commas(bucket.procs or 0).." / "..commas(shots).." Shots"}end
 local counts=prefix(bucket);local lengths={}
 for n,v in pairs(counts)do if v>0 then lengths[#lengths+1]=n end end;table.sort(lengths)
 for _,n in ipairs(lengths)do rows[#rows+1]={n..(n==1 and " Proc"or " Procs"),commas(counts[n])}end
 return rows
end
local function same(a,b)if #a~=#b then return false end;for i=1,#a do if a[i][1]~=b[i][1]or a[i][2]~=b[i][2]then return false end end;return true end
-- reads only: tracker:blo_buckets would create buckets and mark the tracker dirty
local function held(b)return b and ((b.shots or 0)>0 or (b.best or 0)>0 or (b.procs or 0)>0)end
function X.blo(tracker,patch)
 local cards={};local stores=tracker.data.blo_weapons or {}
 if patch then
  for id,store in pairs(stores[patch]or {})do local b=type(store)=="table"and blo_bucket(store,patch);if held(b)then cards[#cards+1]={label=K.weapon(id),rows=blo_rows(b)}end end
 else
  local ids={};for _,weapons in pairs(stores)do if type(weapons)=="table"then for id,store in pairs(weapons)do if type(store)=="table"then ids[id]=true end end end end
  for id in pairs(ids)do local b=blo_merged(tracker,function(p)return blo_bucket(stores[p]and stores[p][id],p)end)
   if held(b)then cards[#cards+1]={label=K.weapon(id),rows=blo_rows(b)}end end
 end
 table.sort(cards,function(a,b)return a.label<b.label end)
 local b=patch and blo_bucket(tracker.data,patch)or not patch and blo_merged(tracker,function(p)return blo_bucket(tracker.data,p)end)
 local all=held(b)and blo_rows(b)
 if all and not (#cards==1 and same(all,cards[1].rows))then table.insert(cards,1,{label="All Weapons",rows=all})end
 return #cards>0 and cards or nil
end
function X.crystalline(tracker,patch,mode)
 local r=(patch and events(tracker,patch,mode,"psyker")or merged(tracker,mode,"psyker")).crystalline_will;if type(r)~="table"then return nil end
 local rows={};local function add(label,k)local v=r[k];if type(v)=="number"then rows[#rows+1]={label,X.tag(v,r.at and r.at[k])}end end
 add("Highest Damage Per Detonation","damage_burst");add("Most Kills Per Detonation","kills_burst")
 add("Most Elite Kills Per Detonation","elite_burst");add("Most Special Kills Per Detonation","special_burst")
 add("Highest Damage In A Mission","damage_game");add("Most Kills In A Mission","kills_game")
 add("Most Elite Kills In A Mission","elite_game");add("Most Special Kills In A Mission","special_game")
 add("Total Kills","total_kills");add("Total Elite Kills","elite_total");add("Total Special Kills","special_total")
 return #rows>0 and rows or nil
end
-- everything the extra tabs need for one class in one scope; all is All Patches
function X.build(tracker,patch,mode,class,all)
 local x={}
 if all then patch=nil elseif not patch then return x end
 local b=X.blitz(tracker,patch,mode,class);if #b>0 then x.blitz=b end
 if class=="ogryn"then x.pbb=X.pbb(tracker,patch,mode);x.blo=X.blo(tracker,patch)end
 if class=="psyker"then x.cw=X.crystalline(tracker,patch,mode)end
 return x
end
return X
