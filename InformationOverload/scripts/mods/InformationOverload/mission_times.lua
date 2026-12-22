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
-- minutes and seconds, rounded down; a time below zero or none reads 0:00
function F.clock(s)s=math.max(0,math.floor(s or 0));return string.format("%d:%02d",math.floor(s/60),s%60)end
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
-- the seconds a match was watched for: its combat timeline's parts added up, each stopped at the mission's end, and never over secs, its
-- length; nil with no timeline to tell
-- the mission clock's ms a match's time there stops at: its end, or the last clock of one left
local function stop_ms(run,basis)
 local marks=run.completion_markers or {}
 local stop=run.victory~=false and F.clock_marker(run,basis)or marks.end_conditions or marks.result_notification or marks.left
 return type(stop)=="number"and stop*1000 or nil
end
function F.present(run,secs,basis)
 local tl=run.combat_timeline;local n=0
 local stop=stop_ms(run,basis)
 for _,s in ipairs(type(tl)=="table"and type(tl.segments)=="table"and tl.segments or {})do
  if type(s)=="table"and type(s.start_ms)=="number"and type(s.last_ms)=="number"then
   -- a rejoin that carried straight on is one part with a gap between its stretches; a part that kept no stretch is whole
   local kept,sum=0,0;for _,i in ipairs(type(s.intervals)=="table"and s.intervals or {})do if type(i)=="table"and type(i[1])=="number"and type(i[2])=="number"then
    kept=kept+i[2]-i[1];sum=sum+math.max(0,(stop and math.min(i[2],stop)or i[2])-i[1])end end
   n=n+(kept>0 and sum or math.max(0,(stop and math.min(s.last_ms,stop)or s.last_ms)-s.start_ms))/1000 end
 end
 if n<=0 then return nil end
 return type(secs)=="number"and secs>0 and math.min(n,secs)or n
end
-- what a match's figures a minute and shares of its time are over: its length when played from the start, else only the time it was
-- watched for, as a late join's or a rejoin's damage, kills and coherency are from that time alone
function F.rate_seconds(run,secs,basis)if run.full~=false then return secs end;return F.present(run,secs,basis)end
-- The roster keeps each operative's time in the match while the player was there to see it, as pairs of ms on the mission clock under
-- there (operative_roster.lua): the seconds of those, each stopped at the mission's end; nil for a row that kept none
local function there(row,stop)
 local list=type(row)=="table"and row.there;if type(list)~="table"then return nil end
 local n=0;for i=1,#list-1,2 do local a,b=list[i],list[i+1];if type(a)=="number"and type(b)=="number"then n=n+math.max(0,(stop and math.min(b,stop)or b)-a)/1000 end end
 return n
end
local function rows_of(run,id)
 local c=type(run.context)=="table"and run.context or {};local roster=type(c.operative_roster)=="table"and c.operative_roster or {}
 local mine;for _,r in pairs(roster)do if type(r)=="table"and r.personal==true then mine=r;break end end
 mine=mine or c.character~=nil and roster[tostring(c.character)]or nil
 return mine,id~=nil and (roster[id]or roster[tostring(id)]or roster[tonumber(id)or false])or nil
end
-- the player's own time there by the roster alone, which a saved match keeps in its line, so no match file is read for it
function F.roster_present(run,secs,basis)
 local n=there((rows_of(run)),stop_ms(run,basis));if not n or n<=0 then return nil end
 return type(secs)=="number"and secs>0 and math.min(n,secs)or n
