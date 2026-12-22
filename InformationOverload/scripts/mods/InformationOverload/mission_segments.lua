-- Combine separately saved, non-overlapping observations of one mission.
local M={}
local function copy(v)if type(v)~="table"then return v end;local mt=getmetatable(v);if mt and mt.io_materialize then v=mt.io_materialize(v)end;local out={};for k,x in pairs(v)do out[k]=copy(x)end;return out end
local function same(a,b)
 local x,y=a.context or {},b.context or {}
 return x.mission_instance and x.mission_instance~=""and x.mission_instance==y.mission_instance and x.character==y.character and x.class==y.class and x.patch==y.patch
end
local function counts(a,b)
 local out=copy(a or {});for k,v in pairs(b or {})do
  if type(v)=="table"then out[k]=counts(type(out[k])=="table"and out[k]or {},v)
  elseif type(v)=="number"and (k=="tick_low"or k=="tick_high")then out[k]=type(out[k])=="number"and (k=="tick_low"and math.min or math.max)(out[k],v)or v
  elseif type(v)=="number"then if k=="version"then out[k]=math.max(type(out[k])=="number"and out[k]or 0,v)else out[k]=(type(out[k])=="number"and out[k]or 0)+v end
  else out[k]=v end
 end;return out
end
local function append(a,b)local out=copy(a or {});for _,v in ipairs(b or {})do out[#out+1]=copy(v)end;return out end
-- talent rows add their counts but keep their constants, the later part's when both have one; the run's own state is the later part's
local row_constants={"stack_level","baseline","gain_share"}
-- a stack ceiling and the longest unbroken times are the larger part's; time at a lower ceiling is none at the higher one
local function longest(out,a,b)
 local x,y=tonumber(a.max_stacks),tonumber(b.max_stacks)
 local function top(p,q)if p and q then return math.max(p,q)end;return p or q end
 local at_a,at_b=a.longest_max,b.longest_max;if x and y and x<y then at_a=nil elseif x and y and y<x then at_b=nil end
 out.max_stacks,out.longest_zero,out.longest_max=top(x,y),top(a.longest_zero,b.longest_zero),top(at_a,at_b)
end
local function attribution(a,b)
 local out=copy(a or {});for k,v in pairs(b or {})do out[k]=copy(v)end
 out.version=math.max(tonumber(a and a.version)or 0,tonumber(b and b.version)or 0)
 -- assists had no writer; an old save's empty list is dropped
 out.exclusions=counts(a and a.exclusions,b and b.exclusions);out.assists=nil
 local rows=copy(a and a.counts or {})
 for k,r in pairs(b and b.counts or {})do local x=rows[k]
  if type(x)~="table"or type(r)~="table"then rows[k]=copy(r)
  else rows[k]=counts(x,r);for _,c in ipairs(row_constants)do if r[c]~=nil then rows[k][c]=r[c]else rows[k][c]=x[c]end end;longest(rows[k],x,r)end
 end
 out.counts=rows;return out
end
-- the squad's Peril detonations add up, and a Psyker seen or detonating in either part was; who is there now is the later part's
local function psykers(a,b)
 if not a or not b then return copy(b or a)end
 local out=copy(b);out.seen=a.seen or b.seen;out.detonated=a.detonated or b.detonated;if out.present==nil then out.present=a.present end
 if a.members or b.members then out.members=counts(a.members,b.members)end;return out
end
-- a Psyker back with Crystalline Will leaves the squad's Peril count, as in a mission come straight back into
local function crystalline(p,last)
 local mt=getmetatable(last);local builds=mt and mt.io_loadouts and mt.io_loadouts(last)or last.context and last.context.operative_loadouts
 local dropped=false
 for id in pairs(p.members or {})do local build=type(builds)=="table"and builds[id]
  for _,t in ipairs(type(build)=="table"and type(build.talents)=="table"and build.talents or {})do if type(t)=="table"and t.id=="psyker_alternative_peril_explosion"then p.members[id]=nil;dropped=true;break end end end
 if dropped then p.detonated=false;for _,n in pairs(p.members)do if n>0 then p.detonated=true end end end
 return p
end
-- a run of kills goes on across the rejoin, so the later part's first stretch joins the earlier part's last; a down before the leave had closed that
local function kill_segments(a,b)
 local out=copy(a or {});local from=1
 if #out>0 and b and b[1]then out[#out]=counts(out[#out],b[1]);from=2 end
 for i=from,#(b or {})do out[#out+1]=copy(b[i])end;return out
end
-- both parts' bests. Point-Blank Barrage's ammo is a mission's total, so a weapon's adds up, and the largest is given back; the joined match counts its own players who left
local function bests(a,b)
 local out,ammo,top={},{},nil
 for _,list in ipairs({a or {},b or {}})do local part={}
  for _,e in ipairs(list)do
   if e.name=="pbb_ammo_mission"then local c=e.context or {};local id=tostring(c.category).."|"..tostring(c.explosive and true or false).."|"..tostring(c.weapon)
    if not part[id]or e.value>part[id].value then part[id]=e end
   elseif e.name~="players_left_mission"then out[#out+1]=copy(e)end
  end
  for id,e in pairs(part)do local r=ammo[id];if r then r.value=r.value+e.value else r=copy(e);ammo[id]=r;out[#out+1]=r end;top=math.max(top or 0,r.value)end
 end
 return out,top
end
-- a leave in the first part by someone the later part saw ended in a return, first seen there as the later part began
local function returned(lists,roster)
 local back={};for id,row in pairs(roster or {})do if type(row)=="table"then local t=type(row.there)=="table"and row.there[1];local key=tostring(row.account_id or id)
  if back[key]==nil or t and (not back[key]or t<back[key])then back[key]=t or false end end end
 for _,l in ipairs(lists)do for i=1,l.n do local e=l.list[i];local at=back[tostring(e.player)]
  if not e.returned and (at~=nil or e.personal)then e.returned=true;if l.timed and at then e.returned_mission_at=at/1000 end end end end
end
-- whether a part kept the leaves its figures were judged from; one from an older build may hold only the figures
local function has_leaves(p)return (p.all_departures~=nil or (p.players_left or 0)==0)and (p.departure_events~=nil or next(p.leave_abuse or {})==nil and next(p.failed_leave_abuse or {})==nil)end
local function maximum(a,b)local out=copy(a or {});for k,v in pairs(b or {})do if type(v)=="number"then out[k]=math.max(type(out[k])=="number"and out[k]or 0,v)else out[k]=copy(v)end end;return out end
function M.merge(first,last)
 assert(same(first,last),"Mission identity mismatch")
 local out=copy(last);out.started_at=first.started_at or last.started_at;if first.started_at then out.started_unix=first.started_unix end;out.part_lost=first.part_lost or last.part_lost;out.resumed=true;out.interrupted=last.interrupted or nil;out.data_only=nil;out.full=false;out.run_kind=last.interrupted and "early_leave"or "rejoined";out.segments=(first.segments or 1)+(last.segments or 1)
 -- the rejoined part saw no start, and the mission's clock runs on across the rejoin, so it keeps the first part's 0:00
 if out.timing_origin==nil and type(first.timing_origin)=="number"then out.timing_origin=first.timing_origin end
 out.timing_diagnostics=copy(last.timing_diagnostics or first.timing_diagnostics)
 if out.timing_diagnostics and not out.timing_diagnostics.backend and first.timing_diagnostics then out.timing_diagnostics.backend=copy(first.timing_diagnostics.backend)end
 -- a marker either part saw keeps its first time on that clock, so a boss killed before the leave keeps its Final Boss Death
 local marks=copy(first.completion_markers or {})
 for k,v in pairs(last.completion_markers or {})do
  if type(v)~="number"then if marks[k]==nil then marks[k]=v end
  elseif type(marks[k])~="number"or v<marks[k]then marks[k]=v;marks[k.."_basis"]=last.completion_markers[k.."_basis"]end
 end
 -- the last clock seen is the later part's, and none once that part finished
 marks.left=(last.completion_markers or {}).left
 out.completion_markers=next(marks)and marks or nil
 if M.timeline_merge then out.combat_timeline=copy(M.timeline_merge(first.combat_timeline,last.combat_timeline))end
 if first.attribution or last.attribution then out.attribution=attribution(first.attribution,last.attribution)end
 if M.measurements_merge then out.measurements=M.measurements_merge(first.measurements,last.measurements)end
 if M.trial_merge and (first.trial or last.trial)then out.trial=M.trial_merge(copy(first.trial or {}),copy(last.trial))end
 out.merged_segment_ids=append(first.merged_segment_ids or {first.id},last.merged_segment_ids or {last.id})
 -- a part from before each enemy of an attack was told apart leaves the joined match to be looked at (single_hits.lua)
 if not (first.context and first.context.single_hits_v1)then out.context.single_hits_v1=nil end
 if (first.context and first.context.detail_capture or {}).friendly_fire_sources~=1 or (last.context and last.context.detail_capture or {}).friendly_fire_sources~=1 then
  if out.context.detail_capture then out.context.detail_capture.friendly_fire_sources=nil end
 end
 if first.team_psykers or last.team_psykers then out.team_psykers=crystalline(psykers(first.team_psykers,last.team_psykers),last)end
 if first.collector_faults or last.collector_faults then local faults=counts(first.collector_faults,last.collector_faults);out.collector_faults=next(faults)and faults or nil end
 -- a bot's clutches count in a mission won, so one left keeps them for the part that wins
 local bots=(last.victory or last.interrupted)and counts(first.clutches_by_bot,last.clutches_by_bot)or {};out.clutches_by_bot=next(bots)and bots or nil
 for _,field in ipairs({"damage","incidents","friendly_fire_pairs","pickup_pairs","pickup_states","hyper_critical","class_events","boss_kills","boss_operatives","enemy_lethality","operative_clutches","clutches","field_improvisation","leave_abuse","failed_leave_abuse"})do if first[field]or last[field]then out[field]=counts(first[field],last[field])end end
 -- the order teammates reached their counts in runs on across the rejoin rather than being added up
 local function reached(a,b,people)
  local top=0;for _,p in pairs(a or {})do if type(p)=="table"and type(p.reached)=="table"then for _,v in pairs(p.reached)do if type(v)=="number"and v>top then top=v end end end end
  for id,p in pairs(people or {})do local x,y=a and a[id],b and b[id];x=type(x)=="table"and x.reached;y=type(y)=="table"and y.reached
   if type(p)=="table"and (x or y)then local at={};for k,v in pairs(x or {})do at[k]=v end;for k,v in pairs(y or {})do at[k]=top+v end;p.reached=at end
  end
 end
 reached(first.incidents and first.incidents.members,last.incidents and last.incidents.members,out.incidents and out.incidents.members)
 reached(first.boss_operatives,last.boss_operatives,out.boss_operatives)
 for id,e in pairs(out.class_events or {})do local a,b=first.class_events and first.class_events[id],last.class_events and last.class_events[id];e.bursts=append(a and a.bursts,b and b.bursts)end
 if out.damage then out.damage.dot_version=math.max(first.damage and first.damage.dot_version or 0,last.damage and last.damage.dot_version or 0)end
 if (first.enemy_kill_counts or last.enemy_kill_counts)and M.party_merge then out.enemy_kill_counts=M.party_merge(first.enemy_kill_counts,last.enemy_kill_counts)end
 if (first.party_records or last.party_records)and M.party_merge then out.party_records=M.party_merge(first.party_records,last.party_records)end
 if first.team_damage or last.team_damage then
  out.team_damage=copy(last.team_damage or first.team_damage);out.team_damage.members=counts(first.team_damage and first.team_damage.members,last.team_damage and last.team_damage.members)
  -- weakspots and crits are whole only when each part that dealt damage counted them
  out.team_damage.hit_counts=(not first.team_damage or first.team_damage.hit_counts)and (not last.team_damage or last.team_damage.hit_counts)or nil
  out.team_damage.kinds=(not first.team_damage or first.team_damage.kinds)and (not last.team_damage or last.team_damage.kinds)or nil
  -- the mission clock's minutes are joined by team_damage.lua, and left out without it
  out.team_damage.minutes=M.minutes_merge and M.minutes_merge(first.team_damage,last.team_damage)or nil
 end
 for _,field in ipairs({"barrel_pops","lethality_events","departure_events","all_departures"})do if first[field]or last[field]then
  local a,b=first[field],last[field];if field=="barrel_pops"and M.barrel_events then a,b=M.barrel_events(a),M.barrel_events(b)end;out[field]=append(a,b)
 end end
 -- The player's own leave in the first part ends in this rejoin, so it is not a departure.
 local own=0;for i=1,#(first.all_departures or {})do local e=out.all_departures[i];if e.personal and not e.returned then own=1 end end
 out.kill_categories=counts(first.kill_categories,last.kill_categories);out.support=(first.support or last.support)and counts(first.support,last.support)or nil
 -- health lost is whole only when every part with the player's figures recorded it
 for _,part in ipairs({first,last})do for id,r in pairs(part.support or {})do if not r.hp_lost then out.support[id].hp_lost=nil end end end
 out.kills=(first.kills or 0)+(last.kills or 0);out.players_left=math.max(0,(first.players_left or 0)-own)+(last.players_left or 0)
 out.failed=copy(first.failed or {});for k,v in pairs(last.failed or {})do if v then out.failed[k]=v end end;out.exploded=first.exploded or last.exploded
 -- An interrupted active clutch is not a verified successful episode.
 local function closed(clutch)if clutch then clutch.active=nil;clutch.active_kind=nil;clutch.standing=false;clutch.seen=last.victory and (clutch.episodes or 0)>0 or false end end
 closed(out.clutches);for _,p in pairs(out.operative_clutches or {})do closed(p.clutches)end
 out.records=maximum(first.records,last.records)
 -- Per-mission incident totals are not maxima; the merged incidents hold them.
 for k in pairs(out.records)do if type(k)=="string"and k:find("_mission$")and (k:find("^personal_")or k:find("^team_")or k:find("^teammate_")or k=="players_left_mission"or k=="mutant_charges_mission"or k=="clutch_episodes_mission")then out.records[k]=nil end end
 if first.records and first.records.pbb_ammo_mission or last.records and last.records.pbb_ammo_mission then out.records.pbb_ammo_mission=(first.records and first.records.pbb_ammo_mission or 0)+(last.records and last.records.pbb_ammo_mission or 0)end
 if first.contributions or last.contributions then
  -- a saved part may keep its record entries packed; they are read back before the two are joined
  local function part(c,field)if not c then return nil end;if M.entries and (field=="best"or field=="armour")then return M.entries(c,field)end;return c[field]end
  local best,ammo=bests(part(first.contributions,"best"),part(last.contributions,"best"))
  -- with a part whose weapons are not known the sum stays
  if ammo and first.contributions and last.contributions then out.records.pbb_ammo_mission=ammo end
  out.contributions={version=1,best=best,kill_segments=kill_segments(first.contributions and first.contributions.kill_segments,last.contributions and last.contributions.kill_segments)};for _,field in ipairs({"armour","blo_contexts","increments"})do out.contributions[field]=append(part(first.contributions,field),part(last.contributions,field))end
 end
 -- a saved part keeps the squad's builds in its file
 local function field_of(run,field)local mt=getmetatable(run);if field=="operative_loadouts"and mt and mt.io_loadouts then return mt.io_loadouts(run)end;return run.context and run.context[field]end
 for _,field in ipairs({"operative_roster","operative_identities","operative_loadouts","teammates"})do local values=copy(field_of(first,field)or {});for k,v in pairs(field_of(last,field)or {})do values[k]=copy(v)end;if next(values)then out.context[field]=values end end
 -- each operative's time in the match runs on from the first part's
 for id,row in pairs(out.context.operative_roster or {})do local a,b=(field_of(first,"operative_roster")or {})[id],(field_of(last,"operative_roster")or {})[id]
  if type(row)=="table"and type(a)=="table"and type(b)=="table"and type(a.there)=="table"then row.there=append(a.there,type(b.there)=="table"and b.there or {})end
 end
 returned({{list=out.all_departures,n=#(first.all_departures or {}),timed=true},{list=out.departure_events,n=#(first.departure_events or {})}},field_of(last,"operative_roster"))
 -- who left and who left to escape are judged again against the mission's own end
 if M.departures and has_leaves(first)and has_leaves(last)then local kept=out.clutches_by_bot;M.departures(out);out.clutches_by_bot=kept end
 if first.performance or last.performance then
  out.performance=counts(first.performance,last.performance)
  for k,v in pairs(out.performance)do if type(v)=="number"and (k:find("max",1,true)or k:find("peak",1,true))then out.performance[k]=math.max(first.performance and first.performance[k]or 0,last.performance and last.performance[k]or 0)end end
  out.performance.lua_heap_kb_start=first.performance and first.performance.lua_heap_kb_start or last.performance and last.performance.lua_heap_kb_start;out.performance.lua_heap_kb_last=last.performance and last.performance.lua_heap_kb_last or first.performance and first.performance.lua_heap_kb_last
 end
 -- the joined match is a saved match, kept as one is when it saves
 if M.trim then M.trim(out)end
 return out
end
function M.coalesce(data,pause)
 local history=data.run_history or {};local changed=0
 -- the places of the few matches left part way, the only ones another can join, so a long history is gone through once
 local parts={}
 for i=1,#history do if pause then pause()end;local first=history[i]
  if first.interrupted and not first.hidden_contributions and first.victory~=true then parts[#parts+1]=i end end
 for i=#history,(parts[1]or #history)+1,-1 do
  if pause then pause()end
  local last=history[i]
  if last and type(last.victory)=="boolean"and not last.data_only and not last.merged_segment_ids then
   for p=#parts,1,-1 do local j=parts[p];local first=j<i and history[j]
    if first and same(first,last)then
     last=M.merge(first,last);history[i]=last;table.remove(history,j);i=i-1;changed=changed+1
     table.remove(parts,p);for q=p,#parts do parts[q]=parts[q]-1 end
    end
   end
  end
 end
 return changed
end
return M
