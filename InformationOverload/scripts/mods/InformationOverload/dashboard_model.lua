-- Presentation model shared by the dashboard and isolated tests.
local Model = {}
local Private=(function()local P="InformationOverload/scripts/mods/InformationOverload/private_games";local mod=get_mod and get_mod("information_overload");if mod and mod.io_dofile then return mod:io_dofile(P)end;return dofile(P..".lua")end)()
local Patch=(function()local P="InformationOverload/scripts/mods/InformationOverload/game_patch";local mod=get_mod and get_mod("information_overload");if mod and mod.io_dofile then return mod:io_dofile(P)end;return dofile(P..".lua")end)()
-- the record rows of a scope; every takes every patch's, and the records then name the patch each was set in
function Model.record_rows(tracker,s,class,every)
 local out={every=every or nil};for _,row in pairs(tracker.data.rows or {})do local c=row.context
  if Private.mode(c)==s.mode and (every or not s.patch or c.patch==s.patch)and (not class or c.class==class)then out[#out+1]=row end end
 return out
end
-- the patch of the match that set a record: a carried copy of a row names the new patch, but its match was played on the old one
function Model.run_patch(tracker,rows,id)
 if id==nil then return end;local by=rows.by_run
 if not by then by={};rows.by_run=by;for _,r in ipairs(tracker.data.run_history or {})do if r.id~=nil then by[r.id]=r end end end
 local r=by[id];return r and r.context and r.context.patch
end
-- the biggest hit of a kind over record rows, with what set it and its match; an explosion is the larger of the blast and the server's
-- single-target report of one
function Model.best(tracker,rows,key,armour,pick)
 local v,src,run,named,metric,patch
 local metrics=key=="explosive_hit"and {key,"explosive_single_hit"}or {key}
 -- a tie goes to the row that names its weapon over one from a match that never saved it, then to the older patch
 for _,row in ipairs(rows)do if not row.aggregate and (key~="single_hit"or not tracker:is_class_grenade(row.context))and (not pick or pick(row))then
  local bucket=armour and row.armour_best and row.armour_best[armour]
  for _,stat in ipairs(metrics)do
   local n=armour and bucket and bucket.best and bucket.best[stat]or not armour and row.best[stat]
   local r=n and not armour and row.best_runs and row.best_runs[stat]or nil;local p=n and (Model.run_patch(tracker,rows,r)or row.context.patch)
   if n and (n>(v or 0)or n==v and (row.context.weapon and not named or (row.context.weapon~=nil)==(named~=nil)and Patch.older(p,patch)))then v=n;named=row.context.weapon;src=armour and bucket.sources and bucket.sources[stat]or row.best_weapons and row.best_weapons[stat]or row.context;run=r;metric=stat;patch=p end
  end
 end end
 if v then return {v=v,src=src or {},run=run,metric=metric,patch=patch}end
end
local function blo_prefix(bucket)
 local counts={};local censored=0
 for n,value in pairs(bucket.prefix_counts or {})do counts[tonumber(n)]=value end
 for _,value in pairs(bucket.censored or {})do censored=censored+value end
 local trials=bucket.chain_trials or math.max(0,(bucket.shots or 0)-(bucket.procs or 0))+censored
 local chance=(bucket.chance_shots or 0)>0 and bucket.chance_sum/bucket.chance_shots or nil
 return counts,trials,chance
end
Model.blo_prefix=blo_prefix

return Model