end
-- What a teammate's figures a minute and shares of the match's time are over: the player's own time, less the part of it the teammate
-- was not there for. A match from before the roster kept times tells it only for one who was there from the player's start, by how
-- long each leave of theirs lasted; a late joiner's, or a leave with no time, is not known, and nil rather than the match's length.
-- One there for only part of it and under a minute has no time either: a figure a minute over a few seconds is no rate
F.RATE_FLOOR=60
function F.operative_seconds(run,id,secs,basis)
 local base=F.rate_seconds(run,secs,basis);local mine,row=rows_of(run,id)
 if not row or row==mine or row.personal==true then return base end
 if type(base)~="number"or base<=0 then return nil end
 local stop=stop_ms(run,basis);local own,theirs=there(mine,stop),there(row,stop)
 if own and own>0 and theirs then
  if theirs>=own then return base end
  local n=base*theirs/own;return n>=F.RATE_FLOOR and n or nil
 end
 if row.late_join then return nil end
 local away=0
 for _,e in ipairs(type(run.all_departures)=="table"and run.all_departures or {})do
  if type(e)=="table"and not e.personal and (e.character_id~=nil and tostring(e.character_id)==tostring(id)or e.character_id==nil and row.account_id~=nil and e.player==row.account_id)then
   local gap;if e.returned then gap=type(e.returned_at)=="number"and type(e.at)=="number"and e.returned_at-e.at or nil else gap=e.seconds_before_end end
   if type(gap)~="number"or gap<0 then return nil end
   away=away+gap
  end
 end
 if away<=0 then if row.left==true then return nil end;return base end
 return base-away>=F.RATE_FLOOR and base-away or nil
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
-- the length a saved card is drawn over when nothing times the match: a match lost or left, or one whose start was not seen, which has only
-- the clock it was on, from 0:00; nil for an import and for a full win, whose missing clear time stays missing
function F.card_length(run)
 if run.imported or run.victory==true and run.full~=false then return nil end
 local s=F.elapsed(run);if s then return s end
 local origin,marks=type(run.timing_origin)=="number"and run.timing_origin or 0,run.completion_markers or {}
 local stop=marks.outro_start or marks.end_conditions or marks.result_notification or marks.left
 if type(stop)~="number"then local tl=run.combat_timeline
  for _,p in ipairs(type(tl)=="table"and type(tl.segments)=="table"and tl.segments or {})do if type(p)=="table"and type(p.last_ms)=="number"then stop=math.max(type(stop)=="number"and stop or 0,p.last_ms/1000)end end
 end
 if type(stop)=="number"and stop>origin and stop-origin<=86400 then return stop-origin end
end
-- a Mortis Trial's server time starts at wave 1, but its minutes, downs and deaths are on the mission's own clock from 0:00: the length to draw those
-- over, never short of least, the last of them; nil for any other match, whose length is that clock's
function F.trial_length(run,least)
 local b=(run.context or {}).mode=="mortis"and F.backend(run);if not b or b.field~="game_mode_completion_time_seconds"then return nil end
 return math.max(F.elapsed(run)or 0,b.seconds,least or 0)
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
 for _,run in ipairs(history or {})do local c=run.context or {};local ok=(real and c.mode or counting(c))==mode and run.victory==true and counted(run,true);local t=ok and F.clear(run,basis)
  if t and t~=run.completion_time then run=setmetatable({completion_time=t},{__index=run})end
  if t and type(t.seconds)=="number"and t.seconds>0 and t.seconds<=86400 and F.counts(run,t)then
   local difficulty=real and tostring(c.difficulty)or F.dkey(c);local map=c.mission_name
   if map then
    totals[difficulty]=totals[difficulty]or {};out[difficulty]=out[difficulty]or {}
    local total=totals[difficulty][map]
    -- Backend durations and the old intro/outro-derived times use different origins.
    -- Prefer backend samples for this map; never mix their averages or bests.
    if not total or t.source=="backend"and total.source~="backend"then total={sum=0,count=0,source=t.source};totals[difficulty][map]=total;out[difficulty][map]=nil end
    if total.source~="backend"or t.source=="backend"then
     total.sum=total.sum+t.seconds;total.count=total.count+1;total.estimate=total.estimate or t.source==F.ESTIMATE;local old=out[difficulty][map]
     if not old or t.seconds<old.completion_time.seconds then out[difficulty][map]=run end
    end
   end
  end
 end
 for difficulty,maps in pairs(out)do for map,run in pairs(maps)do local total=totals[difficulty][map];maps[map]=setmetatable({average_time=total.sum/total.count,time_samples=total.count,average_estimate=total.estimate or nil},{__index=run})end end
 return out
end
return F
