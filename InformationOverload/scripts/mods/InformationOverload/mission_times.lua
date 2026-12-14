local F={}
function F.parse(text)
 if type(text)~="string"then return end
 local m,s=text:match("^%s*(%d+):(%d%d%.?%d*)%s*$")
 if not m or tonumber(s)>=60 then return end
 local n=tonumber(m)*60+tonumber(s);if n>0 and n<=86400 then return n end
end
function F.format(n)local ms=math.floor(math.max(0,n)*1000+.5);return string.format("%d:%02d.%03d",math.floor(ms/60000),math.floor(ms/1000)%60,ms%1000)end
function F.backend(run)
 local d=run.timing_diagnostics;local b=d and d.backend;local c=run.context or {}
 if not b or not c.mission_instance or b.session_id~=c.mission_instance then return end
 for _,field in ipairs({"game_mode_completion_time_seconds","play_time_seconds"})do local n=b[field]
  if type(n)=="number"and n==n and n>0 and n<=86400 then return {seconds=n,source="backend",field=field}end
 end
end
-- a match imported from Power DI keeps an estimate, worked out from where its data stops: always shown marked as one, and ranked, compared
-- and averaged as a clear time only while Imported Matches Count For Records is on
F.ESTIMATE="power_di_estimate"
local Imported
function F.estimates_count()
 if Imported==nil then local mod=type(get_mod)=="function"and get_mod("information_overload")or nil
  Imported=mod and type(mod.io_dofile)=="function"and mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/imported_records")or false end
 return Imported and Imported.on()or false
end
function F.estimate(run)
 local t=run.victory==true and run.completion_time
 if type(t)=="table"and t.source==F.ESTIMATE and type(t.seconds)=="number"and t.seconds>0 and t.seconds<=86400 then return t.seconds end
end
function F.estimate_text(n)local s=math.floor(n+.5);return string.format("~%d:%02d",math.floor(s/60),s%60)end
function F.completion(run)local t=run.completion_time;if type(t)=="table"and t.source==F.ESTIMATE and not (F.estimate(run)and F.estimates_count())then t=nil end;return F.backend(run)or t end
local function partial40(run)local c=run.context or {};return run.full==false and c.mode=="havoc"and tonumber(c.difficulty)==40 end
-- a backend time counts only for a run the clock or a typed time could count for, and neither counts for one Counting leaves out
function F.counts(run,t)
 if t.source=="backend"then return (run.full==true or partial40(run))and not run.stats_excluded end
 return run.full==true and t.source=="mission_clock"or t.source=="manual"and partial40(run)and not run.stats_excluded
  or run.full~=false and t.source==F.ESTIMATE and not run.stats_excluded and F.estimates_count()
end
-- of one map's clears, one the server timed ranks ahead of one the mission clock or a typed time gave, as their seconds cannot be compared
function F.faster(a,b)
 local x,y=a.completion_time,b.completion_time
 if (x.source=="backend")~=(y.source=="backend")then return x.source=="backend"end
 return x.seconds<y.seconds
end
local CAPTAIN_MAPS={km_station=true,km_enforcer=true}
function F.boss_death(run)
 local marks=run.completion_markers or {};local c=run.context or {};local at=run.started_at
 if c.mode=="havoc"and CAPTAIN_MAPS[c.mission_name]and type(at)=="string"and at:match("^%d%d%d%d%-%d%d%-%d%d")and at<"2026-11-04 10:19"then return nil end
 return marks.boss_death
end
function F.marker(run,n)return type(n)=="number"and math.max(0,n-(run.timing_origin or 0))or nil end
-- the marker a mission-clock clear is timed to on a basis: the boss's death, else the victory markers; matches saved before the victory
-- markers keep only the win condition the clock stopped on, which times the boss basis alone when it was the boss death
function F.clock_marker(run,basis)
 local marks=run.completion_markers or {}
 return basis=="boss"and F.boss_death(run)or marks.victory_request or marks.victory_transition or marks.win_condition~=marks.boss_death and marks.win_condition or nil
end
function F.clock_seconds(run,basis)return F.marker(run,F.clock_marker(run,basis))end
-- a run's clear time as every page compares and shows it: a mission-clock time re-timed on the basis, and dropped when no marker times it
function F.clear(run,basis)
 local t=F.completion(run)
 if t and t.source=="mission_clock"then local s=F.clock_seconds(run,basis);return s and {seconds=s,source="mission_clock"}or nil end
 return t
