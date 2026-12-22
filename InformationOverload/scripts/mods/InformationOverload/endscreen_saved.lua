-- Information Overload: a saved match's End Screen card, for the End Screen tab on its match page. Built as the end screen builds it, from the
-- match file, its averages and records set against only the matches before it, and with no portrait, which only the end screen itself holds.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local X={}
-- one card a match, kept while the match is, and made again when the history or the timing option changes
local made=setmetatable({},{__mode="k"})
local function dofile(name)return mod:io_dofile(base..name)end
local Used,Card
-- the tracker as it stood when the match ended: its history up to and including the match, the rest of it as it is; the history is in
-- play order, where an imported match's id is not, so a match not in it keeps the whole history
local function before(tracker,run)
 local h=tracker.data.run_history or {};local at;for i,r in ipairs(h)do if r==run or r.id==run.id then at=i;break end end
 if not at then return tracker end
 local list={};for i=1,at do list[i]=h[i]end
 return setmetatable({data=setmetatable({run_history=list},{__index=tracker.data})},{__index=tracker})
end
function X.model(tracker,run)
 local o=mod.io_display_options and mod.io_display_options()or {};local basis=o.boss_map_timing and "boss"or "victory"
 local data=tracker.data or {}
 local key=table.concat({basis,tostring(data.run_sequence),tostring(data.history_policy_revision),tostring(data.friend_tracking_revision),tostring(data),tostring(mod.io_times_revision)},"|")
 local hit=made[run];if hit and hit.key==key then return hit.M end
 if not Used then Used={Debrief=dofile("endscreen_debrief"),S=dofile("scoreboard"),Team=dofile("team_damage"),Times=dofile("mission_times"),Model=dofile("endscreen_card_model")}end
 local Debrief,S,Team,Times,Model=Used.Debrief,Used.S,Used.Team,Used.Times,Used.Model
 -- a mission-clock win timed on the basis Settings has, as the Overview's Clear Time is
 local secs=Times.card_seconds(run,basis);local t=Times.completion(run);local backend=t~=nil and t.source=="backend"
 local past=before(tracker,run)
 local D=Debrief.model(past,run,run,basis)
 local team,party=Team.from_run(run),run.party_records
 local counts=type(tracker.incident_counts)=="function"and tracker.incident_counts(run)or {}
 local sb=S.model({m=run,tracker=past,team=team,party=party,basis=basis,cache={},final=true,exclude=run.id,backend=backend,saved=true},S.deps(mod,function()return counts end))
 local M=Model.model(past,{m=run},run,D,sb and sb.squad or {},team,party,secs or Times.card_length(run),counts,secs==nil)
 M.no_portrait=true
 made[run]={key=key,M=M};return M
end
-- Boss Damage's average reads one match file a call, so the page asks to be drawn again while this gives false
function X.boss_step(M)return (Used.Model.boss_average(M,1))end
function X.icons_redraw(view)Used.Model.icons_redraw(view)end
-- the card laid out for the operative picked, Minute By Minute and the average it is set against as Settings has them; and its ground and edge without the end screen's bar words
function X.layout(M,sel,measure)
 Card=Card or dofile("endscreen_card")
 local E=Card
 local v=mod.get and mod:get("endscreen_mission_clock")
 local lay=E.layout(M,{sh=1080,clock=v~=false,sel=sel,measure=measure,squad=mod.get and mod:get("endscreen_squad_average")==true})
 local ground={};for _,op in ipairs(E.frame({sh=1080,measure=measure,link=false}).ops)do if op.t~="t"then ground[#ground+1]=op end end
 return lay,ground
end
return X
