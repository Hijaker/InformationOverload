-- Information Overload: the bench's damage per second, read from a session's combat timeline. Shield hits are left out, as the timeline's own windows leave them.
-- It covers the melee slot: a hit counts when it is a melee blow, or the blast the melee weapon's powered blow sets off. Bleeds, burns, shots and grenades do not.
local mod=get_mod("information_overload")
local Timeline=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/combat_timeline")
local DPS=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/dps_counter")
local PartyWeapon=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/party_weapon")
local B={}
-- Kept on mod because io_dofile reruns this file for every page.
mod.io_bench_live=mod.io_bench_live or setmetatable({},{__mode="k"})
mod.io_bench_runs=mod.io_bench_runs or setmetatable({},{__mode="k"})
local shield=Timeline.shield
local function last(tl)local segs=tl and tl.segments;return segs and segs[#segs]end
-- a segment's hits, as the mission keeps them or as a saved match packs them
local function hits(s)return Timeline.events(s)or {}end
local keeps={}
-- which hits a session counts, by the template of the melee weapon its loadout names
function B.keep(run)
 local c=run and run.context or {};local L=c.operative_loadouts;local lo=L and (L[tostring(c.character)]or L[c.character_name]);local name=lo and lo.melee_template or ""
 if keeps[name]then return keeps[name]end
 local ok,all=pcall(require,"scripts/settings/equipment/weapon_templates/weapon_templates");local template=ok and type(all)=="table"and all[name]or nil
 keeps[name]=function(e,s)
  if shield(e)then return false end
  local kind=s.attack_types and s.attack_types[e[5]]
  return kind==nil or kind=="melee"or kind=="explosion"and template~=nil and s.profiles~=nil and PartyWeapon.matches(template,s.profiles[e[4]])
 end
 return keeps[name]
end
function B.has_events(tl,run)local keep=B.keep(run);for _,s in ipairs(tl and tl.segments or {})do for _,e in ipairs(hits(s))do if keep(e,s)then return true end end end;return false end
-- damage per second over the w seconds up to the last heartbeat, read back from the newest hit
function B.window(tl,w,run)
 local s=last(tl);if not s then return 0 end
 local ev,from,sum,keep=hits(s),s.last_ms-w*1000,0,B.keep(run)
 for i=#ev,1,-1 do local e=ev[i];if e[1]<=from then break end;if keep(e,s)then sum=sum+e[2]end end
 return sum/w
end
function B.last_hit(tl,run)
 local segs=tl and tl.segments or {};local seen,keep=0,B.keep(run)
 for si=#segs,1,-1 do local s=segs[si];local ev=hits(s)
  for i=#ev,1,-1 do local e=ev[i];if keep(e,s)then return e[2]end;seen=seen+1;if seen>=2000 then return nil end end
 end
end
-- the w second window's damage per second at each of the rising times, from hit lo on; a time outside the observed intervals breaks the run,
-- and so does a step into the next interval. point(t,dps) makes each point
local function slide(ev,iv,lo,times,w,point,keep,s)
 local wm,runs,cur,a,b,sum,k=w*1000,{},nil,lo,lo,0,1
 for _,t in ipairs(times)do
  while b<=#ev and ev[b][1]<=t do local e=ev[b];if keep(e,s)then sum=sum+e[2]end;b=b+1 end
  while a<b and ev[a][1]<=t-wm do local e=ev[a];if keep(e,s)then sum=sum-e[2]end;a=a+1 end
  while k<#iv and iv[k][2]<t do k=k+1 end
  if t>=iv[k][1]and t<=iv[k][2]then if not cur or cur.k~=k then cur={k=k};runs[#runs+1]=cur end;cur[#cur+1]=point(t,sum/w)else cur=nil end
 end
 return runs
end
-- the w second window every step over the last span seconds, one run per observed stretch, never before the segment began
function B.live(tl,span,w,step,run)
 local s=last(tl);if not s then return {}end
 local now,wm,sm=s.last_ms,w*1000,step*1000;local t0=now-span*1000
 local ev=hits(s);local lo=#ev+1
 while lo>1 and ev[lo-1][1]>t0-wm do lo=lo-1 end
 local times,t={},math.ceil(math.max(t0,s.start_ms)/sm)*sm
 while t<now do times[#times+1]=t;t=t+sm end;times[#times+1]=now
 return slide(ev,s.intervals or {{s.start_ms,now}},lo,times,w,function(at,v)return {at,v}end,B.keep(run),s),t0,now
end
-- one point a second over a 6 second window, the whole session from its first hit; a later segment follows on from the one before, and a gap in observation breaks the run
function B.series(tl,w,step,run)
 w,step=w or 6,step or 1;local wm,sm,runs,off,keep=w*1000,step*1000,{},0,B.keep(run)
 for _,s in ipairs(tl and tl.segments or {})do local ev={};for _,e in ipairs(hits(s))do if keep(e,s)then ev[#ev+1]=e end end
  if #ev>0 then local from,to=ev[1][1],math.min(s.last_ms,ev[#ev][1]+wm);local times={}
   for t=from+sm,to,sm do times[#times+1]=t end
   local base=off
   for _,run in ipairs(slide(ev,s.intervals or {{s.start_ms,s.last_ms}},1,times,w,function(t,v)return {base+(t-from)/1000,v}end,keep,s))do runs[#runs+1]=run end
   off=off+(to-from)/1000
  end
 end
 return runs,off
end
-- the shape for a saved row: the series averaged into n bins, scaled to its own peak
function B.spark(runs,n)
 local all={};for _,r in ipairs(runs)do for _,p in ipairs(r)do all[#all+1]=p[2]end end
 if #all<2 then return nil end
 local out,mx={},0
 for i=0,n-1 do local a=math.floor(i*#all/n)+1;local b=math.max(a,math.floor((i+1)*#all/n));local sum=0
  for j=a,b do sum=sum+all[j]end;out[i+1]=sum/(b-a+1);mx=math.max(mx,out[i+1])end
 for i,v in ipairs(out)do out[i]=mx>0 and v/mx or 0 end
 return out
end
-- count is the session's hits run through the live counter again, for While Hitting; a segment starts a burst of its own
local function digest(tl,run)
 local runs,dur=B.series(tl,nil,nil,run);local keep,count,top,off=B.keep(run),DPS.new(),nil,0
 for _,s in ipairs(tl.segments)do local ev=hits(s);local base=off-(ev[1]and ev[1][1]or 0)/1000
  for _,e in ipairs(ev)do if keep(e,s)then local t=base+e[1]/1000;DPS.hit(count,t,e[2]);off=t+count.timeout;if e[2]>(top or 0)then top=e[2]end end end end
 return {best=Timeline.best_window(tl,10,keep),runs=runs,dur=dur,spark=B.spark(runs,28),count=count,top=top}
end
-- the session under way, worked out again when a hit lands and each second of the 6 second fall-off after the last one
function B.live_digest(tl,run)
 local s=last(tl);if not s then return nil end
 local c=mod.io_bench_live[tl];local ev=hits(s);local n=#ev
 local tail=n==0 and 0 or s.last_ms>=ev[n][1]+6000 and -1 or math.floor((s.last_ms-ev[1][1])/1000)
 if not c or c.segs~=#tl.segments or c.n~=n or c.tail~=tail then local ok,made=pcall(digest,tl,run)
  if not ok then mod:error("I/O bench: %s",tostring(made));made={broken=true}end;c=made;c.segs=#tl.segments;c.n=n;c.tail=tail;mod.io_bench_live[tl]=c end
 return not c.broken and c or nil
end
-- a saved session decodes its file once; one that cannot be read keeps the dash
function B.read(run)
 local c=mod.io_bench_runs[run];if c then return c end
 local ok,made=pcall(function()local tl=run.combat_timeline;return tl and B.has_events(tl,run)and digest(tl,run)or {none=true}end)
 if not ok then mod:error("I/O bench: %s",tostring(made));made={none=true}end
 mod.io_bench_runs[run]=made;return made
end
function B.cached(run)local c=mod.io_bench_runs[run];return c and not c.none and c or nil end
-- reads at most one saved session a draw, and asks for another draw while any wait
function B.warm(view,runs)
 local left=1
 for _,run in ipairs(runs)do if not mod.io_bench_runs[run]then if left==0 then view.io_dirty=true;return end;left=0;B.read(run)end end
end
return B
