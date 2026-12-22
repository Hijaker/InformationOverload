-- Read-only release-facing projection. Saved Match History remains authoritative.
-- version 2: a saved match's party records and combat timeline keep what its pages read (docs/IO-API.md)
-- version 3: no experimental, availability.experimental or haymaker; a DOPAMINE import's kill_categories has horde alone
local F={version=3}
local function copy(v)if type(v)~='table'then return v end;local mt=getmetatable(v);if mt and mt.io_materialize then v=mt.io_materialize(v)end;local o={};for k,x in pairs(v)do o[k]=copy(x)end;return o end
local fields={'id','context','victory','full','run_kind','started_at','started_unix','imported','completion_time','completion_markers','timing_origin','segments','resumed','records','damage','team_damage','party_records','enemy_kill_counts','boss_kills','boss_operatives','incidents','friendly_fire_pairs','pickup_pairs','team_psykers','field_improvisation','hyper_critical','class_events','clutches','operative_clutches','kill_categories','support','all_departures','departure_events','combat_timeline','measurements'}
-- a saved match's packed parts are read back by the modules that pack them, its timeline's hits, its kills by enemy and its squad's minutes;
-- F.events, F.kills and F.minutes, when set, stand in for them
-- F.incidents, when set, counts a match's incidents as the pages do, a down that ended in death being that death alone
local found
local function readers()
 if F.events or F.kills or F.minutes then return F end
 if found==nil then found=false;local mod=type(get_mod)=='function'and get_mod('information_overload')
  if mod and mod.io_dofile then local ok,t,p,d=pcall(function()return mod:io_dofile('InformationOverload/scripts/mods/InformationOverload/combat_timeline'),mod:io_dofile('InformationOverload/scripts/mods/InformationOverload/party_records'),mod:io_dofile('InformationOverload/scripts/mods/InformationOverload/team_damage')end)
   if ok and t and p and d then found={events=t.events,kills=p.kills,minutes=d.minutes}end end end
 return found or {}
end
function F.accepted(run)return type(run.victory)=='boolean'and not run.data_only and not run.discarded and not run.hidden_contributions and not run.stats_excluded and not run.part_lost end
function F.build(runs,filters)
 local out={contract_version=F.version,filters=copy(filters or {}),matches={},excluded=0,deferred={'allied_peril_validation','general_modifier_snapshots','universal_projectile_linkage','talent_blessing_calculations','ehp'}}
 for _,run in ipairs(runs or {})do
  if F.accepted(run)then
   -- a saved match's line holds only your own build; the whole match, the squad's builds included, is in its file
   local mt=getmetatable(run);if mt and mt.io_materialize then run=mt.io_materialize(run)end
   local row={};for _,k in ipairs(fields)do row[k]=copy(run[k])end
   if F.incidents and type(row.incidents)=='table'then row.incidents=F.incidents(run)end
   -- a saved match's packed parts are handed out read back, as the mission kept them
   local u=readers()
   local tl=row.combat_timeline;if u.events and type(tl)=='table'then for _,s in ipairs(type(tl.segments)=='table'and tl.segments or {})do if type(s)=='table'and s.hits then s.events=u.events(s);s.hits=nil end end end
   local td=row.team_damage;if u.minutes and type(td)=='table'and type(td.minutes)=='table'then td.minutes=u.minutes(td,row.timing_origin)end
   local kc=row.enemy_kill_counts;if u.kills and type(kc)=='table'then for _,p in pairs(type(kc.members)=='table'and kc.members or {})do if type(p)=='table'and (p.rows or p.by_enemy)then p.enemy_kills=u.kills(p,kc);p.rows,p.by_enemy=nil,nil end end;kc.enemies=nil end
   row.availability={combat_timeline=run.combat_timeline~=nil,team_damage=run.team_damage~=nil,party_records=run.party_records~=nil,measurements=run.measurements~=nil}
   out.matches[#out.matches+1]=row
  else out.excluded=out.excluded+1 end
 end
 return out
end
return F
