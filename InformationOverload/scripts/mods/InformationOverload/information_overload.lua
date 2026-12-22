local mod = get_mod("information_overload")
-- chat lines go out under [I/O] rather than the mod id; io_notify slides a message in from the right, or goes to chat without the event manager
local echo=mod.echo;mod.echo=function(self,...)rawset(self,"get_name",function()return "I/O"end);local ok,e=pcall(echo,self,...);rawset(self,"get_name",nil);if not ok then error(e)end end
function mod.io_notify(text)local ev=Managers and Managers.event;if ev then ev:trigger("event_add_notification_message","default",text,nil,UISoundEvents and UISoundEvents.default_click)else mod:echo("%s",text)end end

mod.io_weapon_name = mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/weapon_names")
local Patch = mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/game_patch")
local Storage=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/data_storage")
local Records = mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/records")
Storage.run_damage_info=Records.run_damage_info
Storage.run_useful=Records.run_useful
Storage.line_parts=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/warm_parts").all
local storage=Storage.bind(mod,Patch)
local PartyRecords=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/party_records")
local MissionSegments=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/mission_segments")
MissionSegments.party_merge=PartyRecords.merge
MissionSegments.timeline_merge=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/combat_timeline").merge;MissionSegments.minutes_merge=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/team_damage").merge_minutes
MissionSegments.measurements_merge=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/mission_measurements").merge
MissionSegments.trial_merge=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/mortis_trials").merge;MissionSegments.departures=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/departure_tracking").finalize
local HistoryRecalculation=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/history_recalculation")
local Private=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/private_games")
Private.carry_over()
Records.capture_contributions=HistoryRecalculation.capture;Records.migrate_private=Private.migrate;Records.patch_carry=Patch.carry;Records.enemy_id=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/enemy_catalog").id
Records.departure_finalize=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/departure_tracking").finalize
-- what a saved match keeps, as it saves and when two saved parts of one mission are joined
local Saved=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/saved_match")(mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/combat_timeline"),PartyRecords,HistoryRecalculation,mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/team_damage"),mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/barrel_tracking"))
MissionSegments.entries=HistoryRecalculation.entries;MissionSegments.trim=Saved.trim;MissionSegments.barrel_events=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/barrel_tracking").events
-- a game file a patch has moved costs only what is read from it, told once, rather than the whole mod
local function game_file(path)
    local ok,file=pcall(require,path)
    if ok and type(file)=="table" then return file end
    mod:error("I/O: the game file %s did not load: %s",path,tostring(file));return {}
end
local Missions = game_file("scripts/settings/mission/mission_templates")
-- with the templates moved by a patch the game mode alone tells the hub and a mission, so matches are still recorded, on an unknown map
local HUB_ONLY,MISSION_ONLY={is_hub=true},{}
local MODES={hub=HUB_ONLY,prologue_hub=HUB_ONLY,coop=MISSION_ONLY,coop_complete_objective=MISSION_ONLY,havoc=MISSION_ONLY,expedition=MISSION_ONLY,survival=MISSION_ONLY}
local templates_missing=next(Missions)==nil
-- a reading of the game's a patch has renamed or broken is told once and reads as nothing, so the frame it is asked in goes on
local unread={}
local function ask(manager,reading)
    if not manager then return end
    local ok,v=pcall(manager[reading],manager);if ok then return v end
    if not unread[reading]then unread[reading]=true;mod:error("I/O could not read %s from the game: %s",reading,tostring(v))end
end
local function mission_template(name)
    if not templates_missing or not name then return name and Missions[name]end
    return MODES[ask(Managers.state and Managers.state.game_mode,"game_mode_name")or ""]
end
-- the game mode, from the mission's own template where the game cannot be asked
local function mode_name(manager,mission)
    local mode=ask(manager,"game_mode_name");if mode==nil and manager and unread.game_mode_name then mode=mission and mission.game_mode_name end;return mode
end
local SpecialRules = game_file("scripts/settings/ability/special_rules_settings").special_rules or {}
local function localized(key)
    if type(key)~="string" then return end
    local label=Localize(key)
    if type(label)=="string" and label~="" and label~=key and not label:find("<unlocalized",1,true) then return label end
end
Records.mission_display_name=function(id)
    local template=Missions[id]
    return template and localized(template.mission_name) or "Unknown Mission"
end
local RecoveryDelta=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/recovery_delta")
local saved = mod.io_data_get("lifetime_records_v1")
local recovery=mod.io_data_get("unfinished_run_v1")
local solo_recovered=mod.io_data_get("solo_unfinished_v1")
if type(solo_recovered)~="table" or not solo_recovered.context or not solo_recovered.context.solo then solo_recovered=nil end
-- a checkpoint that cannot be brought back is told once and let go, so it never stops I/O loading at each launch
-- a SoloPlay match begun while a co-op mission left part way waited started on records that hold that mission's progress, so they are brought
-- back from the SoloPlay match alone and the mission goes on waiting
local waiting=recovery and recovery.progress_delta and recovery.data_before and true or false
local on_solo=solo_recovered and type(solo_recovered.data_before)=="table"and (not waiting or (tonumber(solo_recovered.started_unix)or 0)>=(tonumber(recovery.started_unix)or math.huge))
if on_solo then
 -- a SoloPlay match's rows never reach disk in the mission, so it is finished on the records from before it and the changes its checkpoint kept
 local delta=solo_recovered.progress_delta;if type(delta)~="table"or delta.version~=1 then delta={version=1,set={},remove={}}end
 local disk=saved;local ok,applied=pcall(RecoveryDelta.apply,solo_recovered.data_before,delta,disk and disk.run_history)
 if not ok then solo_recovered=nil;on_solo=false;mod.io_data_set("solo_unfinished_v1",nil);mod:error("I/O could not bring back the SoloPlay match left part way, so it was let go: %s",tostring(applied))
 else saved=applied
  if disk then saved.run_sequence=math.max(tonumber(saved.run_sequence)or 0,tonumber(disk.run_sequence)or 0);saved.history_cache_rebuild_required=saved.history_cache_rebuild_required or disk.history_cache_rebuild_required end
 end
end
if waiting and not on_solo then
 local ok,applied=pcall(RecoveryDelta.apply,recovery.data_before,recovery.progress_delta,saved and saved.run_history)
 if ok then saved=applied;mod.io_data_set("lifetime_records_v1",saved)
 else recovery=nil;mod.io_data_set("unfinished_run_v1",nil);mod:error("I/O could not bring back the mission left part way, so it was let go: %s",tostring(applied))end
end
-- what a launch before could not read of the records goes back into them, and into those a mission left part way began on
if storage.bring_back and storage:bring_back("lifetime_records_v1",saved,recovery and recovery.data_before,solo_recovered and solo_recovered.data_before)then mod.io_data_set("lifetime_records_v1",saved)end
local normalized=Patch.normalize_saved(saved)
local previous
for _,run in ipairs(saved and saved.run_history or {}) do
    local p=Patch.normalize(run.context and run.context.patch);if p then previous=p end
end
if not previous then
    for _,row in pairs(saved and saved.rows or {}) do
        local p=Patch.normalize(row.context and row.context.patch)
        if p and (not previous or Patch.older(previous,p)) then previous=p end
    end
end
local game_patch, update_patch, patch_control=Patch.bind(mod,previous)
-- each match keeps the game version it was played on, so Split Patch Records knows a new patch's matches without a date
Records.game_version=function()return Patch.game_version(APPLICATION_SETTINGS and APPLICATION_SETTINGS.game_version)end
local tracker = Records.new(saved)
-- a match is cut and packed as it saves; the next part of its mission joins it packed
Records.trim_saved=Saved.trim
local history_policy=mod.io_data_get("history_policy_v1")or {late_join=true,rejoined=true,early_leave=true}
local saved_baseline=mod.io_data_get("history_baseline_v1")
local history_baseline=saved_baseline or HistoryRecalculation.baseline(tracker.data)
if storage.release_details then storage:release_details()end
-- The baseline is frozen; writing it back each launch would replace one that failed to read for good.
if not saved_baseline then mod.io_data_set("history_baseline_v1",history_baseline)end
-- One whose file this launch could not read loaded empty. Rebuild, Split, Delete, the imports, Reset and Restore all save a baseline made
-- from the one in memory, so they wait for a launch that reads it, as they do for the records' own; the words they give when held, else nil
mod.io_baseline_held=function()return storage.unread and (storage.unread.history_baseline_v1 or storage.unread.lifetime_records_v1)and "A saved file of your older records could not be read this launch, so this is held back. Restart the game and try again."or nil end
-- a Counting change whose records were not saved before a crash is counted again under the setting
if (tonumber(history_policy.revision)or 0)>(tracker.data.history_policy_revision or 0)then tracker.data.history_policy_revision=history_policy.revision;tracker.dirty=true end
local segment_checked_sequence
function mod.io_apply_patch(old,new,policy)
 storage:inherit(old,new,policy);Patch.carry(tracker.data,old,new,policy);tracker.data.history_patch_carries=tracker.data.history_patch_carries or {};table.insert(tracker.data.history_patch_carries,{old=old,new=new,policy=HistoryRecalculation.clone(policy),after_run=tracker.data.run_sequence or 0});tracker.dirty=true;mod.io_data_set("lifetime_records_v1",tracker.data);storage:flush()
end
local function migrate_controls(tracker)
if not tracker.data.control_tracking_v55 then
    for _,row in pairs(tracker.data.rows) do
        for _,id in ipairs({"unpounced_wins","unnetted_wins","uncharged_wins"}) do row.best[id]=nil;if row.best_runs then row.best_runs[id]=nil end;if row.best_weapons then row.best_weapons[id]=nil end end
        row.unpounced_current,row.unnetted_current,row.uncharged_current=0,0,0
    end
    tracker.data.mode_streaks={}
    for _,run in ipairs(tracker.data.run_history or {}) do if not run.data_only and not run.context.training_history_test and type(run.victory)=="boolean" then
        local record=tracker:mode_streak(run.context.patch,Private.mode(run.context));local c,b=record.current,record.best
        c.win=run.victory and (c.win or 0)+1 or 0;c.loss=not run.victory and (c.loss or 0)+1 or 0;b.win=math.max(b.win or 0,c.win);b.loss=math.max(b.loss or 0,c.loss)
    end end
    tracker.data.control_tracking_v55=true;tracker.dirty=true
end
end
migrate_controls(tracker)
local unfinished=mod.io_data_get("unfinished_run_v1")
if type(unfinished)=="table" and type(unfinished.data_before)=="table" then
    Patch.normalize_saved(unfinished.data_before)
    local before=Records.new(unfinished.data_before);migrate_controls(before)
    unfinished.data_before=before.data;mod.io_data_set("unfinished_run_v1",unfinished,false)
end
if solo_recovered and type(solo_recovered.data_before)=="table" then
    Patch.normalize_saved(solo_recovered.data_before)
    local before=Records.new(solo_recovered.data_before);migrate_controls(before);solo_recovered.data_before=before.data
end
tracker.dirty=tracker.dirty or normalized
local collectors
local Revision=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/cache_revision")
local Averages=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/history_averages")
local TeamDamage=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/team_damage")
local overview_cache=mod.io_data_get("history_overview_cache_v1")
local prepare_job
local cache_signature
-- a match number given again after the match that had it went belongs to another match, so a row kept for that number is used only while
-- it was made from the match file the number names now, and while it is kept as data only or not as it was: a private game an older build
-- kept as data only keeps its file once it counts, until it is saved again, and a row from before would count it as it was
local function row_token(run,ref)return ref.desc.file..(run.data_only and ":data_only"or "")end
-- a row made while its match is still saving is marked false, and takes the match's file once the save gives it one
local function file_tokens(c)
 local tokens,all=c.tokens,true;if not tokens then return true end
 for _,run in ipairs(tracker.data.run_history or {})do local id=tostring(run.id)
  if tokens[id]==false then local ref=storage.history_refs[run];if ref then tokens[id]=row_token(run,ref)else all=false end end end
 return all
end
-- checked once each time the history changes
local function fresh_rows()
 local c=overview_cache;if not (c and c.version==Averages.CACHE_VERSION and c.rows)then return nil end
 -- a match still saving has no file yet, so the check waits for it rather than pass its row
 local sig=cache_signature();if c.checked~=sig then local tokens=c.tokens or {};local all=true
  if not file_tokens(c)then all=false end
  for _,run in ipairs(tracker.data.run_history or {})do local id=tostring(run.id);local ref=storage.history_refs[run]
   if c.rows[id]~=nil and tokens[id]~=nil then if not ref then all=false elseif tokens[id]~=row_token(run,ref)then c.rows[id]=nil;if c.extremes then c.extremes[id]=nil end;c.dropped=true end end end
  if all then c.checked=sig end
 end
 return c.rows
end
mod.io_overview_cache=function()return fresh_rows()or prepare_job and prepare_job.out.rows or nil end
local revisions=Revision.new(mod.io_data_get("cache_revision_v1"),"0.5.32",tostring(APPLICATION_SETTINGS and APPLICATION_SETTINGS.game_version or game_patch()))
local function hub_ready()
 local manager=Managers.state and Managers.state.mission
 local name=ask(manager,"mission_name")
 local template=mission_template(name);return template and template.is_hub==true
end
-- where the player is, by the mission and game mode: "hub", "unknown" (a mission no template names), "prologue", "training" (the
-- Psykhanium) or "mission"; SoloPlay uses real mission names and Havoc data, so this comes before difficulty or Havoc metadata
local function classify()
    local state=Managers.state or {}
    local manager=state.mission;local name=ask(manager,"mission_name")
    local mission=mission_template(name)
    local mode=mode_name(state.game_mode,mission)
    if not name or mission and mission.is_hub or mode=="hub" or mode=="prologue_hub" then return "hub",manager end
    if not mission then return "unknown",manager end
    if name:find("prologue") then return "prologue",manager end
    if mode=="training_grounds" or mode=="shooting_range" or name:find("training") or name:find("shooting_range") then return "training",manager end
    return "mission",manager
end
function cache_signature()
 return tostring(tracker.data.run_sequence or 0)..":"..tostring(tracker.data.history_policy_revision or 0)
end
-- Only expose a complete projection for the currently committed history.
mod.io_extrema_cache=function()
 if overview_cache and overview_cache.version==Averages.CACHE_VERSION and overview_cache.signature==cache_signature()
  and not tracker.data.history_cache_rebuild_required then return overview_cache.extremes end
end
local function store_revision()mod.io_data_set("cache_revision_v1",revisions.state)end
local PsykSummary=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/psyk_summary")
local psyk=PsykSummary.keeper(storage)
mod.io_psyk_summary=function(data)return psyk.get(data or tracker.data)end
-- SoloPlay's matches from before they counted as private games, which Match History lists under Private and nothing counts, until they move
-- into the main history (the SoloPlay move below)
local solo_store=Records.new(mod.io_data_get("solo_records_v1"))
-- a SoloPlay match under way is held apart from the main one, as SoloPlay's session needs, and counts in the main history as a private game
local solo_tracker=Records.new();solo_tracker.data=nil;solo_tracker.dirty=false
setmetatable(solo_tracker,{new=Records.new,__index=function(_,k)if k=="data"then return tracker.data end;return Records[k]end,__newindex=function(t,k,v)if k=="data"then tracker.data=v else rawset(t,k,v)end end});HistoryRecalculation.waiting=function()if collectors then return collectors.partial_mission and collectors:partial_mission()end;return unfinished end
if solo_recovered then
    -- one that cannot be saved is told once and let go, and the statistics are counted again from the matches
    local ok,why=pcall(function()local marks=solo_recovered.completion_markers or {};local victory=marks.victory_request~=nil or marks.victory_transition~=nil;if not victory and not marks.defeat_request then solo_recovered.interrupted=true;solo_recovered.full=false else solo_recovered.ended_wall=solo_recovered.ended_wall or solo_recovered.outro_wall end;Records.adopt_update_keys(solo_recovered);solo_tracker.mission=solo_recovered;solo_tracker:finish_mission(true,victory,true)end)
    if not ok then solo_tracker.mission=nil;tracker.data.history_cache_rebuild_required=true;mod:error("I/O could not save the SoloPlay match left part way, so it was let go: %s",tostring(why))end
    solo_tracker.dirty=false;tracker.dirty=true
    mod.io_data_set("lifetime_records_v1",tracker.data,false);mod.io_data_set("solo_unfinished_v1",nil,false);if type(unfinished)=="table"and unfinished.counted_apart then mod.io_data_set("unfinished_run_v1",unfinished,false)end
end
local psykhanium_logs=Records.new(mod.io_data_get("psykhanium_logs_v1"))
-- Move earlier explicit training snapshots into the dedicated log history.
local old_history=tracker.data.run_history or {}
for i=#old_history,1,-1 do
    local run=old_history[i]
    if run.context and run.context.training_history_test then
        psykhanium_logs.data.run_sequence=(psykhanium_logs.data.run_sequence or 0)+1
        run.id=psykhanium_logs.data.run_sequence;run.context.psykhanium_log=true
        psykhanium_logs.data.run_history=psykhanium_logs.data.run_history or {}
        table.insert(psykhanium_logs.data.run_history,1,run);table.remove(old_history,i)
        tracker.dirty=true;psykhanium_logs.dirty=true
    end
end
-- SoloPlay matches an older build saved here as public Havoc, SoloPlay's session already gone as they began, become SoloPlay matches in place
local SoloPlayMatches=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/soloplay_matches")
do local ok,moved=pcall(SoloPlayMatches.repair,tracker.data,solo_store.data)
 if not ok then mod:error("I/O SoloPlay repair: %s",tostring(moved))
 elseif moved>0 then tracker.data.history_policy_revision=(tracker.data.history_policy_revision or 0)+1;tracker.data.history_cache_rebuild_required=true;tracker.dirty=true end
end
-- records an older build counted again, without the entries under their newer names, are counted again; a split's carry left after a match a Restore brought back goes before it first
if (tonumber(tracker.data.counted_entries)or 0)<HistoryRecalculation.COUNTED and mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/patch_split").settle(tracker.data)or HistoryRecalculation.recount_needed(tracker.data)then tracker.data.history_cache_rebuild_required=true;tracker.dirty=true end
local solo_active=false
mod.io_solo_history=function() return solo_store end
mod.io_solo_recorder=function() return solo_tracker end
mod.io_psykhanium_logs=function() return psykhanium_logs end
local psykhanium_session, psykhanium_manager
mod.io_psykhanium = function() return psykhanium_session end
local last_shot = setmetatable({}, {__mode = "k"})
local blo_chances = setmetatable({}, {__mode="k"})
local blo_boosted=setmetatable({},{__mode="k"})
mod.records = tracker -- Integration API for the next collectors; not a global.