end
-- a won match's clear time on a basis as a number, nil for a loss or a mission clock with no marker for it
function F.clear_time(run,basis)
 local t=run.victory and F.clear(run,basis);return t and type(t.seconds)=="number"and t.seconds or nil
end
-- a match's length as the End Screen card measures it: a mission-clock time re-timed on the basis unless the match is a loss, nil with no
-- marker as its clear time is; any other time as saved, and fallback when it has none
function F.card_seconds(run,basis,fallback)
 local t=F.completion(run);if not t or type(t.seconds)~="number"then return fallback end
 if t.source=="mission_clock"and run.victory~=false then return F.clock_seconds(run,basis)end
 return t.seconds
end
-- the basis Boss/Map Timing picks, read from the mod given or the one loaded
function F.basis(mod)
 mod=mod or type(get_mod)=="function"and get_mod("information_overload")or nil
 local o=mod and type(mod.io_display_options)=="function"and mod.io_display_options()or {};return o.boss_map_timing and "boss"or "victory"
end
-- a map's zone: its id, or "unknown", and its name, nil when the game does not name it, with whether that name was cut from inside quotes
local okM,Missions,okZ,Zones
function F.zone(c)
 if okM==nil then okM,Missions=pcall(require,"scripts/settings/mission/mission_templates");okZ,Zones=pcall(require,"scripts/settings/zones/zones")end
 local mission=okM and type(Missions)=="table"and Missions[c.mission_name];local id=type(mission)=="table"and mission.zone_id or "unknown"
 local z=okZ and type(Zones)=="table"and Zones[id];local key=type(z)=="table"and z.name;if not key then return id end
 local ok,label=pcall(Localize,key);if not ok or type(label)~="string"or label==key or label:find("<unlocalized",1,true)then return id end
 local short=label:match('"([^"}]+)"')or label:match('“(.-)”');if short==""then short=nil end;return id,short or label,short~=nil
end
-- the mission's length on its clock: to the outro, the result, or the last clock seen on a match left part way, else the server's time
function F.elapsed(run)
 local origin,marks=run.timing_origin,run.completion_markers or {}
 local stop=marks.outro_start or marks.end_conditions or marks.result_notification or marks.left
 if type(origin)=="number"and type(stop)=="number"and stop>origin and stop-origin<=86400 then return stop-origin end
 local backend=F.backend(run)
 return backend and backend.seconds
end
local Private
local function counting(c)
 if Private==nil then local mod=type(get_mod)=="function"and get_mod("information_overload")or nil
  Private=mod and type(mod.io_dofile)=="function"and mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/private_games")or false end
 return Private and Private.mode(c)or c.mode
end
local Counting;local function counted(run,left_out)if not Counting then local P="InformationOverload/scripts/mods/InformationOverload/match_counting";local mod=type(get_mod)=="function"and get_mod("information_overload")or nil;Counting=mod and type(mod.io_dofile)=="function"and mod:io_dofile(P)or dofile(P..".lua")end;return Counting.counted(run,left_out)end
function F.dkey(c)local d=tostring(c.difficulty);if counting(c)=="private"then return tostring(c.mode)..":"..d end;return d end
function F.build(history,mode,basis,real)
 local out={};local totals={}
 for _,run in ipairs(history or {})do local c=run.context or {};local t=F.clear(run,basis)
  if t and t~=run.completion_time then run=setmetatable({completion_time=t},{__index=run})end
  if (real and c.mode or counting(c))==mode and run.victory==true and counted(run,true)and t and type(t.seconds)=="number"and t.seconds>0 and t.seconds<=86400 and F.counts(run,t)then
   local difficulty=real and tostring(c.difficulty)or F.dkey(c);local map=c.mission_name
   if map then
    totals[difficulty]=totals[difficulty]or {};out[difficulty]=out[difficulty]or {}
    local total=totals[difficulty][map]
    -- Backend durations and the old intro/outro-derived times use different origins.
    -- Prefer backend samples for this map; never mix their averages or bests.
    if not total or t.source=="backend"and total.source~="backend"then total={sum=0,count=0,source=t.source};totals[difficulty][map]=total;out[difficulty][map]=nil end
    if total.source~="backend"or t.source=="backend"then
     total.sum=total.sum+t.seconds;total.count=total.count+1;local old=out[difficulty][map]
     if not old or t.seconds<old.completion_time.seconds then out[difficulty][map]=run end
    end
   end
  end
 end
 for difficulty,maps in pairs(out)do for map,run in pairs(maps)do local total=totals[difficulty][map];maps[map]=setmetatable({average_time=total.sum/total.count,time_samples=total.count},{__index=run})end end
 return out
end
return F