-- a match's exclusion flag follows the policy and a save does not compare it, so it is set here rather than taken from the file
local function follow_policy(data,pause)for i,run in ipairs(data.run_history or {})do if pause and i%500==0 then pause()end;run.stats_excluded=not HistoryRecalculation.enabled(run,history_policy)or nil end end
-- private games an older build kept as data only count, once, before anything reads them
do local fresh=not tracker.data.private_mode_v1;if Private.migrate(tracker.data)>0 then tracker.data.history_cache_rebuild_required=true end;if fresh then tracker.dirty=true end end
-- Mortis Trials an older build saved under Non-Havoc, in either history, become Trials once, and the statistics count again
for _,store in ipairs({tracker,solo_store})do local fresh=type(store.data)=="table"and not store.data.mortis_mode_v1
 local ok,moved=pcall(mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/mortis_trials").repair,store.data)
 if not ok then mod:error("I/O Mortis Trials repair: %s",tostring(moved))
 else if moved>0 and store==tracker then tracker.data.history_policy_revision=(tracker.data.history_policy_revision or 0)+1;tracker.data.history_cache_rebuild_required=true end;if fresh then store.dirty=true end end
end
-- a DOPAMINE match imported before its horde count was worked out gets it
do local O;for _,run in ipairs(tracker.data.run_history or {})do local i,k=run.imported,run.kill_categories
 if type(i)=="table"and i.from=="dopamine"and type(k)=="table"and k.horde==nil and type(run.kills)=="number"then
  O=O or mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/other_mods_convert");local h=O.horde(run.kills,k);if h then k.horde=h;tracker.dirty=true end end end end
-- statistics follow the switch as it was at their last count; one flipped while I/O was not loaded counts them again. A count from before
-- this was noted put a counted private game under its real mode, which only keeping them separate moves
do local built,on=tracker.data.private_counted_built,Private.on();local stale=built~=nil and built~=on
 if built==nil then for _,run in ipairs(tracker.data.run_history or {})do local c=run.context;if not on and not run.data_only and type(c)=="table"and (c.private_game==true or c.solo==true)then stale=true;break end end;tracker.data.private_counted_built=on;tracker.dirty=true end
 if stale then tracker.data.history_policy_revision=(tracker.data.history_policy_revision or 0)+1;tracker.data.history_cache_rebuild_required=true;tracker.dirty=true end end
follow_policy(tracker.data)
local FriendStats=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/friend_stats")
local friend_summaries=mod.io_data_get("friend_summaries_v1")or {}
local friend_signature,friend_people
mod.io_friend_stats=function()
 local signature=tostring(tracker.data.run_sequence)..":"..FriendStats.scope(mod)..":"..tostring(tracker.data.friend_tracking_revision or 0)..":"..tostring(tracker.data.history_policy_revision or 0)
 if friend_signature==signature and not FriendStats.friends_moved(friend_people)then
  local changed=false;for id,file in pairs(friend_summaries)do local name=FriendStats.display_name(id,file.name);if file.name~=name then file.name=name;changed=true end end
  if changed then mod.io_data_set("friend_summaries_v1",friend_summaries)end
  return friend_summaries,friend_people
 end
 local updated,people,changed=FriendStats.refresh(tracker,friend_summaries,FriendStats.scope(mod));friend_summaries=updated;friend_people=people;friend_signature=signature
 if changed then mod.io_data_set("friend_summaries_v1",friend_summaries)end
 return friend_summaries,people
end
mod.io_friend_action=function(id,action,name)
 tracker.data.friend_tracking=tracker.data.friend_tracking or {tracked={}};local p=tracker.data.friend_tracking;p.tracked=p.tracked or {}
 -- what was kept under the account key before the Steam id turned up moves onto the Steam id, so track and untrack act on one entry
 mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/player_identity").learn(tracker.data)
 local known=mod.io_identity or {};local acc=tostring(id):match("^account:(.+)$");if acc and known.ids and known.ids[acc]then id=known.ids[acc]end
 acc=known.acc and known.acc[tostring(id)];if acc then for _,t in ipairs({p.tracked,p.aliases})do local old="account:"..acc;if t[old]~=nil then if t[id]==nil then t[id]=t[old]end;t[old]=nil end end end
 if action=="track"then p.tracked[id]=name or true elseif action=="untrack"then p.tracked[id]=nil end
 tracker.data.friend_tracking_revision=(tracker.data.friend_tracking_revision or 0)+1;tracker.dirty=true;mod.io_friend_stats()
end
mod.io_friend_rows=function(patch,mode)
 local cache,people=mod.io_friend_stats();return FriendStats.rows(tracker,cache,patch,mode,FriendStats.scope(mod),people)
end
-- each part of the frame runs on its own, so one that fails leaves the rest running; its error is told once
local slow_trace=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/slow_trace").new(mod,function()
 local m=tracker.mission;local marks=m and m.completion_markers or {}
 return "active="..tostring(m~=nil).." mission="..tostring(m and m.context and m.context.mission_name)
  .." clock="..tostring(m and m.last_observed_clock).." checkpoint="..tostring(storage.job~=nil).." boss="..tostring(marks.boss_death)
end)
mod.io_slow_trace=slow_trace
local told={}
-- a fault in what records the match marks the match it ran in, so its page can say it is partly recorded
mod.io_collector_fault=function(tag)
    local m=tracker.mission;if m and type(tag)=="string"then m.collector_faults=m.collector_faults or {};m.collector_faults[tag]=true end
end
local function frame(tag,fn,...)
    local began=slow_trace.start()
    local ok,err=pcall(fn,...)
    slow_trace.finish(tag,began)
    if not ok and tag=="Collectors"then mod.io_collector_fault(tag)end
    if not ok and not told[tag]then told[tag]=true;mod:error("I/O %s: %s",tag,tostring(err))end
    return ok
end
local function saved_ok(ok)
    if ok==false and not storage.warned then storage.warned=true;mod:echo("Could not save the data files. Previous saved data is retained.")
        -- where it failed, for a report: a path inside the save folder, never the player's own folders
        local why=storage.a and storage.a.failure or storage.error
        local root=storage.a and storage.a.root;if why and root then local i=why:find(root,1,true);while i do why=why:sub(1,i-1)..why:sub(i+#root);i=why:find(root,1,true)end end
        if why then mod:info("I/O save failed: %s",why)end
    elseif ok then storage.warned=nil end
end
-- a match under way or a result still to settle
local function busy()
 return tracker.mission or solo_tracker.mission or collectors and collectors:partial_pending()
end
-- joins a rejoined mission's saved parts; a join edits matches in place, so the revision moves and the records save
-- counted is the Psykhanium summary's matches before the caller's own change, followed even when nothing joins
local function coalesce_history(owner,counted,joined)
 local data=owner.data;local before=counted or PsykSummary.counted(data)
 local merged=MissionSegments.coalesce(data)
 segment_checked_sequence=data.run_sequence or 0
 if merged>0 then data.history_policy_revision=(data.history_policy_revision or 0)+1;owner.dirty=true end
 if joined then joined(data)end
 if merged>0 or counted then psyk.follow(before,PsykSummary.counted(data))end
 return merged
end
-- a SoloPlay match ended and not yet in a save written: its checkpoint never holds it as it ended, so that save goes whole and in one go
local click_job,click_rest,result_kept,solo_ended
local function save(force,checkpoint_only,sliced)
    if not force and (tracker.mission or solo_tracker.mission) then return end
    if hub_ready()and not busy()and segment_checked_sequence~=(tracker.data.run_sequence or 0)then coalesce_history(tracker)end
    if collectors and collectors.checkpoint then frame("Checkpoint",collectors.checkpoint,collectors) end
    local solo_checkpoint,ok
    -- the SoloPlay match's checkpoint keeps what the co-op one does, by reference, as the co-op one does
    if solo_tracker.mission and collectors and collectors.snapshot then local m=solo_tracker.mission;solo_checkpoint=collectors.snapshot(m)
     -- the rows it changed, as the co-op checkpoint keeps them, so a match brought back keeps its bests and runs
     if m.data_before then solo_checkpoint.progress_delta=RecoveryDelta.capture(m.data_before,tracker.data,m.recovery_rows)end
    end
    -- setting it marks the catalog changed, so with no SoloPlay match under way every 15 s hub save would build the catalog again
    if solo_checkpoint or mod.io_data_get("solo_unfinished_v1")~=nil then mod.io_data_set("solo_unfinished_v1",solo_checkpoint,false)end
    if solo_tracker.dirty then tracker.dirty=true;solo_tracker.dirty=false;if not solo_tracker.mission then solo_ended=true end end
    if solo_store.dirty then mod.io_data_set("solo_records_v1",solo_store.data,false);solo_store.dirty=false end
    if psykhanium_logs.dirty then mod.io_data_set("psykhanium_logs_v1",psykhanium_logs.data,false);psykhanium_logs.dirty=false end
    if tracker.dirty then
        mod.io_data_set("lifetime_records_v1", tracker.data, false)
        tracker.dirty = false;tracker.saves=(tracker.saves or 0)+1
    end
    if force then
        -- the Averages rows made while a match was saving take its file before they are saved
        if overview_cache then file_tokens(overview_cache)end
        if tracker.mission or solo_tracker.mission then if revisions:prepare()then store_revision()end
        elseif not (collectors and collectors:partial_pending())then if revisions:commit(cache_signature())then store_revision()end end
        -- a save away from the Mourningstar leaves the records for the next one, but never while a checkpoint is on disk, as its commit removes
        -- the checkpoint and a crash before the next save would lose the finished match's wins, records and streaks, as would one with
        -- a SoloPlay match that ended
        local mode=checkpoint_only and (tracker.mission or solo_tracker.mission)~=nil and true or not hub_ready()and not storage.journal_active and not solo_ended and "history"or false
        -- until the save holding a finished match commits, a crash brings back the checkpoint on disk instead, so that save is spread over
        -- frames only once the checkpoint holds the mission as it ended; a SoloPlay checkpoint never does, so a SoloPlay match saves in one go
        if tracker.mission then result_kept=nil elseif sliced and(storage.journal_active and not result_kept or solo_ended)then sliced=nil end
        -- a spread save asked for while a click's own save runs goes once that is done
        if sliced and click_job and storage.job==click_job then click_rest=true else ok=storage:flush(mode,sliced);saved_ok(ok);if ok then solo_ended=nil end end
    end
    -- worked out after the flush, so changed friend stats go with the next save
    if hub_ready()and mod.io_friend_stats then frame("Friends",mod.io_friend_stats) end
    return ok
end
-- What the player just set is saved on its own first, spread over frames, so a crash in the longer save of everything
-- else, such as the records a Counting change marks, cannot lose it; that save follows once it is done. A setting
-- clicked just before goes first with it.
local first_keys={}
local function save_click(...)
 -- a held import still saving keeps going: the keys stay marked and the save after it takes them, where settling here would restart it
 if storage.job and storage.job.hold then return end
 -- in a mission, or with a reset, restore, import or new stats group still to save, everything is saved at once as before
 local whole=not storage.settle or busy()or storage.staged_backups or storage.prune
 for _ in pairs(storage.inheritances or {})do whole=true end
 if whole then save(true);return end
 -- a mission that ended is let go from its checkpoint only by the save that holds its match, so that goes as one save
 if storage.journal_active or storage.dirty.unfinished_run_v1 or storage.dirty.solo_unfinished_v1 then save(true,nil,true);return end
 storage:settle()
 for _,key in ipairs({...})do first_keys[key]=true end
 local rest,only={},{}
 for key in pairs(storage.dirty)do if first_keys[key]then only[key]=true else rest[key]=true end end
 storage.dirty=only
 local ok=storage:flush(false,true);click_job=storage.job
 for key in pairs(rest)do storage:touch(key)end
 click_rest=true
 if ok~=nil then saved_ok(ok)end
end

local display_options=mod.io_data_get("display_options_v1")or {numbers="compact"}
if display_options.default_class and display_options.default_class~="best"and display_options.default_class~="worst"and display_options.default_class~="favorite"then display_options.favorite_class=display_options.favorite_class or display_options.default_class;display_options.default_class="favorite"end
-- no Settings row sets split_enemies or includes_overkill, so a value from Personal Records or an older build is dropped
display_options.split_enemies=nil;display_options.includes_overkill=nil
mod.io_display_options=function()return display_options end
mod.io_set_display_option=function(key,value)display_options[key]=value;mod.io_data_set("display_options_v1",display_options);save_click("display_options_v1")end
mod.io_history_policy=function()return history_policy end
-- what counts changed: statistics are rebuilt in the hub, and the saved revision makes a relaunch before then rebuild too
local function policy_changed()
 tracker.data.history_policy_revision=(tracker.data.history_policy_revision or 0)+1;tracker.dirty=true
 history_policy.revision=tracker.data.history_policy_revision;mod.io_data_set("history_policy_v1",history_policy);save_click("history_policy_v1")
end
mod.io_toggle_history_policy=function(key)history_policy[key]=history_policy[key]==false;policy_changed()end

local function context(action, in_psykhanium)
    local mission_manager = Managers.state.mission
    local game_mode_manager = Managers.state.game_mode
    local player_manager = Managers.player
    if not mission_manager or not game_mode_manager or not player_manager then return nil, "managers unavailable" end
    local player = player_manager:local_player_safe(1)
    if not player or player.player_unit ~= action._player_unit then return nil, "not local player" end
    local mission_name = ask(mission_manager,"mission_name")
    local mission = mission_template(mission_name)
    if not mission or mission.is_hub then return nil, "hub or unknown mission" end
    local game_mode_name = mode_name(game_mode_manager,mission)
    local training = mod.io_is_training()
    local solo=mod.io_is_solo()
    -- with SoloPlay's session between hosts no mission begins, as it may be SoloPlay's; one already under way keeps going
    if solo==nil then if tracker.mission then solo=false else return nil,"SoloPlay undecided" end end
    if training and mod:get("disable_psykhanium_tracking")==true then return nil,"Psykhanium tracking disabled" end
    local allow_training = in_psykhanium and training
    -- Fail closed outside actual co-op/Havoc/Expedition/Mortis Trial missions. Never count training/hub.
    if not solo and not allow_training and game_mode_name ~= "coop" and game_mode_name ~= "coop_complete_objective" and game_mode_name ~= "havoc" and game_mode_name ~= "expedition" and game_mode_name ~= "survival" then
        return nil, "excluded mode: " .. tostring(game_mode_name)
    end
    if classify()=="prologue" or (not allow_training and training) then return nil, "training or prologue" end
    local profile = player:profile()
    local archetype = profile and profile.archetype
    local weapon = action._weapon_template and action._weapon_template.name or "unknown-weapon"
    local difficulty_manager = Managers.state.difficulty
    local havoc_data = difficulty_manager and difficulty_manager.get_parsed_havoc_data and difficulty_manager:get_parsed_havoc_data()
    local havoc = havoc_data ~= nil or game_mode_name == "havoc"
    local difficulty = difficulty_manager and difficulty_manager.get_initial_resistance and difficulty_manager:get_initial_resistance() or "unknown-difficulty"
    if not havoc and difficulty_manager and difficulty_manager.get_danger_settings then
        local danger = difficulty_manager:get_danger_settings()
        if danger and danger.name and danger.name ~= "undefined" then difficulty = danger.name end
    end
    if havoc then difficulty = havoc_data and havoc_data.havoc_rank or "havoc-rank-unverified" end
    if allow_training then havoc=false;difficulty="psykhanium" end
    local wt=action._weapon_template or {}
    local grenade=wt.is_grenade_ability_weapon==true or wt.ammo_template=="grenade"
    for _,keyword in ipairs(wt.keywords or {}) do if keyword=="grenade" then grenade=true end end
    local mission_instance
    local connection=Managers.connection
    if connection and type(connection.matched_game_session_id)=="function"then local id=connection:matched_game_session_id();if id then mission_instance=tostring(id)end end
    return {
        mission_instance=mission_instance,
        mission_name=mission_name,
        mission_display_name=Records.mission_display_name(mission_name),
        grenade=grenade,
        solo=solo,
        mode = havoc and "havoc" or game_mode_name == "expedition" and "expedition" or game_mode_name == "survival" and "mortis" or "non-havoc",
        patch = game_patch(),
        difficulty = tostring(difficulty), class = archetype and archetype.name or "unknown-class",
        character_name = profile and profile.name,
        character = player:character_id() or "unknown-character", category = "ranged",
        weapon = weapon, explosive = false, -- an attack that explodes says so itself
    }
end

mod.io_is_training=function()return classify()=="training" end
local SINGLEPLAY,PLAYER_HOST="singleplay","player"
do local ok,M=pcall(require,"scripts/settings/network/matchmaking_constants");if ok and type(M)=="table"and type(M.HOST_TYPES)=="table"then SINGLEPLAY,PLAYER_HOST=M.HOST_TYPES.singleplay or SINGLEPLAY,M.HOST_TYPES.player or PLAYER_HOST end end
-- the mission manager a SoloPlay mission was told under: SoloPlay's session goes before its mission does, so that mission stays SoloPlay's
local solo_manager
local solo_told
-- true for SoloPlay and for a mission a player hosts on their own PC, as through Realms, whether hosting or joining, false for anything else, and nil while SoloPlay's session is between hosts and no one can tell
mod.io_is_solo=function()
    local state=Managers.state or {};local kind,manager=classify()
    if kind=="hub" or kind=="unknown" or kind=="prologue" then solo_manager=nil;return false end
    if kind=="training" then return false end
    if manager==solo_manager then return true end
    local session=Managers.multiplayer_session;local host
    if session and type(session.host_type)=="function" then host=session:host_type() end
    if host==PLAYER_HOST then solo_manager=manager;return true end
    local solo=get_mod("SoloPlay")
    if not (solo and type(solo.is_soloplay)=="function" and (not solo.is_enabled or solo:is_enabled())) then return false end
    -- SoloPlay reads false until the game mode is up, so its session's host says it then, and when SoloPlay cannot
    local ok,active=pcall(solo.is_soloplay)
    if not ok and not solo_told then solo_told=true;mod:error("I/O could not ask SoloPlay whether this is its game: %s",tostring(active))end
    active=ok and active or (not ok or not state.game_mode) and host==SINGLEPLAY
    if active then solo_manager=manager;return true end
    if session and host==nil then return nil end
    return false
end

local function training_tracker()
    local manager=Managers.state and Managers.state.mission
    if not psykhanium_session or psykhanium_manager~=manager then psykhanium_session,psykhanium_manager=Records.new(),manager;mod.io_held_sessions={}end
    return psykhanium_session
end

local function observe_blo(action, t)
    if not mod:is_enabled() or mod:get("capture_blo")==false then return end
    if action._unit_data_extension and action._unit_data_extension.is_resimulating then return end
    local talents = action._talent_extension
    if not talents or not (talents:has_special_rule(SpecialRules.ogryn_leadbelcher)
        or talents:has_special_rule(SpecialRules.ogryn_leadbelcher_improved)) then return end
    -- Psykhanium shots are left out
    local c, reason = context(action)
    if not c then return end
    local buffs=ScriptUnit.has_extension(action._player_unit,"buff_system")
    c.blo_variant=buffs and "base" or "unknown"
    for _,buff in pairs(buffs and buffs._buffs_by_index or {}) do
        if buff._template_name=="ogryn_blo_melee" then c.blo_talent_selected=true end
    end
    c.blo_variant=blo_boosted[action]==true and "boosted" or c.blo_variant
    c.blo_chance=blo_chances[action]
    local shots = action._action_shoot_component or action._action_component; local shot_number = shots and shots.num_shots_fired or 0
    local token = tostring(t) .. ":" .. tostring(shot_number)
    if last_shot[action] == token then return end
    last_shot[action] = token
    local blo_tracker=mod.io_is_solo()==true and solo_tracker or tracker
    -- a shot before the collectors see a new mission begins it first, so a match left part way is saved without it
    if not blo_tracker.mission and collectors and collectors.context and collectors:partial_pending()then collectors.context(action)end
    blo_tracker:blo(c, action._leadbelcher_shot == true)
end

-- Normal BLO shot observations share the measurement collector ammunition wrapper.
local function capture_blo_chance(action,is_melee,is_ranged,chance)
    if not is_ranged or (action._unit_data_extension and action._unit_data_extension.is_resimulating) then return end
    local buffs=action._buff_extension
    if not buffs then return end
    local stats=buffs:stat_buffs()
    blo_boosted[action]=false
    for _,buff in pairs(buffs._buffs_by_index or {}) do
        if buff._template_name=="ogryn_blo_melee_active_buff" then blo_boosted[action]=true;break end
    end
    local value=(chance or 0)+(stats.leadbelcher_chance_bonus or 0)
    if buffs:has_keyword("guaranteed_leadbelcher") then value=1 end
    blo_chances[action]=math.max(0,math.min(1,value))
    if mod.io_attribution_lucky then mod.io_attribution_lucky(action) end
end
-- Inherited methods are cached on concrete classes; hook their copies too.
-- read on every shot, so a fault in it is told once and the shot goes on
local blo_failed=false
local function capture_blo_contained(...)
    local ok,err=pcall(capture_blo_chance,...)
    if not ok and not blo_failed then blo_failed=true;mod:error("I/O BLO chance: %s",tostring(err))end
end
for _,class in ipairs({"ActionWeaponBase","ActionShoot","ActionShootProjectile","ActionShootHitScan","ActionShootPellets"}) do
    mod:hook_safe(class,"_check_for_lucky_strike",capture_blo_contained)
end


local hub_wait=0
local rebuild_job
-- what each finished replay put in place of the data it rebuilt, so an import begun on that data can start again on the new
local replayed=setmetatable({},{__mode="k"})
-- A damage reset or a new stats group edits the data in place, so either one restarts a replay under way.
local function rebuild_inputs()local d=tracker.data;return cache_signature()..":"..tostring(d.history_damage_reset_after)..":"..#(d.history_patch_carries or {})end
-- a held frame on a loading screen goes unseen
local function loading_screen()local ui=Managers.ui;return ui and ui.view_active and ui:view_active("loading_view")or false end
-- a replay that failed is not tried again until what it reads changes, or it would fail and redo its work every frame
local cache_failed
-- the Averages rows are made again, each kept row whose match file and data only mark are as they were used as it is
local function start_prepare()
 prepare_job=Averages.prepare_job(tracker.data.run_history,TeamDamage,Records,overview_cache and overview_cache.version==Averages.CACHE_VERSION and overview_cache or nil,function(run)
  local ref=storage.history_refs[run];return ref and row_token(run,ref)or false
 end)
 prepare_job.signature=cache_signature()
end
-- checked once a second, as a match still saving leaves the check to be made again
local drop_wait=0
-- Rows made while a save is under way wait for it to end, then go with their stamp in the save after it: the save under way goes on,
-- and could otherwise write the stamp without the rows. Their save is spread over frames, on a loading screen too, where one written
-- in one go held a frame some 130 ms.
local cache_waiting
local function store_cache()
 file_tokens(overview_cache)
 if storage.remake then storage:remake("history_overview_cache_v1",overview_cache)else mod.io_data_set("history_overview_cache_v1",overview_cache)end
 revisions:commit(cache_signature());revisions:stamp();store_revision()
 friend_signature=nil;save(true,nil,true)
end
local function update_derived_cache(dt)
 if storage.job and storage.job.hold then return end
 -- a Delete, Rebuild, Split or Restore counting over frames counts these matches itself, so the hub's own count waits and starts after it
 if mod.io_recounting()then rebuild_job=nil;return end
 local hidden=loading_screen()
 if not (hub_ready()or hidden)or busy()then hub_wait=0;rebuild_job=nil;return end
 if not hidden then hub_wait=hub_wait+dt end
 if cache_failed and cache_failed==rebuild_inputs()then return end
 if not hidden and hub_wait<3 then return end
 if revisions:commit(cache_signature())then store_revision()end
 if cache_waiting then if storage.job then return end;cache_waiting=nil;if overview_cache.signature==cache_signature()then store_cache();return end end
 -- The history replay and the Averages rows run a few milliseconds a frame, so a long history never freezes the hub, and
 -- on a loading screen, where no one sees a frame held, they run thirty a frame, so most of it is done before the hub.
 local os=Mods and Mods.lua and Mods.lua.os;local stop=os and os.clock()+(hidden and .03 or .004)
 if prepare_job and prepare_job.signature~=cache_signature()then prepare_job=nil end
 if prepare_job then
  if not Averages.prepare_step(prepare_job,stop and function()return os.clock()<stop end)then return end
  overview_cache=prepare_job.out;prepare_job=nil
  overview_cache.version=Averages.CACHE_VERSION;overview_cache.signature=cache_signature()
  if storage.job then cache_waiting=true else store_cache()end
  return
 end
 if rebuild_job and (rebuild_job.signature~=rebuild_inputs()or rebuild_job.data~=tracker.data)then rebuild_job=nil end
 -- records whose shared file this launch could not read are not counted again without it, only the Averages rows are made
 if storage.unread and storage.unread.lifetime_records_v1 then
  if not (overview_cache and overview_cache.version==Averages.CACHE_VERSION and overview_cache.signature==cache_signature())then start_prepare()end
  return
 end
 if not rebuild_job then
  if revisions:valid()and not tracker.data.history_cache_rebuild_required and overview_cache and overview_cache.version==Averages.CACHE_VERSION then
   -- a row let go because its match was saved to a new file after the row was made is made again
   drop_wait=drop_wait+dt;if drop_wait>=1 and not storage.job then drop_wait=0;if fresh_rows()and overview_cache.dropped then start_prepare()end end
   return
  end
  -- Coalesce and rebuild only at rest. History files retain all source facts.
  coalesce_history(tracker)
  -- The replay yields between runs; nothing may pcall between here and that yield, or it cannot leave the coroutine.
  local job={data=tracker.data,signature=rebuild_inputs(),counted=PsykSummary.counted(tracker.data)}
  job.co=coroutine.create(function()return HistoryRecalculation.rebuild(Records,history_baseline,job.data,history_policy,nil,function()if job.stop and os.clock()>=job.stop then coroutine.yield()end end)end)
  rebuild_job=job
 end
 rebuild_job.stop=stop
 local ok,data=coroutine.resume(rebuild_job.co)
 if not ok then rebuild_job=nil;error(data,0)end
 if coroutine.status(rebuild_job.co)~="dead"then return end
 local counted=rebuild_job.counted;replayed[rebuild_job.data]=data;rebuild_job=nil;tracker.data=data
 -- the replay sets each match's exclusion flag in place, so the summary follows the matches it moved
 psyk.follow(counted,PsykSummary.counted(tracker.data))
 -- and a friend's summary that counted a match the replay now leaves out is counted again
 local dropped;for _,run in ipairs(data.run_history or {})do if run.stats_excluded or run.data_only then local key=tostring(run.id);for id,file in pairs(friend_summaries)do if file.matches and file.matches[key]then friend_summaries[id]=nil;dropped=true end end end end
 if dropped then friend_signature=nil;mod.io_data_set("friend_summaries_v1",friend_summaries)end
 tracker.data.history_cache_rebuild_required=nil;tracker.blo_weapon_trackers={};tracker.dirty=true
 start_prepare()
end
-- Opening the Psykhanium tab reads every saved log; read them here a few a second instead. A missing or out of date
-- mission summary is counted again here too, a few milliseconds a frame, once the history replay above is done.
local People,Slots,Social,Stats,BossWarm,bench_wait
-- the history and screens the hub warm-up last finished on, and those the boss read last came round the list on
local bench_done,boss_round=setmetatable({},{__mode="v"}),setmetatable({},{__mode="v"})
local function bench_same(s,d,sc,se)local h=d.run_history;return h~=nil and s.h==h and s.n==#h and s.seq==d.run_sequence and s.rev==d.history_policy_revision and s.sc==sc and s.se==se end
local function bench_set(s,d,sc,se)local h=d.run_history;s.h,s.n,s.seq,s.rev,s.sc,s.se=h,#h,d.run_sequence,d.history_policy_revision,sc,se end
-- the Squad Social records read the same match files, so with the screen on they are read ahead too, not one a frame under the cursor
local function social_warm()
 if mod:get("screen_social")==false then return true end
 Social=Social or mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/social_record")
 local done,n=Social.warm(tracker.data.run_history or {});return done>=n
end
-- Trends Damage and Team Share read each match file's share, so it is read ahead too
local function share_warm(at)Stats=Stats or mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_data_stats");return Stats.prewarm(tracker.data.run_history,at)end
-- the Psykhanium summary is counted again only when the history or the summary changes; checking it walks every match
local psyk_seen={}
local function psyk_step(more)
 local d=tracker.data;local s=psyk_seen;local n=#(d.run_history or {})
 if s.data==d and s.n==n and s.seq==d.run_sequence and s.rev==d.history_policy_revision and s.sum==psyk.sum then return true end
 local busy=psyk.job
 if not psyk.step(d,more)then return false end
 s.data,s.n,s.seq,s.rev,s.sum=d,n,d.run_sequence,d.history_policy_revision,psyk.sum
 if busy and storage.release_details then storage:release_details()end
 return not busy
end
local function warm_bench(dt)
 if hub_wait<3 then return end
 if not rebuild_job and not prepare_job then local os=Mods and Mods.lua and Mods.lua.os;local stop=os and os.clock()+.003
  if not psyk_step(function()return stop and os.clock()<stop end)then return end end
 bench_wait=(bench_wait or 0)+dt;if bench_wait<.2 then return end;bench_wait=0
 People=People or mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_data_people")
 -- the Weapons page reads each match's damage by armour from what is read here, a match at a time
 if People.warm()then Slots=Slots or mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/run_slots");local d=tracker.data;local h=d.run_history
  -- once all of it is in, the history is not walked again until it or the screens change
  local sc,se=mod:get("screen_social"),mod:get("screen_endscreen")
  if bench_same(bench_done,d,sc,se)then return end
  local a,at=Slots.warm(h);local b=share_warm(at);local c=social_warm();local e=true
  -- the End Screen's Boss Damage average reads each match's boss damage, so a match that saved before it kept that has it read ahead too
  -- it reads a slice a call, so it counts as done only after a whole round of the list on the same history
  if se~=false then BossWarm=BossWarm or mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/warm_parts")
   if BossWarm.boss_warm(h)then e=h~=nil and bench_same(boss_round,d,sc,se);if h then bench_set(boss_round,d,sc,se)end else e=false end end
  if h and a and b and c and e then bench_set(bench_done,d,sc,se)end
 end
end
-- On a loading screen a held frame goes unseen, so the match files the hub would read a match at a time are read there,
-- and the modules that read them load there, rather than holding hub frames.
-- the scoreboard's and the End Screen's modules load there too, one a frame, with nothing else read on that frame;
-- one that fails to load is left for the screen's first frame, which tells it as it always did, and is not tried again here; a load that fails without raising would be asked for on every frame, so the steps are counted and stop well past the few there are
local preload_off,preload_steps=nil,0
local function preload_step()
 local sb,es=mod.io_scoreboard,mod.io_screens and mod.io_screens.endscreen
 return sb and sb.preload and sb.preload()or es and es.preload and es.preload()or false
end
local function preload_hidden()
 if preload_off then return false end
 local ok,did=pcall(preload_step);if not ok then preload_off=true;return false end;if did then preload_steps=preload_steps+1;if preload_steps>=12 then preload_off=true end end
 return did
end
-- Build History's matches are read ahead last, a slice a loading frame, so its first open reads none; a fault there stops it alone
local bh_off,BuildHistory
local function builds_warm(more)
 BuildHistory=BuildHistory or mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_build_history")
 BuildHistory.warm(tracker,more)
end
local doss_off
local function warm_hidden()
 if not loading_screen()or rebuild_job or prepare_job then return end
 if preload_hidden()then return end
 local os=Mods and Mods.lua and Mods.lua.os;if not os then return end;local stop=os.clock()+.03
 local function more()return os.clock()<stop end
 if not psyk_step(more)then return end
 People=People or mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_data_people")
 Slots=Slots or mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/run_slots")
 -- the three read ahead side by side, so each match file is decoded once for all of them, the share before Squad Social while Run Slots' file is still held; with those in, the Dossier is counted here, where its one long count goes unseen, not on the first click on it; a count that fails is the page's to say, and stops no other warm-up
 while more()do if People.warm()then local h=tracker.data.run_history;local a,at=Slots.warm(h);local b=share_warm(at);local c=social_warm();if a and b and c then if not doss_off and not pcall(People.dossier_kept,tracker)then doss_off=true end;if not bh_off and not pcall(builds_warm,more)then bh_off=true end;return end end end
end
-- a match saves into folders named for its patch and class; they are made in the background as it starts, as making one at the save holds the game
local prepared=setmetatable({},{__mode="k"})
local function prepare_folders(t,key)
    local m=t and t.mission;if not m or prepared[m]or not (m.context and m.context.patch)or not storage.prepare_run then return end
    prepared[m]=true;storage:prepare_run(m.context,key)
end
local elapsed = 0
local warm_off,dt_now=false,0
local function update_stats()
    elapsed=elapsed+dt_now
    -- In a mission the checkpoint runs a minute apart, a couple of milliseconds a frame.
    -- a held job, a Power DI import's commit, is stepped by its owner
    if storage.job then if not storage.job.hold then local ok=storage:step();if ok=="baseline"then save(true,true,true)else saved_ok(ok)end end
    else
        -- a checkpoint waits for a calm moment, but not past 90 seconds, so a long fight or a low frame rate loses no more than that
        local live=tracker.mission or solo_tracker.mission
        if collectors and collectors.recovery_ready and not(live and elapsed>=90)and not collectors:recovery_ready()then return end
        if click_rest or elapsed>=(live and 60 or 15)then elapsed=0;click_rest=nil;click_job=nil;save(true,true,true)
        -- from a mission's first calm moment its recovery baseline is built over frames, so the checkpoint written as it ends need not build it
        elseif live and storage.prepare_baseline then storage:prepare_baseline(live.data_before)end
    end
end
-- saves from before 1.0.4 are tidied a little at a time on the Mourningstar, while nothing else is saving or reading the history; a history other than the one it finished on, as a Restore or an import leaves, is gone through again
local SaveTidy=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/save_tidy")(storage,Saved,
 function()return {lifetime_records_v1=tracker,psykhanium_logs_v1=psykhanium_logs,solo_records_v1=solo_store}end,
 function(dropped,cut)if mod.info then mod:info("I/O tidied older saves: research left %d matches, and %d were packed",dropped,cut)end end,mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/single_hits")(HistoryRecalculation,mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/party_weapon"),mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/blitz_sources"),function(name)local ok,all=pcall(require,"scripts/settings/equipment/weapon_templates/weapon_templates");return ok and type(all)=="table"and rawget(all,name)or nil end),
 function()mod.io_times_revision=(mod.io_times_revision or 0)+1 end)
local tidy_wait,tidied=0,nil
local function tidy(dt)
 if SaveTidy.done then local h=tracker.data.run_history;tidied=tidied or h;if tidied==h then return end;tidied,SaveTidy.done=nil,nil end
 -- the open panel holds the match it shows, which a step would let go; a part read is dropped when the tidy has to wait
 if not hub_ready()or hub_wait<3 or mod.io_view_open or busy()or rebuild_job or prepare_job or mod.io_history_counting()
  or not storage.ready or storage.job or storage.pending or storage.journal_active or tracker.dirty or solo_tracker.dirty or solo_store.dirty or psykhanium_logs.dirty then tidy_wait=0;if SaveTidy.busy then SaveTidy.drop()end;if SaveTidy.owed then SaveTidy.tell()end;return end
 tidy_wait=tidy_wait+dt;if tidy_wait<.5 and not SaveTidy.busy then return end;tidy_wait=0
 if SaveTidy.step()then click_rest=true end
end
local tidy_off=false
local boundary,tried_solo
mod.update = function(dt)
    dt_now=dt
    if mod.io_step_history_import then mod.io_step_history_import()end
    if mod.io_step_recount then frame("Recount",mod.io_step_recount)end
    if mod.io_step_analysis_export then mod.io_step_analysis_export()end
    if mod.io_step_solo_move then frame("SoloPlay move",mod.io_step_solo_move)end
    if mod.io_report then mod.io_report.step()end
    -- a Power DI import that faults is dropped, rather than faulting every frame; its fault goes to the log, never chat
    if mod.io_step_powerdi then local began=slow_trace.start();local ok,err=pcall(mod.io_step_powerdi);slow_trace.finish("Power DI",began);if not ok then pcall(mod.io_powerdi_fault,err)end end
    -- switched off, only a save already under way is finished
    if not mod:is_enabled()then if storage.job then frame("Save",update_stats)end;return end
    local manager = Managers.state and Managers.state.mission
    local name = ask(manager,"mission_name")
    local training = mod.io_is_training()
    solo_active=mod.io_is_solo()==true
    -- a SoloPlay match left part way, its session gone before the mission was, ends here as a relaunch would end it
    -- once per mission, so one whose ending faults is left to the relaunch rather than tried every frame
    if solo_tracker.mission and solo_tracker.mission~=tried_solo and not tracker.mission and hub_ready()then tried_solo=solo_tracker.mission;boundary()end
    if training and mod:get("disable_psykhanium_tracking")~=true then
        training_tracker()
    else psykhanium_session, psykhanium_manager = nil, nil;mod.io_held_sessions=nil end
    local template=mission_template(name)
    frame("Patch",update_patch,(not name or template and template.is_hub or training)and not (collectors and collectors:partial_pending()))
    if collectors then frame("Collectors",collectors.update,collectors,dt)end
    -- the scoreboard's cursor goes as soon as the board does
    if mod.io_scoreboard and mod.io_scoreboard.input then frame("Scoreboard",mod.io_scoreboard.input.tick)end
    frame("Folders",function()prepare_folders(tracker,"lifetime_records_v1");prepare_folders(solo_tracker,"lifetime_records_v1");prepare_folders(psykhanium_session,"psykhanium_logs_v1")end)
    if not frame("History",update_derived_cache,dt)then rebuild_job=nil;prepare_job=nil;cache_failed=rebuild_inputs()end
    -- the warm-ups are only a head start, so one that fails stops until the next mission rather than failing every frame
    if not warm_off and not (frame("Warm-up",warm_bench,dt)and frame("Warm-up",warm_hidden))then warm_off=true end
    if not tidy_off and not frame("Tidy",tidy,dt)then tidy_off=true end
    frame("Save",update_stats)
end
-- sliced, from leaving a mission whose result is already in its checkpoint: the save spreads over frames as the end screen comes up, rather
-- than taking back the one already spreading and writing it all in one frame
function boundary(sliced)
    warm_off=false
    -- SoloPlay's session goes a few frames before the mission does, so its match is closed on the solo history even once the session reads co-op
    local was=solo_active;if solo_tracker.mission and not tracker.mission then solo_active=true end
    if collectors then frame("Collectors",collectors.boundary,collectors)end
    solo_active=was
    if mod.io_scoreboard then mod.io_scoreboard.state.t0=nil;if mod.io_scoreboard.input then pcall(mod.io_scoreboard.input.release)end end
    frame("Mission end",tracker.boundary,tracker); last_shot = setmetatable({}, {__mode = "k"}); frame("Save",save,true,nil,sliced and result_kept==true or nil)
end
-- off the hub every save leaves the shared records for the hub, so a quit with no mission under way writes them
mod.on_unload = function() local playing=busy();boundary();if storage.pending and not playing then saved_ok(storage:flush())end end
-- switched off, I/O's hooks no longer run, so each screen puts the game's own widgets back here, and the mod list its plain name
-- a mission under way is kept as data only, as I/O never sees how it ends, so it counts no loss and breaks no streak
mod.on_disabled = function() local m=tracker.mission or solo_tracker.mission;if m then m.data_only=true end;boundary();for _,s in pairs(mod.io_screens or {})do if type(s)=="table"and s.off then pcall(s.off)end end;if mod.io_options_name then pcall(mod.io_options_name.off)end end
mod.on_game_state_changed = function(status, state)
    if state == "StateGameplay" and status == "exit" then
        boundary(true);if collectors and collectors.forget_intro then collectors:forget_intro()end; psykhanium_session, psykhanium_manager = nil, nil
        if collectors and collectors.leave then frame("Collectors",collectors.leave)end
    end
end
local ImportedRecords=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/imported_records")
mod.on_setting_changed = function(id)
    -- Imported Matches Count For Records and Keep Private Games Separate change what counts, so they rebuild as a Counting switch does
    if id==ImportedRecords.KEY or id==Private.KEY then return policy_changed() end
    if id~="disable_psykhanium_tracking" and id~="capture_blo" then return end
    -- Only the Psykhanium's own switch changes what is tracked live; Burst Limiter Override's only closes the open BLO chain.
    if id~="capture_blo" then if mod.io_is_training() then boundary() end
    else for _,t in ipairs({tracker,solo_tracker}) do t:finish_blo(true);t:finish_selected_blo(true);for _,child in pairs(t.blo_weapon_trackers or {}) do child:finish_blo(true);child:finish_selected_blo(true) end end end
    if id=="disable_psykhanium_tracking" then psykhanium_session,psykhanium_manager=nil,nil end
end

mod.io_reset_psykhanium=function()
    if not psykhanium_session then return false end
    if collectors then collectors:boundary() end
    psykhanium_session=Records.new()
    return true
end
mod.io_capture_psykhanium=function()
    if psykhanium_session and psykhanium_session.mission and collectors then psykhanium_session.mission.team_damage=collectors:damage_snapshot(psykhanium_session.mission)end
    local frozen=Records.new()
    if not frozen:add_training_snapshot(psykhanium_session) then return end
    local run=frozen.data.run_history[1]

    return run
end
-- another melee weapon was equipped in the Psykhanium: a session with enough hits to save waits in Saved Sessions until the Psykhanium is
-- left, newest first, and a new one begins. One with too few to save goes, and one with none carries on
local function hold_session()
    local m=psykhanium_session and psykhanium_session.mission;local melee=m and m.damage and m.damage.melee;local n=melee and melee.all and melee.all.hits or 0
    if n==0 then return end
    local run=n>=5 and mod.io_capture_psykhanium()
    if run then local held=mod.io_held_sessions or {};mod.io_held_sessions=held;held.count=(held.count or 0)+1;run.id="held"..held.count;table.insert(held,1,run)end
    mod.io_reset_psykhanium()
end
mod.io_save_psykhanium_log=function(run,name)
    name=type(name)=="string" and name:gsub("^%s+",""):gsub("%s+$","") or ""
    if not run or name=="" then mod:echo("Enter a name to save the Psykhanium log.");return false end
    run.context.mission_display_name=name;run.context.psykhanium_log=true

    psykhanium_logs.data.run_sequence=(psykhanium_logs.data.run_sequence or 0)+1
    run.id=psykhanium_logs.data.run_sequence
    psykhanium_logs.data.run_history=psykhanium_logs.data.run_history or {}
    table.insert(psykhanium_logs.data.run_history,run);mod.io_data_set("psykhanium_logs_v1",psykhanium_logs.data);psykhanium_logs.dirty=false;save_click("psykhanium_logs_v1")
    for i,held in ipairs(mod.io_held_sessions or {})do if held==run then table.remove(mod.io_held_sessions,i);break end end
    return true
end
local api = {
    -- spread over frames, as the player is watching, once save finds the checkpoint on disk holds the mission as it ended
    mission_finished = function() save(true,nil,true) end,
    -- a mission's checkpoint as it ended, its result in it, written in one go before its match is saved
    keep_result = function() if tracker.mission then result_kept=save(true,true)==true end end,
    -- the End Screen's moment rides on the next full save, so the match just saved is not written again for it
    end_screen_marked = function(t) local key=(t==tracker or t==solo_tracker)and "lifetime_records_v1";if key and storage.touch then storage:touch(key) end;mod.io_history_touched=(mod.io_history_touched or 0)+1 end,
    -- a mission picked up again has no checkpoint of its own yet, so one is due at the next calm moment
    mission_resumed = function() elapsed=math.max(elapsed,60) end,
    recovery_delta = function(m) return RecoveryDelta.capture(m.data_before,tracker.data,m.recovery_rows) end,
    in_hub = hub_ready,
    observe_blo_shot = observe_blo,
    dashboard_tracker = function() return (solo_tracker.mission and solo_tracker) or tracker end,
    tracker = function() return psykhanium_session or (solo_active and solo_tracker) or tracker end,
    context = function(action)
        local c,reason=context(action,psykhanium_session~=nil)
        if c then solo_active=c.solo==true;if c.difficulty~="psykhanium" then psykhanium_session,psykhanium_manager=nil,nil end end
        return c,reason
    end,
    enabled = function() local old=get_mod("personal_records");if old and old.is_enabled and old:is_enabled()then if not mod.io_legacy_conflict_warned then mod:echo("Collection paused: disable Personal Records before using this version.");mod.io_legacy_conflict_warned=true end;return false end;return mod:is_enabled() and not (mod:get("disable_psykhanium_tracking")==true and mod.io_is_training()) end,
    melee_swapped = hold_session,
    save = function(force,sliced) if not psykhanium_session then save(force==true,nil,sliced==true) end end,
}
local finish=Records.finish_mission
Records.finish_mission=function(self,...)
 local main=self==tracker or self==solo_tracker
 local m=self.mission;local count=#(self.data.run_history or {});local counted=main and PsykSummary.counted(self.data)
 local result=finish(self,...)
 if result and m and main and #(self.data.run_history or {})>count then
  coalesce_history(self,counted,function(data)local saved=data.run_history[#data.run_history];saved.stats_excluded=not HistoryRecalculation.enabled(saved,history_policy)or nil end)
 end
 return result
end
-- each part loads on its own, so one that fails to load leaves the rest working
local function part(tag,fn)local ok,v=pcall(fn);if ok then return v end;mod:error("I/O %s: %s",tag,tostring(v));return nil,tostring(v)end
collectors,mod.io_recording_off = part("Collectors",function()return mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/collectors")(mod, api)end)
mod.io_collectors = collectors
-- ##### Public read-only surface ##########################################
-- Other mods read Information Overload's live numbers through mod.io_public.
-- Nothing here writes, saves, or returns a table this mod owns: every value
-- returned is built fresh, and a reader keeps the ones it built for its own
-- mod alone. A slot number is never accepted as identity.
local FrontendContract=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/frontend_contract");FrontendContract.incidents=Records.incident_counts
mod.io_public = {
    version = 2,
    capabilities = { live = collectors ~= nil, roster = true, history = true, events = true, frontend_contract = FrontendContract.version },
}
do
    -- the kinds and armour keys the squad table files damage under, with the names the pages give them; void shields are in no total
    local CATEGORIES = { total = "Total", melee = "Melee", ranged = "Ranged", other = "Other", boss = "Bosses", dot = "Damage Over Time",
        dot_bleed = "Bleed", dot_burn = "Burn", dot_soulblaze = "Soulblaze", dot_toxin = "Toxin", dot_sanctification = "Sanctification", dot_other = "Other Damage Over Time" }
    local ARMOURS = { unarmored = "Unarmoured", armored = "Flak", resistant = "Unyielding", disgustingly_resilient = "Infested",
        super_armor = "Carapace", berserker = "Maniac", unknown = "Unknown" }
    -- as the pages name them
    local CLASSES = mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/class_names")
    -- who another player is outside the game, which no other mod is given
    local PRIVATE = { steam_id = true, steam_name = true, account_id = true, account = true, friend_name = true, team_accounts = true }
    local function scrub(v) if type(v) ~= "table" then return end
        for k, x in pairs(v) do if PRIVATE[k] then v[k] = nil else scrub(x) end end
    end
    local EMPTY = {}
    -- a match also keys some of its tables by account id, and names players by it: each account id it holds, mapped to that
    -- player's character id where the match knows it
    local function accounts(row)
        local map = {}
        local function note(acct, char) if type(acct) == "string" and acct ~= char and map[acct] == nil then map[acct] = char and tostring(char) or false end end
        for id, p in pairs(row.context and row.context.operative_roster or EMPTY) do if type(p) == "table" then note(p.account_id, id) end end
        for _, list in ipairs({ row.all_departures or EMPTY, row.departure_events or EMPTY }) do
            for _, e in ipairs(list) do if type(e) == "table" then note(e.player, e.character_id) end end
        end
        for key, p in pairs(row.operative_clutches or EMPTY) do if type(p) == "table" then note(key, p.character_id) end end
        for key in pairs(row.context and row.context.departure_summary or EMPTY) do note(key, nil) end
        -- a player whose character id was never known is kept under their account id itself, and goes under a made-up one instead, yours first
        local bare = {}
        for _, set in ipairs({ row.context and row.context.operative_roster or EMPTY, row.operative_clutches or EMPTY }) do
            for id, p in pairs(set) do if type(p) == "table" and p.account_id ~= nil and tostring(p.account_id) == id and not map[id] and bare[id] == nil then
                bare[id] = p.personal == true; bare[#bare + 1] = id end end
        end
        table.sort(bare, function(a, b) if bare[a] ~= bare[b] then return bare[a] end return a < b end)
        for i, id in ipairs(bare) do map[id] = "operative_" .. i end
        return map
    end
    -- every account id swapped for its character id, as a key or a value, at any depth; one with no character id goes
    local function swap(v, map)
        if type(v) ~= "table" then return end
        local moves
        for k, x in pairs(v) do
            if type(x) == "string" and map[x] ~= nil then v[k] = map[x] or nil else swap(x, map) end
            if type(k) == "string" and map[k] ~= nil then moves = moves or {}; moves[#moves + 1] = k end
        end
        for _, k in ipairs(moves or EMPTY) do local x = v[k]; v[k] = nil; local to = map[k]; if to and v[to] == nil then v[to] = x end end
    end

    local function live_mission()
        if not mod.io_current() then return nil, "stale" end
        -- only the live counting starts a mission, so without it there is none to read
        if not collectors then return nil, "unavailable" end
        if not api.enabled() then return nil, "not recording" end
        local m = api.tracker().mission
        if not m or not m.context then return nil, "no mission" end
        return m
    end

    -- the live squad damage table, read in place and never handed out
    local function live_team(m)
        local team = collectors:live_squad(m)
        if type(team) ~= "table" then return nil, "not yet counted" end
        return team
    end

    -- Accepts a character id string, a player object, a unit, or nil/true for
    -- "me". A number is rejected rather than read as a slot.
    local function id_from_unit(unit)
        local spawn = Managers.state and Managers.state.player_unit_spawn
        local player = spawn and spawn.owner and spawn:owner(unit)
        if not player then
            local players = Managers.player and Managers.player.players and Managers.player:players()
            for _, p in pairs(players or {}) do
                if p.player_unit == unit then player = p; break end
            end
        end
        if not player then return nil end
        local id = type(player.character_id) == "function" and player:character_id()
        return id and tostring(id)
    end

    local function resolve_id(player)
        if player == nil or player == true then return nil end
        if type(player) == "string" then return player end
        if type(player) == "table" then
            if type(player.character_id) == "function" then
                local id = player:character_id()
                if id then return tostring(id) end
            end
            if player.player_unit ~= nil then return id_from_unit(player.player_unit) end
            return nil
        end
        if type(player) == "userdata" then return id_from_unit(player) end
        return nil
    end

    local function in_roster(m, id)
        for rid in pairs(m.context.operative_roster or {}) do
            if tostring(rid) == id then return true end
        end
        return false
    end

    -- the local player, as the scoreboard tells it: marked personal, or the mission's own character
    local function is_me(m, id, p)
        return p.personal == true or id == tostring(m.context.character)
    end

    -- the local player: the roster's own row, else the squad table's
    local function personal_id(m, team)
        for id, p in pairs(m.context.operative_roster or {}) do
            if is_me(m, tostring(id), p) then return tostring(id) end
        end
        for id, p in pairs(team and team.members or {}) do
            if p.personal == true then return tostring(id) end
        end
    end

    local function find_run(run_id)
        for _, r in ipairs(tracker.data.run_history or {}) do
            if tostring(r.id) == tostring(run_id) then return r end
        end
    end

    -- ##### Events
    -- Other mods' handlers, each called in its own pcall with a table of its own, so one that fails or changes what it is
    -- given touches nothing else; a handler that fails is told once.
    local handlers, next_handle, told = {}, 0, {}
    local EVENTS = { mission_start = true, mission_end = true }
    local function fire(event, build)
        local list = {}
        for handle, h in pairs(handlers) do if h.event == event then list[#list + 1] = handle end end
        table.sort(list)
        for _, handle in ipairs(list) do local h = handlers[handle]
            if h then local ok, err = pcall(h.fn, build())
                if not ok and not told[handle] then told[handle] = true
                    -- an error value whose own text raises stays inside here too
                    local said, text = pcall(tostring, err)
                    mod:error("I/O: another mod's %s handler failed: %s", event, said and type(text) == "string" and text or "(an error that could not be shown)")
                end
            end
        end
    end
    -- the trackers that record what is being played, not one a history recount builds
    local function live_tracker(t) return t == tracker or t == solo_tracker or (psykhanium_session ~= nil and t == psykhanium_session) end
    local function about(c) return { name = c.mission_name, display_name = c.mission_display_name, difficulty = c.difficulty, mode = c.mode,
        solo = c.solo == true, training = c.difficulty == "psykhanium" } end
    local begin = Records.begin_mission
    Records.begin_mission = function(self, ...)
        local result = begin(self, ...)
        local m = self.mission
        if result and live_tracker(self) and m and m.context and m.context.difficulty ~= "psykhanium" and next(handlers) then local c = m.context; fire("mission_start", function() return about(c) end) end
        return result
    end
    local finish = Records.finish_mission
    Records.finish_mission = function(self, completed, victory, ...)
        local m = self.mission; local before = self.data.run_sequence or 0
        local result = finish(self, completed, victory, ...)
        if result and m and m.context and m.context.difficulty ~= "psykhanium" and live_tracker(self) and next(handlers) then
            local now = self.data.run_sequence or 0; local saved = now > before and not (storage and storage.unavailable)
            fire("mission_end", function()
                local info = about(m.context)
                info.victory = victory == true
                info.saved = saved
                info.id = (self == tracker or self == solo_tracker) and saved and now or nil
                return info
            end)
        end
        return result
    end

    function mod.io_public.on(event, fn)
        if not mod.io_current() then return nil, "stale" end
        if not EVENTS[event] then return nil, "unknown event" end
        if type(fn) ~= "function" then return nil, "not a function" end
        next_handle = next_handle + 1; handlers[next_handle] = { event = event, fn = fn }
        return next_handle
    end
    function mod.io_public.off(handle)
        if not mod.io_current() then return nil, "stale" end
        if handlers[handle] then handlers[handle] = nil; return true end
        return false
    end

    -- ##### Revision
    -- Two numbers that only go up: the first when anything the live calls read has changed since it was last asked, the second
    -- when the finished matches have. Reading them allocates nothing, so a script can ask every frame and rebuild only on a change.
    local live_revision, history_revision, last = 0, 0, {}
    local function weak() return setmetatable({}, { __mode = "k" }) end
    local seen_name, seen_class, seen_personal, seen_present, seen_left = weak(), weak(), weak(), weak(), weak()
    local function differs(slot, value) if last[slot] ~= value then last[slot] = value; return true end return false end
    function mod.io_public.revision()
        if not mod.io_current() then return nil, "stale" end
        local t = api.tracker(); local m = t.mission
        local changed = differs(1, m)
        local dealt, kills, roster, present, left, who, hits = 0, 0, 0, 0, 0, false, 0
        if m and m.context and collectors then
            local team, party = collectors:live_squad(m)
            for _, p in pairs(team and team.members or EMPTY) do for _, groups in pairs(p.groups or EMPTY) do for _, b in pairs(groups) do dealt = dealt + (b.reported or 0) end end
                if p.hits then hits = hits + (p.hits.weakspot or 0) + (p.hits.critical or 0) end end
            for _, p in pairs(party and party.members or EMPTY) do kills = kills + (p.kills and p.kills.total or 0) end
            -- a name or class can arrive after the row does, so each row's are kept to compare against
            for _, p in pairs(m.context.operative_roster or EMPTY) do roster = roster + 1; if p.present then present = present + 1 end; if p.left then left = left + 1 end
                if seen_name[p] ~= p.name or seen_class[p] ~= p.class or seen_personal[p] ~= p.personal or seen_present[p] ~= p.present or seen_left[p] ~= p.left then
                    seen_name[p], seen_class[p], seen_personal[p], seen_present[p], seen_left[p] = p.name, p.class, p.personal, p.present, p.left; who = true end end
        end
        local inc = m and m.incidents; local ti, pi, cur = inc and inc.team, inc and inc.personal, t.current
        if differs(2, dealt) then changed = true end;if differs(3, kills) then changed = true end
        if differs(4, roster) then changed = true end;if differs(5, present) then changed = true end
        if differs(6, m and type(m.kills) == "number" and m.kills or 0) then changed = true end
        if differs(7, ti and ti.downs or 0) then changed = true end;if differs(8, ti and ti.deaths or 0) then changed = true end
        if differs(9, pi and pi.downs or 0) then changed = true end;if differs(10, pi and pi.deaths or 0) then changed = true end
        if differs(11, cur and cur.head_combined or 0) then changed = true end;if differs(12, cur and cur.head_melee or 0) then changed = true end
        if differs(13, cur and cur.head_ranged or 0) then changed = true end;if differs(14, cur and cur.kills or 0) then changed = true end
        if differs(15, cur and cur.dodges or 0) then changed = true end
        if differs(16, left) then changed = true end;if who then changed = true end;if differs(18, hits) then changed = true end
        if changed then live_revision = live_revision + 1 end
        local d = tracker.data
        -- a recount, Rebuild, Import or Restore lands a new data table
        local h1, h2, h3, h4, h5 = differs(30, #(d.run_history or EMPTY)), differs(31, d.run_sequence or 0), differs(32, d.history_policy_revision or 0), differs(33, mod.io_times_revision or 0), differs(34, d)
        -- the history's times are worked out on the Boss timing setting, so changing it is a new history to a reader
        local h6, h7 = differs(35, mod.io_history_touched or 0), differs(36, mod.io_display_options and mod.io_display_options().boss_map_timing == true)
        if h1 or h2 or h3 or h4 or h5 or h6 or h7 then history_revision = history_revision + 1 end
        return live_revision, history_revision
    end

    -- the display names the pages use, for scripts that show them
    function mod.io_public.names()
        if not mod.io_current() then return nil, "stale" end
        local out = { armour = {}, category = {}, class = {} }
        for k, v in pairs(ARMOURS) do out.armour[k] = v end
        for k, v in pairs(CATEGORIES) do out.category[k] = v end
        for k, v in pairs(CLASSES) do out.class[k] = v end
        return out
    end

    -- Active mission context, or a table saying no mission is under way, written into out with every field set or cleared.
    local function fill_mission(out)
        local m = api.tracker().mission
        if not m or not m.context then
            out.active, out.in_hub = false, api.in_hub() == true
            out.training, out.solo, out.name, out.display_name, out.difficulty, out.mode, out.patch, out.full, out.tracked_seconds = nil, nil, nil, nil, nil, nil, nil, nil, nil
            return out
        end
        local c = m.context
        out.active, out.in_hub = true, false
        out.training, out.solo = mod.io_is_training(), mod.io_is_solo() == true
        out.name, out.display_name = c.mission_name, c.mission_display_name
        out.difficulty, out.mode, out.patch = c.difficulty, c.mode, c.patch
        out.full = m.full ~= false
        out.tracked_seconds = collectors and collectors:tracked_seconds() or nil
        return out
    end
    function mod.io_public.mission()
        if not mod.io_current() then return nil, "stale" end
        return fill_mission({})
    end

    -- One operative's damage this mission. player: character id, player object
    -- or unit; nil/true means the local player.
    -- opts: { overkill = true } reads reported instead of useful;
    -- { category = "melee" }; { armour = "armored" }.
    function mod.io_public.player_damage(player, opts)
        if type(opts) ~= "table" then opts = nil end
        local m, why = live_mission()
        if not m then return nil, why end
        local category = opts and opts.category or "total"
        local armour = opts and opts.armour
        if not CATEGORIES[category] then return nil, "unknown category" end
        if armour ~= nil and not ARMOURS[armour] then return nil, "unknown armour" end
        -- boss damage is kept as one figure, not split by armour
        if armour ~= nil and category == "boss" then return nil, "unsupported" end
        local team
        team, why = live_team(m)
        if not team then return nil, why end
        local id = resolve_id(player)
        if not id and (player == nil or player == true) then id = personal_id(m, team) end
        if not id or id == "unknown_operative" or not (in_roster(m, id) or team.members and team.members[id]) then
            return { reported = 0, useful = 0, overkill = 0, unknown = 0, share = 0, found = false }
        end
        local field = opts and opts.overkill and "reported" or "useful"
        local mine = TeamDamage.summary(team, id, category, armour)
        local all = TeamDamage.summary(team, nil, category, armour)
        local value = mine[field] or 0
        return {
            reported = mine.reported or 0, useful = mine.useful or 0,
            overkill = mine.overkill or 0, unknown = mine.unknown or 0,
            share = (all[field] or 0) > 0 and value / all[field] or 0,
            found = true,
        }
    end

    -- Character id of the local player, as this mod understands it, so a
    -- consumer can check its own "who is me" mapping instead of assuming slot 1.
    function mod.io_public.whoami()
        local m, why = live_mission()
        if not m then return nil, why end
        local id = personal_id(m, (live_team(m)))
        if id then return id end
        return nil, "local player not in the squad yet"
    end

    -- Who is in this mission, identity fields stripped.
    -- The local player's runs in progress, as the Streaks page counts them.
    function mod.io_public.streaks()
        local m, why = live_mission()
        if not m then return nil, why end
        local t = api.tracker(); local cur = t.current or EMPTY; local c = m.context
        -- read in place: the tracker's own lookup would make the entry it looks for
        local s = t.data.class_mode_streaks; s = s and s[c.patch]; s = s and s[Private.mode(c)]; s = s and s[c.class]
        return {
            headshots = cur.head_combined or 0, melee_headshots = cur.head_melee or 0, ranged_headshots = cur.head_ranged or 0,
            kills = cur.kills or 0, dodges = cur.dodges or 0,
            kills_without_a_down = s and s.current and s.current.kill_run or 0,
        }
    end

    function mod.io_public.roster()
        local m, why = live_mission()
        if not m then return nil, why end
        local out = {}
        for id, p in pairs(m.context.operative_roster or {}) do
            out[tostring(id)] = {
                name = p.name, class = p.class,
                personal = is_me(m, tostring(id), p),
                present = p.present == true, left = p.left == true,
            }
        end
        return out
    end

    -- Every operative in the mission as a render-ready row, plus kills.
    function mod.io_public.squad(opts)
        if type(opts) ~= "table" then opts = nil end
        local m, why = live_mission()
        if not m then return nil, why end
        local team, party = collectors:live_squad(m)
        if type(team) ~= "table" then return nil, "not yet counted" end
        local field = opts and opts.overkill and "reported" or "useful"
        local total = TeamDamage.summary(team, nil, "total")[field] or 0
        local own = m.kill_categories or {}
        local counts = Records.incident_counts(m)
        local c = m.context
        local roster = c.operative_roster or {}
        -- before the roster's first sample the local player is a row on their own, as on the scoreboard
        if not next(roster) and c.character then roster = { [tostring(c.character)] = { name = c.character_name, class = c.class, personal = true } } end
        local rows = {}
        for id, p in pairs(roster) do
            id = tostring(id)
            local bucket = TeamDamage.summary(team, id, "total")
            local member = party and party.members and party.members[id] or {}
            local kills = member.kills or {}
            local hits = team.members and team.members[id] and team.members[id].hits
            local row = {
                id = id, name = p.name, class = p.class,
                personal = is_me(m, id, p), left = p.left == true,
                damage = {
                    reported = bucket.reported or 0, useful = bucket.useful or 0,
                    overkill = bucket.overkill or 0, unknown = bucket.unknown or 0,
                    share = total > 0 and (bucket[field] or 0) / total or 0,
                    boss = TeamDamage.summary(team, id, "boss")[field] or 0,
                },
                kills = {
                    total = kills.total or 0, boss = kills.boss or 0,
                    elite = kills.elite or 0, special = kills.special or 0,
                    lesser = (kills.horde_melee or 0) + (kills.horde_ranged or 0),
                    melee = (kills.trash_fixed_melee or 0) + (kills.elite_melee or 0),
                    ranged = (kills.trash_fixed_ranged or 0) + (kills.elite_ranged or 0),
                },
                hits = { weakspot = hits and hits.weakspot or 0, critical = hits and hits.critical or 0 },
            }
            -- the local player's kills are This Mission's own count, as the scoreboard shows them; the Psykhanium keeps no such count
            if row.personal then
                local k = row.kills
                if type(m.kills) == "number" and c.difficulty ~= "psykhanium" then k.total = m.kills end
                k.boss, k.elite, k.special = own.boss or k.boss, own.elite or k.elite, own.special or k.special
                if own.horde_melee or own.horde_ranged then k.lesser = (own.horde_melee or 0) + (own.horde_ranged or 0) end
            end
            local inc = row.personal and counts.personal or counts.members and counts.members[id] and counts.members[id].counts or {}
            row.downs, row.deaths = inc.downs or 0, inc.deaths or 0
            rows[#rows + 1] = row
        end
        table.sort(rows, function(a, b)
            if a.personal ~= b.personal then return a.personal end
            if a.damage[field] ~= b.damage[field] then return a.damage[field] > b.damage[field] end
            return a.id < b.id
        end)
        return rows
    end

    -- a match's damage figures; a squad table with no row of yours means you dealt none, which is 0, but damage dealt with none of it
    -- known to have landed is unknown, yours and the squad's alike
    local function damage_of(r)
        local own_useful, team_useful = Records.run_useful(r)
        local own, team, reported = Records.run_damage_info(r)
        local own_reported = reported ~= nil and own or nil
        if team_useful ~= nil then own_reported = own_reported or 0; if own_reported == 0 then own_useful = own_useful or 0 end end
        if team_useful == 0 and (team or type(r.imported) == "table" and 1 or 0) > 0 then team_useful = nil end
        return own_useful, team_useful, own_reported
    end

    -- a match's time as the pages give it: the server's ahead of the clock, and a clock win timed on the basis Settings has now
    local Times
    local function seconds_of(r)
        Times = Times or mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/mission_times")
        -- only a win is re-timed on the basis; a loss keeps its time as saved
        local t
        if r.victory then t = Times.clear(r, Times.basis(mod)) else t = Times.completion(r) end
        -- an imported match's estimate is never given here, whatever Imported Matches Count For Records says
        if not t or t.source == Times.ESTIMATE then return nil end
        return t.seconds
    end

    -- a kind the match kept no count of is unknown, not 0; only DOPAMINE leaves out one it lacks, the rest leave out one with no kills
    local function kind_of(r, k, id)
        local n = type(k) == "table" and k[id]
        if n then return n end
        if type(k) == "table" and not (type(r.imported) == "table" and r.imported.from == "dopamine") or r.kills == 0 then return 0 end
        return nil
    end

    -- a finished match as a list shows it, from what the match keeps in memory, so a list of every match reads nothing from disk
    local function slim(r)
        local c, k = r.context or {}, r.kill_categories
        local own_useful, team_useful, own_reported = damage_of(r)
        local total = type(r.kills) == "number" and r.kills or nil
        -- a character never known is not given as the account id it is filed under
        local me = c.character ~= nil and tostring(c.character) or nil
        local row = me and type(c.operative_roster) == "table" and c.operative_roster[me]
        if type(row) == "table" and row.account_id ~= nil and tostring(row.account_id) == me then me = nil end
        return {
            id = r.id, victory = r.victory, full = r.full ~= false, run_kind = r.run_kind, started_at = r.started_at,
            seconds = seconds_of(r), imported = type(r.imported) == "table",
            mission = c.mission_name, display_name = c.mission_display_name, difficulty = c.difficulty, mode = c.mode, patch = c.patch,
            class = c.class, character = me, character_name = c.character_name,
            kills = { total = total, elite = kind_of(r, k, "elite"), special = kind_of(r, k, "special"), boss = kind_of(r, k, "boss") },
            damage = { own_useful = own_useful, team_useful = team_useful, own_reported = own_reported },
        }
    end

    -- Finished missions, newest first, a page at a time: opts.from counts from the newest (1 is the newest), opts.count how many;
    -- with neither, every one. Each match is a small copy of its own; history_match gives one in full.
    function mod.io_public.history(opts)
        if not mod.io_current() then return nil, "stale" end
        if type(opts) ~= "table" then opts = nil end
        local from = math.max(1, math.floor(tonumber(opts and opts.from) or 1))
        local count = opts and opts.count ~= nil and math.max(0, math.floor(tonumber(opts.count) or 0)) or math.huge
        local runs = tracker.data.run_history or {}
        local out = { total = 0, excluded = 0, matches = {} }
        for i = #runs, 1, -1 do local r = runs[i]
            if FrontendContract.accepted(r) then out.total = out.total + 1
                if out.total >= from and #out.matches < count then out.matches[#out.matches + 1] = slim(r) end
            else out.excluded = out.excluded + 1 end
        end
        return out
    end

    -- One finished mission in full, as the frontend contract shapes it; reads that match's file alone.
    function mod.io_public.history_match(run_id)
        if not mod.io_current() then return nil, "stale" end
        local run = find_run(run_id)
        if not run then return nil, "no such match" end
        if not FrontendContract.accepted(run) then return nil, "excluded" end
        local ok, built = pcall(FrontendContract.build, { run })
        if not ok or not built.matches[1] then return nil, "unreadable match" end
        local row = built.matches[1]
        local map = accounts(row); scrub(row); swap(row, map)
        return row
    end

    -- One finished mission's damage figures, by id, with the acceptance test history() uses.
    function mod.io_public.run_damage(run_id)
        if not mod.io_current() then return nil, "stale" end
        local run = find_run(run_id)
        if not run then return nil, "no such match" end
        local own_useful, team_useful, own_reported = damage_of(run)
        local countable = FrontendContract.accepted(run)
        return {
            own_useful = own_useful, team_useful = team_useful, own_reported = own_reported,
            run_kind = run.run_kind,
            excluded = not countable or nil,
            countable = countable,
        }
    end

    -- ##### Readers
    -- One mod's own way in: the same calls, each handing back the table it built last time until revision() moves, so a script can
    -- ask every frame and make no garbage. Each reader keeps its own tables, so what one mod does to them reaches no other mod.
    local ME, NOBODY, NONE, REV, ORDER = {}, {}, {}, {}, {}
    -- a key a table can be filed under: not nil, and not NaN, which is not even equal to itself
    local function fileable(k) return k ~= nil and k == k end
    function mod.io_public.reader()
        if not mod.io_current() then return nil, "stale" end
        local P = mod.io_public
        local R, live, past, at_mission, ms, names = {}, {}, {}, nil, nil, nil
        -- store[a][b], each made once and kept, so a change of revision makes no new tables
        local function shelf(store, a, b)
            local s = store[a]; if not s then s = {}; store[a] = s end
            if b == nil then return s end
            local t = s[b]; if not t then t = {}; s[b] = t end
            return t
        end
        -- the table answer kept under key while rev is the revision it was built at; a nil and its reason are never kept, and a
        -- shelf with a cap keeps that many answers, the oldest going first
        local function asked(s, key)
            local order = s[ORDER]; if not order then order = {}; s[ORDER] = order end
            for i = #order, 1, -1 do if order[i] == key then table.remove(order, i); break end end
            order[#order + 1] = key
            return order
        end
        local function keep(s, key, rev, cap, fn, a, b)
            local revs = s[REV]; if not revs then revs = {}; s[REV] = revs end
            if revs[key] == rev then local v = s[key]; if v ~= nil then if cap then asked(s, key) end; return v end end
            local r, why = fn(a, b)
            if type(r) ~= "table" then return r, why end
            if cap then local order = asked(s, key); if #order > cap then local old = table.remove(order, 1); s[old], revs[old] = nil, nil end end
            s[key], revs[key] = r, rev
            return r, why
        end
        -- the live revision while the live calls can answer, else nil, and the plain call gives its own reason; a new mission lets
        -- go of the players who are not in it
        local function live_rev()
            local m = live_mission(); if not m then return nil end
            if m ~= at_mission then at_mission = m
                local roster, kept = m.context.operative_roster or EMPTY, live.player_damage
                for id in pairs(kept or EMPTY) do if id ~= ME and id ~= NOBODY and roster[id] == nil then kept[id] = nil end end
            end
            return (P.revision())
        end
        local function past_rev() local l, h = P.revision(); if l == nil then return nil end; return h end
        function R.revision() return P.revision() end
        function R.whoami() return P.whoami() end
        function R.names()
            if not mod.io_current() then return nil, "stale" end
            names = names or P.names(); return names
        end
        -- the same table every time, brought up to date as it is asked for, since its tracked_seconds counts up between revisions
        function R.mission()
            if not mod.io_current() then return nil, "stale" end
            ms = ms or {}; return fill_mission(ms)
        end
        function R.squad(opts)
            local rev = live_rev(); if not rev then return P.squad(opts) end
            return keep(shelf(live, "squad"), type(opts) == "table" and opts.overkill and "reported" or "useful", rev, nil, P.squad, opts)
        end
        function R.roster() local rev = live_rev(); if not rev then return P.roster() end;return keep(shelf(live, "roster"), 1, rev, nil, P.roster) end
        function R.streaks() local rev = live_rev(); if not rev then return P.streaks() end;return keep(shelf(live, "streaks"), 1, rev, nil, P.streaks) end
        function R.player_damage(player, opts)
            local rev = live_rev(); if not rev then return P.player_damage(player, opts) end
            local o = type(opts) == "table" and opts or nil
            local id = resolve_id(player) or (player == nil or player == true) and ME or NOBODY
            -- read as the plain call reads them: a false armour is an armour of its own, which it refuses
            local cat, arm = o and o.category or "total", o and o.armour
            if arm == nil then arm = NONE end
            if not (fileable(cat) and fileable(arm)) then return P.player_damage(player, opts) end
            return keep(shelf(shelf(live, "player_damage", id), cat, arm), o and o.overkill and "reported" or "useful", rev, nil, P.player_damage, player, opts)
        end
        function R.history(opts)
            local rev = past_rev(); if not rev then return P.history(opts) end
            local o = type(opts) == "table" and opts or nil
            local from = math.max(1, math.floor(tonumber(o and o.from) or 1))
            local count = o and o.count ~= nil and math.max(0, math.floor(tonumber(o.count) or 0)) or -1
            if not (fileable(from) and fileable(count)) then return P.history(opts) end
            return keep(shelf(past, "history"), from .. ":" .. count, rev, 16, P.history, opts)
        end
        -- full matches are large, so a reader keeps its last few
        function R.history_match(run_id) local rev = past_rev(); if not rev then return P.history_match(run_id) end;return keep(shelf(past, "history_match"), tostring(run_id), rev, 8, P.history_match, run_id) end
        function R.run_damage(run_id) local rev = past_rev(); if not rev then return P.run_damage(run_id) end;return keep(shelf(past, "run_damage"), tostring(run_id), rev, 64, P.run_damage, run_id) end
        return R
    end
end
part("Scoreboard",function()mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/scoreboard_hud")(mod,collectors,api)end)
part("Mission timer",function()mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/mission_timer_hud")(mod,collectors,mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/mission_times"))end)
part("Social fetches",function()mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/social_fetches")(mod)end)
-- The screens I/O adds to, each left out if it fails to load; Scoreboard and Tracker are scoreboard_hud's, so their entries only name them.
mod.io_screens={scoreboard={id="scoreboard",name="Scoreboard",place="Mission",icon="scoreboard",rows={
 {key="hide_game_scoreboard",label="Remove Game's Scoreboard",help="Remove the game's own end of mission scoreboard and prompt.",kind="toggle",default=true}}},tracker={id="tracker",name="Tracker",place="Mission",icon="speed",rows={}}}
do
 local function screen(id,path)local ok,m=pcall(function()return mod:io_dofile(path)(mod,api,collectors)end);if ok and m then mod.io_screens[id]=m else mod:error("I/O %s: %s",id,tostring(m))end end
 screen("charselect","InformationOverload/scripts/mods/InformationOverload/screen_charselect")
 screen("social","InformationOverload/scripts/mods/InformationOverload/screen_social")
 screen("board","InformationOverload/scripts/mods/InformationOverload/screen_board")
 screen("havoc","InformationOverload/scripts/mods/InformationOverload/screen_havoc")
 screen("endscreen","InformationOverload/scripts/mods/InformationOverload/screen_endscreen")
end
mod.io_api = api
save(true) -- Repair confirmed saved segment pairs before the first dashboard view.
-- after a mods reload a popup still up belongs to the old load, so its answers do nothing
function mod.io_current()return get_mod("information_overload")==mod end
local HistoryDeletion=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/history_deletion")
-- deleting matches, Reset, Restore and Delete Backups wait while a Power DI import runs, as each would change the history or the backups its batches add to
local POWERDI_RUNNING="An import from other mods is running. Wait for it to finish or Abort it first."
local POWERDI_BUSY="Unavailable while an import from other mods runs."
-- SoloPlay's own matches and the Psykhanium's logs, which no backup holds; Match History's main matches go through io_delete_matches
mod.io_delete_match=function(id,source)
 if not mod.io_current()then return false end
 local solo_id=SoloPlayMatches.id(id);if solo_id then id,source=solo_id,"solo"end
 if source~="solo"and source~="logs"then return false,"Only SoloPlay matches and Psykhanium logs are deleted here."end
 if mod.io_powerdi_busy and mod.io_powerdi_busy()then return false,POWERDI_RUNNING end
 if busy()then
  return false,"Finish the current mission and resolve any pending result before deleting a match."
 end
 local target=source=="solo"and solo_store or psykhanium_logs
 local key=source=="solo"and "solo_records_v1"or "psykhanium_logs_v1"
 local updated,why=HistoryDeletion.prepare(Records,HistoryRecalculation,target.data,id,history_policy,source=="logs")
 if not updated then return false,why end
 local prior=target.data
 storage:set(key,updated)
 local unforget=HistoryDeletion.forget(storage,source,prior,updated)
 local ok=storage:flush()
 if not ok then storage:set(key,prior);unforget();return false,"The match could not be deleted because saving failed."end
 target.data=updated;target.blo_weapon_trackers={};target.dirty=false
 storage:release_details();return true
end
local HistoryImport=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/history_import")
local Backup=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/statistics_backup")
do
local job
-- Delete, Rebuild, Split and Restore count the statistics again a few milliseconds a frame, so a long history never holds the game. The first
-- slice runs in the call, so a short one is done as it returns. work(pause) gives what finish then saves in one frame, and done is told the
-- outcome. It starts again when what it reads changes, the third time in one go, and stops when a mission starts. Without done it is one call.
local RECOUNTING="Statistics are being counted again. Try again in a moment."
local recount
mod.io_recounting=function()return recount~=nil and RECOUNTING or nil end
local function recount_inputs()
 local out={rebuild_inputs(),tostring(tracker.data.friend_tracking_revision),storage.manifest and storage.manifest.revision or 0,storage.backups and #storage:backups()or 0}
 for _,d in ipairs({tracker.data,solo_store.data,psykhanium_logs.data})do out[#out+1]=tostring(d.run_sequence);out[#out+1]=#(d.run_history or {})end
 return table.concat(out,":")
end
local function recount_begin(r)
 r.data,r.policy,r.inputs=tracker.data,history_policy,recount_inputs()
 r.co=coroutine.create(function()return r.work(function()if r.stop and r.clock()>=r.stop then coroutine.yield()end end)end)
end
local function reason(e)return (tostring(e):gsub("^.-:%d+: ",""))end
mod.io_step_recount=function()
 local r=recount;if not r then return end
 if busy()then recount=nil;return r.done(false,"Finish the current mission first.")end
 if tracker.data~=r.data or history_policy~=r.policy or recount_inputs()~=r.inputs then r.tries=r.tries+1;recount_begin(r)end
 r.stop=r.clock and r.tries<3 and r.clock()+.006 or nil
 local ok,a,b,c=coroutine.resume(r.co)
 if ok and coroutine.status(r.co)~="dead"then return end
 if not ok then recount=nil;return r.done(false,reason(a))end
 recount=nil
 return r.done(r.finish(a,b,c))
end
mod.io_count_again=function(work,finish,done)
 if not done then local ok,a,b,c=pcall(work);if not ok then return false,reason(a)end;return finish(a,b,c)end
 local os=Mods and Mods.lua and Mods.lua.os;local r={work=work,finish=finish,done=done,clock=os and os.clock,tries=0};recount_begin(r);recount=r
 mod.io_step_recount()
 if recount==r then mod.io_notify("Counting statistics again.")end
end
-- a caller that gave done is told a refusal the same way
local function answer(done,...)if done then done(...)else return ... end end
-- Match History's Delete: the matches go in one rebuild, and the history they were in is kept as a backup in the same commit
mod.io_delete_matches=function(ids,done)
 if not mod.io_current()then return answer(done,false)end
 if mod.io_powerdi_busy and mod.io_powerdi_busy()then return answer(done,false,POWERDI_RUNNING)end
 if recount then return answer(done,false,RECOUNTING)end
 if busy()then return answer(done,false,"Finish the current mission and resolve any pending result before deleting matches.")end
 local unread=mod.io_baseline_held();if unread then return answer(done,false,unread)end
 -- SoloPlay's matches listed under Private leave SoloPlay's history, which no backup holds; they go first, so a failure there stops the rest
 local solo={};do local kept={};for _,id in ipairs(ids)do local n=SoloPlayMatches.id(id);if n then solo[#solo+1]=n else kept[#kept+1]=id end end;ids=kept end
 if solo[1]then local ok,why=mod.io_delete_match(solo,"solo");if not ids[1]or not ok then return answer(done,ok,why)end end
 local function failed(why)if solo[1]then return false,"The SoloPlay matches were deleted. "..why end;return false,why end
 return mod.io_count_again(function(pause)return HistoryDeletion.prepare(Records,HistoryRecalculation,tracker.data,ids,history_policy,false,history_baseline,pause)end,function(updated,baseline)
 if not updated then return failed(baseline)end
 local prior,old_baseline,old_friends=tracker.data,history_baseline,friend_summaries
 local backup,seq=Backup.deleted(storage,{lifetime=prior},os and os.date and os.date("%Y-%m-%d %H:%M:%S"),ids,solo[1]and" The other matches were not deleted."or nil)
 if backup==nil then return failed(seq)end
 -- a delete never lowers the counter: the backup holds every number it took, siblings and missing files included
 local hi=0;for _,id in ipairs(ids)do hi=math.max(hi,tonumber(id)or 0)end
 updated.run_sequence=math.max(prior.run_sequence or 0,updated.run_sequence or 0,hi)
 storage:set("lifetime_records_v1",updated)
 local psyk_done=psyk.stage(PsykSummary.counted(prior),PsykSummary.counted(updated))
 storage:set("history_baseline_v1",baseline);storage:set("friend_summaries_v1",{});local forget=HistoryDeletion.remember(storage,prior,updated)
 -- when each began, so another mod's copy of one never comes back once Delete Backups lets its backup go; a Restore still brings them back
 local untimed=HistoryDeletion.forget(storage,"deleted",prior,updated)
 local ok=storage:flush()
 if psyk_done then psyk_done(ok)end
 if not ok then
  storage:unstage();storage:set("lifetime_records_v1",prior);storage:set("history_baseline_v1",old_baseline);storage:set("friend_summaries_v1",old_friends);forget();untimed()
  return failed(solo[1]and "The other matches could not be deleted because saving failed."or "The matches could not be deleted because saving failed.")
 end
 tracker.data=updated;tracker.blo_weapon_trackers={};tracker.dirty=false
 history_baseline=baseline;segment_checked_sequence=updated.run_sequence or 0
 friend_summaries={};friend_signature=nil;friend_people=nil;mod.io_friend_stats();storage:flush()
 storage:release_details()
 return true
 end,done and function(ok,why)if not ok and why=="Finish the current mission first."then return done(failed("Finish the current mission and resolve any pending result before deleting matches."))end;done(ok,why)end)
end
-- a player tracked or untracked while a long job ran stays as the player left them, and saves next
local function keep_tracking(updated)
 local live=tracker.data;local kept=live~=updated and live.friend_tracking_revision~=updated.friend_tracking_revision
 if kept then updated.friend_tracking=live.friend_tracking;updated.friend_tracking_revision=live.friend_tracking_revision end
 return kept
end
-- One frame: an import's backup of the history it adds to lands in the same commit as the history with them.
-- Import I/O Match History passes {merged,n}: its backup names the matches it adds by number.
-- A Power DI import passes {sessions,known}: its backup names the sessions it adds, and the list of imported sessions lands in the same commit.
local function commit(updated,baseline,import)
 local unread=mod.io_baseline_held();if unread then return false,unread end
 local old,old_baseline,old_friends=tracker.data,history_baseline,friend_summaries
 local backup
 local pdi=import and import.sessions and import or nil;local old_known
 if pdi then
  local seq
  -- a later batch of the same import adds to the backup its first batch made
  if pdi.extend then backup=Backup.powerdi_more(storage,pdi.extend,pdi.sessions)end
  -- a new backup names this batch's first mission, so a mark to pick up names it too
  if backup==nil and pdi.known and pdi.known.resume then pdi.known.resume={first=pdi.sessions[1]}end
  if backup==nil then backup,seq=Backup.powerdi(storage,{lifetime=old},os and os.date and os.date("%Y-%m-%d %H:%M:%S"),pdi.sessions)end
  if backup==nil then return false,seq end
  old_known=storage:get(Backup.POWERDI);storage:set(Backup.POWERDI,pdi.known)
 elseif import then
  local seq;backup,seq=Backup.import(storage,{lifetime=old},os and os.date and os.date("%Y-%m-%d %H:%M:%S"),import.merged,import.n)
  if backup==nil then return false,seq end
 end
 -- an import carries the counter on from the highest number anything still holds, so numbers a restore took back out are given again;
 -- any other commit keeps every number it has used
 if import then updated.run_sequence=math.max(updated.run_sequence or 0,Backup.top(storage,updated,baseline))
 else updated.run_sequence=math.max(updated.run_sequence or 0,Backup.floor(storage,"lifetime"))end
 local cleared={}
 storage:set("lifetime_records_v1",updated);storage:set("history_baseline_v1",baseline);storage:set("friend_summaries_v1",cleared)
 -- memory follows the catalog the moment it commits; a held commit does it from inside the save, before the save's next pause
 local followed=false
 local function follow()followed=true
  local kept=keep_tracking(updated)
  tracker.data=updated;tracker.blo_weapon_trackers={};tracker.dirty=kept;history_baseline=baseline;segment_checked_sequence=updated.run_sequence or 0
  friend_summaries={};friend_signature=nil;friend_people=nil;follow_policy(updated,function()storage:pause(true)end)
 end
 if storage.job and storage.job.hold then storage.job.on_commit=follow end
 local committed=storage:flush()
 if storage.job and storage.job.hold then storage.job.on_commit=nil end
 -- once memory followed, the catalog took it, whatever the save's tidying after said
 committed=committed or followed
 -- what it set goes back, but not what something else set while a held commit ran over frames
 if not committed then if import then storage:unstage()end;local function back(key,mine,was)if storage:get(key)==mine then storage:set(key,was)end end
  if pdi then back(Backup.POWERDI,pdi.known,old_known)end;back("lifetime_records_v1",updated,old);back("history_baseline_v1",baseline,old_baseline);back("friend_summaries_v1",cleared,old_friends);return false,"Statistics could not be saved."end
 if not followed then follow()end
 -- past its catalog commit a held commit stands, so a fault in the tidying after is logged rather than reported as a failure
 -- a tracking change kept by the follow goes in its flush
 local function tidy_up()storage:pause();if tracker.dirty then storage:set("lifetime_records_v1",tracker.data);tracker.dirty=false;tracker.saves=(tracker.saves or 0)+1 end;mod.io_friend_stats();psyk.drop();storage:flush()end
 if storage.job and storage.job.hold then local done,err=storage:try(tidy_up);if not done and mod.info then mod:info("I/O commit: after its catalog committed: %s",tostring(err))end else tidy_up()end
 storage:release_details()
 if pdi or not import then return true end
 return true,(import.n>0 and Backup.matches(import.n).." imported."or "Only matches that Match History does not show were imported.")..HistoryImport.left_out(import.left,import.copies)
end
local NOTHING_NEW="Nothing new to import."
-- the folder's matches this PC holds in no history or backup, added to a copy of its history; nil and the files and copies left out when none are new
local function merge_folder(data,pause)
 local folder,left,copies=HistoryImport.read(storage,pause)
 -- an older build's matches come in as a launch on this build would have left them: its private games counted, its Mortis Trials as Trials.
 -- A match that kept its game version was saved after private games began to count, so one kept as data only was meant to be
 local old={};for _,run in ipairs(folder)do if run.game_version==nil then old[#old+1]=run end end
 Private.migrate({run_history=old});mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/mortis_trials").repair({run_history=folder})
 local bad;folder,bad=HistoryImport.sift(Records,HistoryRecalculation,MissionSegments,folder,pause);left=left+bad
 if not folder[1]then error("The Import folder holds no saved matches."..HistoryImport.left_out(left,copies),0)end
 local merged,ids,n=HistoryImport.merge(storage,folder,data.run_history,Backup.top(storage,data,history_baseline),pause,solo_store.data and solo_store.data.run_history)
 if not merged then return nil,left,copies end
 local Split=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/patch_split")
 local copy={};for k,v in pairs(data)do copy[k]=v end;copy.run_history=merged;Split.join(copy,ids,{game_patch(),patch_control and select(2,patch_control.state())or nil},pause);Split.adopt(copy,ids,Patch.older,pause,game_patch())
 return copy,{merged=ids,n=n,left=left,copies=copies}
end
local PowerDI
-- Rebuild Statistics; Import I/O Match History runs only over frames, through io_start_history_import
mod.io_reconstruct_history=function(done)
 if job then return answer(done,false,"Import already running.")end
 if recount then return answer(done,false,RECOUNTING)end
 if PowerDI and PowerDI.busy()then return answer(done,false,POWERDI_BUSY)end
 if busy()then return answer(done,false,"Finish the current mission first.")end
 local unread=mod.io_baseline_held();if unread then return answer(done,false,unread)end
 return mod.io_count_again(function(pause)return HistoryImport.rebuild(Records,HistoryRecalculation,tracker.data,history_policy,MissionSegments,history_baseline,pause,true)end,commit,done)
end
-- Split Patch Records: after a No to the new patch popup, the matches from the day it came out move to it and every record is counted again
local PatchSplit=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/patch_split")
-- the new patch, the day it came out as Settings names it or nil, and the old patch, while a newer one was answered No
function mod.io_patch_split_offer()
 if not patch_control then return nil end;local old,new,at=patch_control.state()
 if not (old and new and old~=new and Patch.older(old,new))then return nil end
 return new,PatchSplit.day(at or PatchSplit.released(new)),old
end
mod.io_split_patch=function(done)
 if job then return answer(done,false,"Import already running.")end
 if recount then return answer(done,false,RECOUNTING)end
 if PowerDI and PowerDI.busy()then return answer(done,false,POWERDI_BUSY)end
 if busy()then return answer(done,false,"Finish the current mission first.")end
 local unread=mod.io_baseline_held();if unread then return answer(done,false,unread)end
 local old,new,at=patch_control.state()
 if not (old and new and old~=new and Patch.older(old,new))then return answer(done,false,"There is no newer patch to split off.")end
 return mod.io_count_again(function(pause)
  local copy,moved=PatchSplit.plan(tracker.data,at or PatchSplit.released(new),old,new,Patch.policy(old,new),Patch.older)
  -- a moved match is written again from its file, so one that cannot be read, or lacks a detail, leaves everything as it was
  for i,run in ipairs(copy.run_history)do if run~=tracker.data.run_history[i]then
   if pause then pause()end;assert(storage:rewritable(run,pause),"Missing match file")end end
  local updated,baseline=HistoryImport.rebuild(Records,HistoryRecalculation,copy,history_policy,MissionSegments,history_baseline,pause,true)
  return updated,baseline,moved
 end,function(updated,baseline,moved)
  local ok,why=commit(updated,baseline)
  if not ok then return false,why end
  patch_control.take(new)
  return true,moved
 end,done)
end
local function now()return slow_trace.start()or 0 end
local function begin(started)
 local data=tracker.data
 local active={data=data,sequence=data.run_sequence,revision=data.history_policy_revision,policy=history_policy,
  started=started,stage="read",slices=0,read=0,rebuild=0,peak=0,over=0}
 active.thread=coroutine.create(function()
  local function pause()if now()-active.slice_start>=3 then coroutine.yield()end end
  local copy,added,copies=merge_folder(data,pause)
  if not copy then active.left,active.copies=added,copies;return nil end
  active.added,active.matches=added,added.n
  active.stage="rebuild"
  coroutine.yield()
  return HistoryImport.rebuild(Records,HistoryRecalculation,copy,active.policy,MissionSegments,history_baseline,pause)
 end)
 return active
end
mod.io_start_history_import=function()
 if job then return false,"Import already running."end
 if recount then return false,RECOUNTING end
 if PowerDI and PowerDI.busy()then return false,POWERDI_BUSY end
 if busy()then return false,"Finish the current mission first."end
 local unread=mod.io_baseline_held();if unread then return false,unread end
 job=begin(now())
 return true
end
mod.io_step_history_import=function()
 local active=job
 if not active then return end
 -- the hub replay rebuilds the same matches, so an import waits for it and starts again on what it gives
 if mod:is_enabled()and not busy()then
  if rebuild_job then return end
  local d=active.data;while replayed[d]and d~=tracker.data do d=replayed[d]end
  -- and a rejoin merged or a Counting change edits the matches in place, so it starts again on those too
  if d==tracker.data and history_policy==active.policy and (d~=active.data or d.run_sequence==active.sequence and d.history_policy_revision~=active.revision)then active=begin(active.started);job=active end
 end
 if not mod:is_enabled()or busy()or tracker.data~=active.data or tracker.data.run_sequence~=active.sequence
  or tracker.data.history_policy_revision~=active.revision or history_policy~=active.policy then
  job=nil;mod.io_notify("Import cancelled.");return
 end
 active.slice_start=now()
 local stage=active.stage
 local ok,updated,baseline=coroutine.resume(active.thread)
 local spent=now()-active.slice_start
 active[stage]=active[stage]+spent;active.slices=active.slices+1;active.peak=math.max(active.peak,spent);if spent>3 then active.over=active.over+1 end
 if ok and coroutine.status(active.thread)~="dead"then return end
 job=nil
 local save_ms=0
 if ok and not updated then
  mod:info("Match History Import: complete, nothing new, %d slices, read %.1f ms, elapsed %.1f ms",active.slices,active.read,now()-active.started)
  mod.io_notify(NOTHING_NEW..HistoryImport.left_out(active.left,active.copies));return
 end
 if ok then
  local began=now()
  ok,updated=commit(updated,baseline,active.added)
  save_ms=now()-began
 end
 mod:info("Match History Import: %s, %d matches, %d slices, %d of them over 3 ms, read %.1f ms, rebuild %.1f ms, longest slice %.1f ms, save/finalize %.1f ms in one frame, elapsed %.1f ms",
  ok and "complete"or "failed",active.matches or 0,active.slices,active.over,active.read,active.rebuild,active.peak,save_ms,now()-active.started)
 if ok then mod.io_notify(updated or "Statistics rebuilt.")else mod.io_notify((tostring(updated):gsub("^.-:%d+: ","")))end
end
-- the bytes a commit wrote for the imported matches: their own files, and each patch's lines file shared out by its matches; nil when one was not written
local function written_for(sizes,sessions)
 local want,mine={}, {};for _,s in ipairs(sessions or {})do want[s]=true end
 for _,run in ipairs(tracker.data.run_history or {})do local s=type(run.imported)=="table"and run.imported.session;if s~=nil and want[s]then mine[tostring(run.id)]=true end end
 local entry=storage.manifest and storage.manifest.entries and storage.manifest.entries.lifetime_records_v1;if not entry then return nil end
 local total,count,ours,at=0,{},{},{}
 for _,d in ipairs(entry.history or {})do local p=tostring(d.patch);at[p]=(at[p]or 0)+1
  -- the file of lines that holds it: its patch's one, or the one of a long patch's that its place falls in
  local l=entry.history_lines and entry.history_lines[p];local per=l and type(l.blocks)=="table"and (tonumber(l.n)or 1)
  if per then l=l.blocks[math.ceil(at[p]/per)]end;local f=l and l.file
  if f then count[f]=(count[f]or 0)+1 end
  if mine[tostring(d.id)]then local n=sizes[d.file];if not n then return nil end;total=total+n;if f then ours[f]=(ours[f]or 0)+1 end end
 end
 for f,k in pairs(ours)do local n=sizes[f];if n then total=total+n*k/count[f]end end
 return math.floor(total+.5)
end
-- Import From Other Mods adds to the history rather than replacing it, rebuilt as Rebuild Statistics does and saved in one commit with its backup
PowerDI=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/power_di_import")({storage=storage,Backup=Backup,
 data=function()return tracker.data end,baseline=function()return history_baseline end,
 -- SoloPlay's matches, so another mod's copy of one I/O already has is not brought in
 solo=function()return solo_store.data end,
 current=function(d)while replayed[d]and d~=tracker.data do d=replayed[d]end;return d end,
 busy=busy,other=function()return job~=nil end,counting=mod.io_recounting,idle=function()return rebuild_job==nil end,held=function()return mod.io_baseline_held()end,
 enabled=function()return mod:is_enabled()end,policy=function()return history_policy end,
 trim=Saved.trim,
 -- the game's save folder, where Power DI's files sit, opened read-only to see which are still there; nil where it cannot be reached
 save_folder=function()local lua=Mods and Mods.lua;local io,os=lua and lua.io,lua and lua.os;local app=os and os.getenv and os.getenv("APPDATA")
  if not io or not io.open or type(app)~="string"or app==""then return nil end;local dir=app:gsub("\\","/").."/Fatshark/Darktide/"
  return function(name)return io.open(dir..name,"rb")end end,
 -- the other stats mods' saves, listed and read only from their own folders
 saves={list=function()local a=storage.a;return a and a.list_other and a.list_other()or {}end,read=function(path,limit)local a=storage.a;return a and a.read_other and a.read_other(path,limit)or nil end},
 -- the player's own account, which tells their figures from their teammates' in Scores and Scoreboard saves
 account=function()local ok,id=pcall(function()local p=Managers.player:local_player(1);return p and p:account_id()end);return ok and id or nil end,
 rebuild=function(d,pause)return HistoryImport.rebuild(Records,HistoryRecalculation,d,history_policy,MissionSegments,history_baseline,pause)end,
 commit=commit,notify=function(text)mod.io_notify(text)end,now=now,
 -- the same commit as a held storage job, stepped a few milliseconds a frame by the import, which is told what it wrote for the imported matches
 commit_begin=function(updated,baseline,import)local h={data=updated}
  h.job=storage:hold(function()h.ok,h.err=commit(updated,baseline,import);if h.ok then h.wrote=written_for(h.job.sizes or {},import.sessions)end;h.done=true end)
  return h end,
 info=function(...)if mod.info then mod:info(...)end end})
mod.io_powerdi_request=PowerDI.request
mod.io_powerdi_confirm=PowerDI.confirm
mod.io_powerdi_cancel=PowerDI.cancel
mod.io_powerdi_abort=PowerDI.abort
mod.io_powerdi_fault=PowerDI.fault
mod.io_powerdi_status=PowerDI.status
mod.io_powerdi_busy=PowerDI.busy
-- a Delete, Rebuild, Split, Restore or import counting over frames, which the tidy of older saves waits for: a match it put right after that
-- count had read it would leave the old figure in the records
mod.io_history_counting=function()return recount~=nil or job~=nil or PowerDI.busy()end
mod.io_powerdi_resumable=PowerDI.resumable
mod.io_powerdi_said=PowerDI.SAID
mod.io_powerdi_dismiss=PowerDI.dismiss
mod.io_powerdi_leave=PowerDI.leave
mod.io_step_powerdi=PowerDI.step
mod.io_powerdi_release=PowerDI.release
-- SoloPlay's own matches move into the main history once, in the Mourningstar with nothing else saving or reading the history: a held save a
-- few milliseconds a frame, each match's file copied a part at a time into the main history's folder. They go up to SoloMove.BATCH a commit,
-- the next batch on a later frame, so what a save holds never grows with the history; the first batch keeps the two histories as a backup in
-- its commit and each later one adds its numbers to it, so one Restore undoes the whole move. A crash between batches leaves the rest in
-- SoloPlay's history, moved at the next launch. The statistics count them in the hub's own rebuild after.
local SoloMove=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/solo_move")
local moving,move_tries,move_off,move_counted
-- a match whose file is there but cannot be copied stays in SoloPlay's own history, out of the move
local move_skip=setmetatable({},{__mode="k"})
local function move_solo(h)
 local old,old_solo=tracker.data,solo_store.data
 local was,before=storage:get(SoloMove.MOVING),storage:get(SoloMove.KEY)
 local skip,stay=move_skip,SoloMove.stays(before);if stay then skip={};for _,run in ipairs(old_solo.run_history)do skip[run]=move_skip[run]or stay[run.id]end end;local plan=SoloMove.plan(old_solo,Backup.top(storage,old,history_baseline),skip)
 local n=#plan.runs;local total=(type(was)=="table"and tonumber(was.moved)or 0)+n
 local backup=n>0 and type(was)=="table"and Backup.solo_more(storage,was,plan.ids,n)or nil
 if n>0 and not backup then local err
  backup,err=Backup.solo(storage,{lifetime=old,solo=old_solo},os and os.date and os.date("%Y-%m-%d %H:%M:%S"),plan.ids,n)
  if not backup then return false,err end
 end
 h.from={};for _,run in ipairs(plan.runs)do local mt=getmetatable(run);h.from[run]=mt and mt.io_file and mt.io_file()end
 -- what it set goes back, but not what something else set meanwhile
 local undo,updated,rest,mark,step,waits
 local function back(key,mine,before)if mine~=nil and storage:get(key)==mine then storage:set(key,before)end end
 h.back=function()if h.followed then return end;storage:unstage();if undo then undo()end
  back("lifetime_records_v1",updated,old);back("solo_records_v1",rest,old_solo);back(SoloMove.KEY,mark,before)
  if step then back(SoloMove.MOVING,step,was)elseif plan.last and was~=nil and storage:get(SoloMove.MOVING)==nil then storage:set(SoloMove.MOVING,was)end
  if waits~=nil and storage:get(SoloMove.WAITS)==nil then storage:set(SoloMove.WAITS,waits)end
 end
 undo=SoloMove.apply(plan)
 updated=old;rest=old_solo
 if n>0 then
  updated={};for k,v in pairs(old)do updated[k]=v end
  updated.run_history=SoloMove.history(old,plan,HistoryImport.order);updated.run_sequence=math.max(old.run_sequence or 0,plan.top)
  -- a SoloPlay match moved in after Split Patch Records goes to the patch the split gave its like
  local splits={};for _,e in ipairs(old.history_patch_carries or {})do if type(e)=="table"and e.split then splits[#splits+1]=e end end
  if splits[1]then local Split=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/patch_split");local moving={};for _,r in ipairs(plan.runs)do moving[r]=true end
   for i,r in ipairs(updated.run_history)do if moving[r]then local ok,x=pcall(function()local y=r;for _,e in ipairs(splits)do y=Split.again(y,e,Patch.older)end;return y end);if ok then updated.run_history[i]=x end end end end
  updated.history_policy_revision=(old.history_policy_revision or 0)+1;updated.history_cache_rebuild_required=true
  local taken={};for _,run in ipairs(plan.runs)do taken[run]=true end
  local left={};for _,run in ipairs(old_solo.run_history)do if not taken[run]then left[#left+1]=run end end
  if left[1]then rest={};for k,v in pairs(old_solo)do rest[k]=v end;rest.run_history=left
  else rest=Records.new().data;rest.run_history={};rest.run_sequence=old_solo.run_sequence;rest.private_mode_v1=true;rest.counted_entries=HistoryRecalculation.COUNTED end
  storage:set("lifetime_records_v1",updated);storage:set("solo_records_v1",rest)
 end
 -- marked done only with the last batch; until then the mark names the backup the later batches add to
 if plan.last then mark={moved=total+(before and tonumber(before.moved)or 0)};storage:set(SoloMove.KEY,mark);if was~=nil then storage:set(SoloMove.MOVING,nil)end
  waits=storage:get(SoloMove.WAITS);if waits~=nil then storage:set(SoloMove.WAITS,nil)end
 else step={made=backup.made,first=backup.merged[1],moved=total};storage:set(SoloMove.MOVING,step)end
 -- memory follows the catalog from inside the save, the moment it commits
 local function follow()h.followed=true
  if n==0 then return end
  local kept=keep_tracking(updated)
  tracker.data=updated;tracker.blo_weapon_trackers={};tracker.dirty=kept;solo_store.data=rest;solo_store.blo_weapon_trackers={};solo_store.dirty=false
  friend_signature=nil;friend_people=nil;follow_policy(updated,function()storage:pause(true)end)
 end
 -- every match moved has its own file in the main history before anything commits, or nothing does
 storage.job.check=function(manifest)
  local e=manifest.entries.lifetime_records_v1;local file={};for _,d in ipairs(e and e.history or {})do file[d.id]=d.file end
  local bad={};for _,run in ipairs(plan.runs)do local f=file[run.id];if not f or f==h.from[run]then bad[#bad+1]=run end end
  if bad[1]then h.bad=bad;return false,"A SoloPlay match file could not be copied."end;return true
 end
 storage.job.on_commit=follow
 local ok=storage:flush()
 storage.job.on_commit=nil;storage.job.check=nil
 if not (ok or h.followed)then return false,"Statistics could not be saved."end
 if not h.followed then follow()end
 storage:release_details();h.n=n;h.last=plan.last;return true
end
mod.io_step_solo_move=function()
 local h=moving
 if h then
  if not h.done and storage.job==h.job then
   -- a mission, the panel opened or I/O switched off stops it: before its commit nothing changed, past it the move stands
   if not mod:is_enabled()or busy()or mod.io_view_open or mod.io_confirm_open and mod.io_confirm_open()then storage:settle()else storage:step(.003)end
   if not h.done and storage.job==h.job then return end
  end
  moving=nil
  if h.ok then if mod.info then mod:info("I/O moved %d older SoloPlay matches into Match History",h.n or 0)end;return end
  -- a file there that could not be copied is left out and the rest go on the next frame; one not there waits for the next launch
  local skipped,gone=false,false
  for _,run in ipairs(h.bad or {})do local f=h.from and h.from[run];if f and storage.a.read(f)then move_skip[run]=true;skipped=true else gone=true end end
  if mod.info then mod:info("I/O SoloPlay move not saved: %s",tostring(h.err))end
  if skipped and not gone then return end
  -- stopped by a save or a mission it is tried again; a save that failed waits for the next launch
  move_tries=(move_tries or 0)+1;if not h.job.abort or move_tries>=3 then move_off=true end
  return
 end
 -- the mark is done when the catalog lists it, though its file could not be read this launch, so a Restore since is never undone
 if move_off or not SoloMove.due(solo_store.data,storage:get(SoloMove.KEY)or storage.manifest and storage.manifest.entries[SoloMove.KEY])then return end
 -- and a move part done whose mark the catalog lists but this launch could not read waits, or it would start a second backup
 if storage.manifest and storage.manifest.entries[SoloMove.MOVING]and storage:get(SoloMove.MOVING)==nil and not storage.dirty[SoloMove.MOVING]then return end
 -- nor on a launch that could not read the records' shared file or the baseline
 if mod.io_baseline_held()then return end
 -- between its batches the next goes on before the rebuild, which starts again on the history it saves
 local between=storage:get(SoloMove.MOVING)~=nil
 if not mod:is_enabled()or not hub_ready()or hub_wait<3 or mod.io_view_open or busy()or (rebuild_job or prepare_job)and not between or job or recount or PowerDI.busy()
  or mod.io_confirm_open and mod.io_confirm_open()or not storage.ready or not storage.stash or storage.job or storage.journal_active then return end
 -- nor on a launch that could not read every SoloPlay match, as one left out would stay behind: one skipped, or one an earlier launch
 -- missed that is still not back; one missing on three launches stays in SoloPlay's own history, as one cut short does, and the rest move
 local gone,held={}
 for _,r in ipairs(storage.skipped or {})do if r.key=="solo_records_v1"and r.file then gone[r.file]=true end end
 for _,r in ipairs(storage.manifest and storage.manifest.missing or {})do if r.key=="solo_records_v1"and r.file then
  if not held then held={};for _,run in ipairs(solo_store.data.run_history)do local mt=getmetatable(run);if mt and mt.io_file then held[mt.io_file()]=true end end end
  if not held[r.file]then gone[r.file]=true end end end
 if next(gone)then local seen=storage:get(SoloMove.WAITS);seen=type(seen)=="table"and seen or {}
  if not move_counted then move_counted=true;local n={};for f,c in pairs(seen)do n[f]=c end;for f in pairs(gone)do n[f]=(tonumber(n[f])or 0)+1 end;storage:set(SoloMove.WAITS,n);seen=n end
  for f in pairs(gone)do if (tonumber(seen[f])or 0)<3 then return end end
 end
 h={};moving=h
 -- one not saved is put back before the save that stopped it goes on
 h.job=storage:hold(function()local ok,done,err=storage:try(move_solo,h);h.ok=ok and done==true;h.err=ok and err or done;if not h.ok and h.back then h.back()end;h.done=true end)
end
end
mod.dashboard_model=part("Dashboard",function()return mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/dashboard_model")end)
part("Views",function()mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_register")(mod)end)

local reset_popup_token
-- the hub and the Psykhanium allow it
local function reset_allowed()
    local kind=classify()
    if mod.io_recounting()then mod.io_notify(mod.io_recounting());return false end
    if kind~="hub" and kind~="training" then mod.io_notify("Return to the Mourningstar.");return false end
    return true
end
-- the backups a confirm was built on, so one confirmed after they changed does nothing rather than act on others than it named
local function backups_seen()
    local list=storage.backups and storage:backups()or {};local b=list[#list]or {}
    return table.concat({#list,tostring(b.made),tostring(b.folder),tostring(b.matches),#(b.merged or {}),#(b.powerdi or {}),#(b.deleted or {}),tostring(b.solo_moved)},"|")
end
-- the SoloPlay move waits while one is up; one the game took down without an answer, as a mission starting does, is up no more
local function popup_up(id)
    local ui=Managers.ui;if id==nil or not (ui and ui.active_popups)then return true end
    for _,p in pairs(ui:active_popups()or {})do if type(p)=="table"and p.id==id then return true end end
    return false
end
mod.io_confirm_open=function()
    if reset_popup_token and not popup_up(reset_popup_token.id)then reset_popup_token=nil end
    return reset_popup_token~=nil
end
local function confirm(title,body,label,fn)
    if not reset_allowed() then return end
    local event=Managers.event
    if not event then mod.io_notify("Confirmation unavailable.");return end
    local token={};reset_popup_token=token
    local seen=backups_seen()
    event:trigger("event_show_ui_popup",{title_text_unlocalized="Information Overload: "..title,description_text_unlocalized=body,options={
        {text=label,no_localization=true,close_on_pressed=true,callback=function()if not mod.io_current()or reset_popup_token~=token then return end;reset_popup_token=nil;if not reset_allowed()then return end
            if backups_seen()~=seen then mod.io_notify("The backups changed while this was open, so nothing was done.");return end
            fn()end},
        {text="Cancel",no_localization=true,close_on_pressed=true,hotkey="back",callback=function() if reset_popup_token==token then reset_popup_token=nil end end},
    }},function(id)token.id=id end)
end
local function statistics()return {lifetime=tracker.data,solo=solo_store.data,logs=psykhanium_logs.data,baseline=history_baseline,friends=friend_summaries}end
mod.io_backups=function()return storage.backups and storage:backups()or {}end
mod.io_request_reset=function()
    if mod.io_powerdi_busy and mod.io_powerdi_busy()then mod.io_notify(POWERDI_BUSY);return end
    do local unread=mod.io_baseline_held();if unread then mod.io_notify(unread);return end end
    confirm("Reset Statistics","Move all saved Information Overload statistics across every patch, character and weapon into a backup? Settings are kept.\n\nRestore Latest Backup in Settings › Data brings them back.","Yes, Reset",function()
        if mod.io_powerdi_busy and mod.io_powerdi_busy()then mod.io_notify(POWERDI_BUSY);return end
        boundary();if collectors then collectors:forget_partial()end
        local fresh,err=Backup.reset(storage,Records,HistoryRecalculation,statistics(),os and os.date and os.date("%Y-%m-%d %H:%M:%S"))
        if not fresh then mod.io_notify(err);return end
        tracker=fresh.lifetime;history_baseline=fresh.baseline;friend_summaries={};friend_signature=nil;mod.records=tracker
        solo_store=fresh.solo;psykhanium_logs=fresh.logs
        psykhanium_session,psykhanium_manager=nil,nil
        psyk.drop();save(true)
        mod.io_notify(fresh.kept and "Statistics moved to backup." or "No statistics to back up.")
    end)
end
-- matches played on this PC since a backup was made, which restoring it keeps
mod.io_played_since=function(b)
    if type(b)~="table"then return 0 end
    -- by the missions the backup's history held where it lists them, else by number; imports and hidden data are no matches played
    local held;if type(b.instances)=="table"then held={};for _,id in ipairs(b.instances)do held[id]=true end end
    local seq=type(b.seq)=="table"and tonumber(b.seq.lifetime)or 0;local n=0
    for _,run in ipairs(tracker.data.run_history or {})do
        if type(run.imported)~="table"and not run.data_only and not run.hidden_contributions then
            local c=type(run.context)=="table"and run.context.mission_instance
            if held and c~=nil then if not held[c]then n=n+1 end elseif (tonumber(run.id)or 0)>seq then n=n+1 end
        end
    end
    return n
end
-- of a backup's Power DI missions, those still in the history, which restoring it takes out
mod.io_powerdi_held=function(b)
    local want={};for _,id in ipairs(type(b)=="table"and b.powerdi or {})do want[id]=true end;local n=0
    for _,run in ipairs(tracker.data.run_history or {})do local s=type(run.imported)=="table"and run.imported.session;if s~=nil and want[s]then n=n+1 end end
    return n
end
-- what restoring does to the matches, for the confirm and the Settings row alike
mod.io_restore_effect=function(list,all)
    -- a backup a Power DI import made takes the matches it imported back out
    -- and one Import I/O Match History made takes the matches it added back out
    local taken,added,gone,solo,hidden=0,0,Backup.undeleted(list,all),0,false;for i=all and 1 or #list,#list do hidden=hidden or list[i].added==0;taken=taken+#(list[i].powerdi or {});added=added+(list[i].added or 0);solo=solo+(list[i].solo_moved or 0)end
    local out=taken>0 and added>0 and "The matches imported from other mods and added from the Import folder are"or taken>0 and (taken==1 and "The match imported from other mods is"or "The "..taken.." matches imported from other mods are")
     or added>0 and (added==1 and "The match added from the Import folder is"or "The "..added.." matches added from the Import folder are")
     or hidden and "The matches added from the Import folder are"
    -- and one Match History's Delete made brings the deleted matches back
    local back=gone>0 and (gone==1 and "The deleted match comes back"or "The "..gone.." deleted matches come back")
    -- and the one made as SoloPlay's older matches moved puts them back where they count nothing
    local moved=solo>0 and (solo==1 and "The older SoloPlay match counts nothing again"or "The "..solo.." older SoloPlay matches count nothing again")
    local parts={};if out then parts[1]=out.." taken back out"end;for _,s in ipairs({back or false,moved or false})do if s then parts[#parts+1]=parts[1]and s:sub(1,1):lower()..s:sub(2)or s end end
    return parts[1]and table.concat(parts,", ")..", matches played since are kept."or "Matches played since the reset are kept."
end
mod.io_request_restore=function(all)
    if mod.io_powerdi_busy and mod.io_powerdi_busy()then mod.io_notify(POWERDI_BUSY);return end
    local list=mod.io_backups();if not list[1]then mod.io_notify("No backups to restore.");return end
    if busy()then mod.io_notify("Finish the current mission first.");return end
    do local unread=mod.io_baseline_held();if unread then mod.io_notify(unread);return end end
    local body="Bring back "..Backup.describe(list,all).."?\n"..mod.io_restore_effect(list,all)
    confirm(all and #list>1 and "Restore All Backups"or "Restore Latest Backup",body.."\nStatistics are rebuilt from all of them.","Restore",function()
        if mod.io_powerdi_busy and mod.io_powerdi_busy()then mod.io_notify(POWERDI_BUSY);return end
        -- a held Power DI batch still saving is settled first, so the backups and history read here include it
        if storage.settle then storage:settle()end
        mod.io_count_again(function(pause)
        return Backup.gather(storage,{R=Records,H=HistoryRecalculation,M=MissionSegments,I=HistoryImport,split=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/patch_split"),older=Patch.older,pause=pause},history_policy,statistics(),all)
        end,function(plan)
        local merged,why=Backup.apply(storage,plan)
        if not merged then return false,why end
        tracker.data=merged.lifetime;follow_policy(tracker.data);tracker.blo_weapon_trackers={};tracker.dirty=false;solo_store.data=merged.solo;solo_store.blo_weapon_trackers={};solo_store.dirty=false;psykhanium_logs.data=merged.logs;psykhanium_logs.dirty=false
        history_baseline=merged.baseline;segment_checked_sequence=merged.lifetime.run_sequence or 0
        friend_summaries={};friend_signature=nil;friend_people=nil;mod.io_friend_stats();psyk.drop();storage:flush();storage:release_details()
        return true
        end,function(ok,why)mod.io_notify(ok and "Backup restored."or why)end)
    end)
end
-- a running measurements export may have yet to read a match a Reset or a deletion moved into a backup
local EXPORT_BUSY="Unavailable while a measurements export runs."
mod.io_request_delete_backups=function()
    if mod.io_powerdi_busy and mod.io_powerdi_busy()then mod.io_notify(POWERDI_BUSY);return end
    if mod.io_exporting and mod.io_exporting()then mod.io_notify(EXPORT_BUSY);return end
    local list=mod.io_backups();if not list[1]then mod.io_notify("No backups to delete.");return end
    confirm("Delete Backups","Delete "..(#list==1 and "the backup"or "all "..#list.." backups").." for good? Your current statistics are kept.\n\nThis cannot be undone.","Yes, Delete",function()
        if mod.io_powerdi_busy and mod.io_powerdi_busy()then mod.io_notify(POWERDI_BUSY);return end
        if mod.io_exporting and mod.io_exporting()then mod.io_notify(EXPORT_BUSY);return end
        local ok,err=Backup.delete(storage,tracker.data.run_history);mod.io_notify(ok and "Backups deleted." or err)
    end)
end
mod:command("io_reset", "Move all saved statistics into a backup, after a confirmation", mod.io_request_reset)
mod:command("io_restore", "Bring back the latest backup, after a confirmation", function()mod.io_request_restore(false)end)

mod.version="1.2"
-- Settings › Help: a report made on one button and sent on another, only once its popup is confirmed
mod.io_report=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_report").new({adapter=function()return storage.a end,
 catalog=function()local e=storage.manifest and storage.manifest.entries and storage.manifest.entries.lifetime_records_v1;return e and e.history or {}end,history=function()return tracker.data and tracker.data.run_history end,
 version=function()return mod.version end,game=function()return APPLICATION_SETTINGS and APPLICATION_SETTINGS.game_version or game_patch()end,
 keep=mod.persistent_table and mod:persistent_table("io_report_held"),notify=function(text)mod.io_notify(text)end,chat=function(text)mod:echo(text)end,info=function(...)if mod.info then mod:info(...)end end,
 broken=function()local st=storage;if st and st.unavailable then return tostring(st.error or "")end end,
 left_out=function()return storage and storage.left_out end})
do local unload=mod.on_unload;mod.on_unload=function(...)pcall(mod.io_report.stop);if unload then return unload(...)end end end


-- Draft integration seam for the data interface; no UI/navigation changes.
mod.io_frontend_data=function(runs,filters)
 return FrontendContract.build(runs or tracker.data.run_history or {},filters)
end
local AnalysisExport=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/analysis_export")
-- a reload part way through an export takes its unfinished file away
do local unload=mod.on_unload;mod.on_unload=function(...)if AnalysisExport.file then pcall(AnalysisExport.file.drop)end;AnalysisExport.job,AnalysisExport.file=nil,nil;if unload then return unload(...)end end end
-- The export reads every counted match's file, so it runs a match a frame: each match's row is written as it is read and its
-- file let go, rather than every match's measurements and text held at once and read in one frame.
mod:command("io_analysis_export","Export accepted Match History and observed measurements",function()
 local a=storage.a;if storage.unavailable or not a then mod:echo("Measurements export failed: saving is off.");return end
 if AnalysisExport.job then mod:echo("Measurements export already running.");return end
 local runs={};for i,run in ipairs(tracker.data.run_history or {})do runs[i]=run end
 AnalysisExport.job=coroutine.create(function()
  local stem="exports/playstyle-"..tostring(os.time());local path=stem..".json";local index=1;while a.exists(path)do path=stem.."-"..index..".json";index=index+1 end
  a.failure=nil;local file=a.stream(path);AnalysisExport.file=file
  local function put(ok)if not ok then error(a.failure or "could not write "..path,0)end end
  put(file and file.write('{"matches":['));local comma=""
  local export=AnalysisExport.build(runs,nil,function(row)put(file.write(comma..a.json.encode(row)));comma=",";storage:release_details();coroutine.yield()end)
  export.matches=nil
  if mod.io_api and mod.io_api.tracker then local live=mod.io_api.tracker().mission;if live and live.measurements then export.live_observation=AnalysisExport.live(live.measurements,live.context);export.live_observation.combat_timeline=live.combat_timeline end end
  -- the matches are the first field, each written as it was made, and the rest follow them
  put(file.write("],"..a.json.encode(export):gsub("^%s*{",""))and file.done())
  AnalysisExport.file=nil;mod:echo("Measurements export saved: InformationOverload/%s",path)
 end)
 mod:echo("Measurements export started. It reads one match a frame and says when it is saved.")
end)
mod.io_exporting=function()return AnalysisExport.job~=nil end
mod.io_step_analysis_export=function()
 local job=AnalysisExport.job;if not job then return end
 local ok,err=coroutine.resume(job)
 if coroutine.status(job)=="dead"then if AnalysisExport.file then AnalysisExport.file.drop()end;AnalysisExport.job,AnalysisExport.file=nil,nil;storage:release_details();if not ok then mod:echo("Measurements export failed: %s",tostring(err))end end
end
mod:command("io_intro", "Play the first-open intro and the End Screen tip again", function()
    mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/io_intro").forget()
    mod:echo("The intro plays the next time Information Overload opens, and I/O's tip shows on the next End Screen.")
end)
mod:command("io_help", "List the available Information Overload commands", function()
    mod:echo("/io - open or close Information Overload.")
    mod:echo("/io_dashboard - open or close Information Overload.")
    mod:echo("/io_reset - move all saved statistics into a backup, after a confirmation.")
    mod:echo("/io_restore - bring back the latest backup, after a confirmation.")
    mod:echo("/io_intro - play the intro and the End Screen tip again.")
    mod:echo("/io_analysis_export - export Match History and observed measurements.")
    mod:echo("/io_help - show this list.")
    mod:echo("A match you don't want counted can be deleted from Match History.")
end)

local MissionTimes=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/mission_times")
-- a Havoc 40 win merged from a rejoin has no clock of its own, so Match History offers its time to be typed in
mod.io_manual_time_allowed=function(run)
 return run and run.victory==true and run.full==false and not run.data_only and run.context and run.context.mode=="havoc"and tonumber(run.context.difficulty)==40
  and not MissionTimes.backend(run)and (run.completion_time==nil or run.completion_time.source=="manual"or run.completion_time.source==MissionTimes.ESTIMATE)or false
end
mod.io_offer_manual_time=function(id,done)
 local popup_id;local error_text=""
 local context={title_text_unlocalized="Havoc 40 Completion Time",description_text_unlocalized="Enter the full mission completion time as minutes:seconds, for example 18:42.",options={
  {template_type="terminal_input_field",keyboard_title="loc_popup_button_confirm",max_length=8,width=512},
  {template_type="text",no_localization=true,update=function()return error_text,Color.text_default(255,true)end},
  {text="Save Time",no_localization=true,callback=function(text)
    local seconds=MissionTimes.parse(text);if not seconds then error_text="Use minutes:seconds, for example 18:42.";return end
    local run;for _,r in ipairs(tracker.data.run_history or {})do if r.id==id then run=r;break end end
    if mod.io_current()and mod.io_manual_time_allowed(run)then run.completion_time={seconds=seconds,source="manual"};mod.io_times_revision=(mod.io_times_revision or 0)+1;tracker.dirty=true
     -- kept on its own too, so it is saved before the records that hold the match
     local typed=mod.io_data_get("manual_times_v1")or {};typed[tostring(run.id)]={started_at=run.started_at,seconds=seconds};mod.io_data_set("manual_times_v1",typed)
     save_click("manual_times_v1");if done then done()end end
    if popup_id then Managers.ui:event_remove_ui_popup(popup_id)end
   end},
  {text="Cancel",no_localization=true,close_on_pressed=true,hotkey="back"}
 }}
 Managers.event:trigger("event_show_ui_popup",context,function(id)popup_id=id end)
end
-- a time typed in before a crash whose match was not saved with it goes back on the match
do local typed=mod.io_data_get("manual_times_v1")
 for _,run in ipairs(type(typed)=="table"and tracker.data.run_history or {})do local t=typed[tostring(run.id)]
  if type(t)=="table"and t.started_at==run.started_at and tonumber(t.seconds)and mod.io_manual_time_allowed(run)and not (run.completion_time and run.completion_time.seconds==t.seconds)then
   run.completion_time={seconds=t.seconds,source="manual"};tracker.dirty=true
  end
 end
end
-- Havoc is independently optional and consumes no combat observations.
-- Keep its lifecycle wiring here; implementation and state belong to its modules.
do
    local havoc = mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/havoc_board")(mod, {
        dashboard_tracker = function() return tracker end,
    })
    mod.io_havoc = havoc.api
    local update, disabled, unload = mod.update, mod.on_disabled, mod.on_unload
    local setting_changed, game_state_changed = mod.on_setting_changed, mod.on_game_state_changed
    mod.update = function(dt)
        if update then update(dt) end
        frame("Havoc board", havoc.update, dt)
    end
    -- the board is optional, so a fault putting it away never stops the handlers after it, which close the mission and save
    mod.on_disabled = function(...)
        frame("Havoc board", havoc.stop)
        if disabled then return disabled(...) end
    end
    mod.on_unload = function(...)
        frame("Havoc board", havoc.stop)
        if mod.io_powerdi_release then pcall(mod.io_powerdi_release)end
        if unload then return unload(...) end
    end
    mod.on_setting_changed = function(id, ...)
        if id == "havoc_board" or id == "screen_havoc" then frame("Havoc board", havoc.stop) end
        if setting_changed then return setting_changed(id, ...) end
    end
    mod.on_game_state_changed = function(status, state, ...)
        frame("Havoc board", havoc.game_state_changed, status, state)
        if game_state_changed then return game_state_changed(status, state, ...) end
    end
end
do local ok,e=pcall(function()return mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/options_name")(mod)end);if ok then mod.io_options_name=e else mod:error("I/O options name: %s",tostring(e))end end
