-- Mission lifecycle and recovery; constructed inside the collector factory.
return function(mod,api,C,deps)
    local Mission={}
    local Context,Damage,RunResume=deps.Context,deps.Damage,deps.RunResume
    local DepartureTracking,Attacks,Incidents,Bosses=deps.DepartureTracking,deps.Attacks,deps.Incidents,deps.Bosses
    local SocialNames,Measurements=deps.SocialNames,deps.Experimental
    local timeline,sample_prophet,sample_controls,drain_attacks=deps.timeline,deps.sample_prophet,deps.sample_controls,deps.drain_attacks
    local finish_compact=deps.finish_compact
    local invoke=deps.invoke
    local Timing=deps.Timing
    local function stored_set(key,value)mod.io_data_set(key,value)end
    local outro_told
    local mission_manager, saw_intro, intro_manager, ended, pending_result
    -- how a mission ended, true for a win: the result kept with it, else the outro it was in, which plays before the game reports the end;
    -- nil for one under way
    local function outcome_of(m)
        if type(m.finished_victory)=="boolean"then return m.finished_victory end
        local marks=type(m.completion_markers)=="table"and m.completion_markers or {}
        if marks.victory_request or marks.victory_transition then return true end
        if marks.defeat_request then return false end
    end
    local recovered=mod.io_data_get("unfinished_run_v1")
    -- a checkpoint holding its mission's result is that mission as it ended; any other is a mission left part way. The released 1.1
    -- builds wrote a private game's result on its end screen as private_review_victory, and 1.1 and 1.2 kept its records apart by key
    if type(recovered)=="table" and recovered.context then api.tracker().adopt_update_keys(recovered);if type(recovered.private_review_victory)=="boolean"then recovered.finished_victory=recovered.private_review_victory end;recovered.private_review_victory=nil;local victory=outcome_of(recovered);if victory==nil then recovered.interrupted=true;recovered.full=false else recovered.ended_wall=recovered.ended_wall or recovered.outro_wall end;pending_result={mission=recovered,victory=victory==true,interrupted=victory==nil} end
    local completed_timing
    local entry_clock, entry_clock_manager
    local pending_intro
    local intro_origin
    -- the mission managers a SoloPlay match was begun under ("seen") or a match was saved from its outro under ("ended"); it outlives a mods reload
    local known=setmetatable(mod.persistent_table and mod:persistent_table("io_known_missions")or {},{__mode="k"})
    local SOLO_START=60

    local function mission_time()
        local manager=Managers.time
        if not manager or manager.has_timer and not manager:has_timer("gameplay")then return end
        local t=manager:time("gameplay")
        if type(t)=="number"and t>0 and t<=86400 then return t end
    end
    local function marker(m,key)
        local t=mission_time();if not m or not t then return end
        m.completion_markers=m.completion_markers or {};m.completion_markers[key]=m.completion_markers[key]or t
        if not m.outro_wall and outcome_of(m)~=nil then m.outro_wall=os and os.time and os.time()or nil end
    end
    -- the marker that ends the mission clock: the boss's death when the boss timing option is on, else the first sign of the win
    local NO_MARKS={}
    local function end_mark(m)
        local marks=m.completion_markers or NO_MARKS;local boss=mod.io_display_options and (mod.io_display_options()or NO_MARKS).boss_map_timing
        return boss and marks.boss_death or marks.victory_request or marks.victory_transition or marks.outro_start
    end
    local function elapsed(m,origin)
        local now=end_mark(m)or mission_time();return now and math.max(0,now-origin)
    end
    -- a match joined late never sees its own start, so its clock is the server's, less the 7 seconds in that a match starts on it when its intro is seen
    C.clock_origin=function(_,m)if m.timing_origin==nil and not m.full and m.server_clock_synced then return 7 end;return m.timing_origin end
    C.timer_seconds=function(self)
        local m=api.tracker().mission
        if not m or m.context.difficulty=="psykhanium"then return end
        local origin=self:clock_origin(m);if not origin then return end
        return elapsed(m,origin)
    end
    function Mission:observe_context(c)
        -- Mission identity is the manager instance, not a name that may repeat.
        local manager = Managers.state.mission
        if manager ~= mission_manager then
            -- The intro can run before the gameplay mission manager exists.
            local participated = pending_intro == true or (saw_intro and intro_manager == manager) or (entry_clock_manager==manager and entry_clock~=nil and entry_clock<=5)
            pending_intro = nil
            -- the level's own scene init and intro ran before this first sighting, so its origin outlives the boundary
            local origin=intro_origin
            C:boundary()
            intro_origin=origin
            if pending_result and not pending_result.interrupted then pending_result=nil end
            mission_manager, ended = manager, false
            saw_intro = participated
        end
        if not ended and not api.tracker().mission and pending_result and pending_result.interrupted and RunResume.restore(api.tracker(),pending_result.mission,c)then pending_result=nil;stored_set("unfinished_run_v1",nil);if api.mission_resumed then api.mission_resumed()end end
        -- a match left part way is saved before another begins on the same records, so its counts end where it did
        if not ended and not api.tracker().mission and pending_result and pending_result.interrupted and c.solo~=true and c.difficulty~="psykhanium" then C:count_partial()end
        -- the game says whether this mission's end has come, which a mods reload or the mod switched off and on does not lose as I/O's own
        -- note of it does: a mission that ended is never begun again as a second match
        if not ended and not api.tracker().mission then local mode=Managers.state.game_mode;if mode and mode.end_conditions_met and mode:end_conditions_met()==true then ended=true end;if known[manager or C]=="ended"then ended=true end end
        if not ended and not api.tracker().mission then
            completed_timing=nil
            -- SoloPlay may skip the intro, so its match is whole when it is first seen near its start; the rest of one switched off and on is only a part
            local again=c.solo==true and known[manager or C]=="seen";local at=c.solo==true and mission_time()or 0
            api.tracker():begin_mission(c, not again and (saw_intro == true or c.solo==true and at<=SOLO_START))
            if c.solo==true and manager then known[manager]="seen";local m=api.tracker().mission;if m and again then m.resumed=true end end
        end
        if Timing then invoke(Timing.observe,api.tracker().mission)end
    end
    function Mission:scene_init(system)
        if system._skip_intro_cinematic then intro_origin=0 else intro_origin=nil end
    end
    function Mission:cinematic_update(manager,story)
        if story and story.cinematic_scene_name=="intro_abc"and not intro_origin and manager._storyteller then
            local id=story.story_id
            if manager._storyteller:length(id)<manager._storyteller:time(id)then intro_origin=mission_time()end
        end
        if story and story.cinematic_scene_name=="outro_win"then marker(api.tracker().mission,"victory_transition")end
    end
    function Mission:sync_clock(clock_start)
        if type(clock_start)~="number" or clock_start<0 then return end
        entry_clock,entry_clock_manager=clock_start,Managers.state.mission
        local m=api.tracker().mission
        if m and mission_manager==entry_clock_manager and clock_start<=5 and not m.resumed then m.full=true end
    end
    function Mission:play_cutscene(system,name,client_channel_id)
        if name=="outro_win"and client_channel_id==nil then
            marker(api.tracker().mission,"victory_transition");return
        end
        if name=="outro_fail"and client_channel_id==nil then marker(api.tracker().mission,"defeat_request");return end
        if name ~= "intro_abc" or client_channel_id ~= nil then return end
        if not system or system._current_cinematic_name ~= name then return end
        pending_intro = true
        saw_intro = true
        intro_manager = Managers.state.mission
        local m = api.tracker().mission
        if m and not m.resumed then m.full = true end
    end
    function Mission:end_conditions(outcome)
        if not api.enabled() or ended or (outcome ~= "won" and outcome ~= "lost") then return end
        local tracker = api.tracker()
        local m=tracker.mission
        if not m or m.context.difficulty=="psykhanium" or m.context.difficulty=="TEST ONLY" then return end
        sample_controls()
        if outcome=="lost"then invoke(Incidents.lost,m)end
        m.ended_clock=C.clock;m.ended_wall=os and os.time and os.time()or nil
        -- the clock the mission ended on, for its length; left is only for a match left part way
        marker(m,"end_conditions");if m.completion_markers then m.completion_markers.left=nil end
        if outcome=="won"then
            m.completion_markers=m.completion_markers or {}
            if not m.completion_markers.victory_request and m.completion_markers.outro_start then
                m.completion_markers.victory_request=m.completion_markers.outro_start
                m.completion_markers.victory_request_basis="replicated_outro_state"
            elseif m.completion_markers.victory_request then m.completion_markers.victory_request_basis="cinematic_request"end
        end
        if outcome=="won"and m.full and Managers.time then
            local seconds=mission_time()
            if type(seconds)=="number"and seconds>0 and seconds<=86400 then
                m.completion_markers=m.completion_markers or {};m.completion_markers.result_notification=seconds
                local chosen=end_mark(m)
                if chosen then m.completion_markers.win_condition=chosen end
                m.completion_time={seconds=math.max(0,(chosen or seconds)-(m.timing_origin or 0)),source=m.timing_origin~=nil and "mission_clock"or "unverified_clock"}
            end
        end
        if Timing then invoke(Timing.complete,m,outcome=="won")end
        ended = true
        pending_intro=nil
        if deps.Attribution and deps.Attribution.flush then invoke(deps.Attribution.flush)end

        -- each step before the match is saved is contained on its own, so a fault in one is told and the match is saved all the same
        invoke(Attacks.settle)
        invoke(finish_compact,m)
        if C.settle_lost then invoke(C.settle_lost,m)end
        -- the result goes into the mission's checkpoint, written now in one go, so the save of its match can spread over frames: a crash
        -- before that save commits brings the mission back as it ended, not as its checkpoint from up to a minute before
        m.finished_victory=outcome=="won"
        invoke(function()if api.keep_result then api.keep_result()end;api.save()end)
        if tracker.mission.full then
            -- a match that fails to save is let go, as one left part way is, and what it did count is saved
            local saved,why=pcall(tracker.finish_mission,tracker,true, outcome == "won", false)
            if not saved then tracker.mission=nil;mod:error("I/O could not save a mission as it ended: %s",tostring(why))end
            api.save()
            if saved and outcome=="won"then completed_timing={id=tracker.data.run_sequence,markers=m.completion_markers};if Managers.time then local t=Managers.time:time("main");if type(t)=="number"then completed_timing.main=t;completed_timing.seconds=m.completion_markers and m.completion_markers.result_notification end end end
        else
            -- a match left part way that waits through this one, as one does through a SoloPlay match, keeps waiting once this is saved
            local waiting=pending_result and pending_result.interrupted and pending_result;C.waited=waiting and waiting.mission
            pending_result = {mission = tracker.mission, victory = outcome == "won"}
            tracker.mission = nil
            -- nothing asks: a late join or a rejoin counts like any mission, and Match History deletes it; a counted win keeps the moment
            -- its end screen opened, as a full mission's does
            if C:count_partial()and outcome=="won"then completed_timing={id=tracker.data.run_sequence}end
            C.waited=nil;if waiting and not pending_result then pending_result=waiting;C:checkpoint()end
        end
        if tracker.mission==nil and not pending_result and api.mission_finished then api.mission_finished() end
    end
    -- the end the game mode holds, read each frame in case its call is never heard, as a patch that renames or reshapes that call would leave;
    -- an outcome in other words is a loss unless the outro was a win's
    local function unheard_end()
        local m=api.tracker().mission;if not m or ended or Managers.state.mission~=mission_manager then return end
        local mode=Managers.state.game_mode
        if not mode or not mode.end_conditions_met or mode:end_conditions_met()~=true then return end
        local outcome=mode.end_conditions_met_outcome and mode:end_conditions_met_outcome()
        if outcome~="won"and outcome~="lost"then
            local victory=outcome_of(m)
            if victory==nil then m.collector_faults=m.collector_faults or {};m.collector_faults["Mission end"]=true end
            outcome=victory and "won"or "lost"
        end
        Mission:end_conditions(outcome)
    end
    function Mission:end_screen()
        local t=mission_time()
        if completed_timing and completed_timing.main and completed_timing.seconds and Managers.time then
            local now=Managers.time:time("main")
            if type(now)=="number"then t=completed_timing.seconds+math.max(0,now-completed_timing.main)end
        end
        if not t then return end
        if completed_timing then
            for _,run in ipairs(api.tracker().data.run_history or {})do
                if run.id==completed_timing.id and run.victory and not run.data_only then
                    run.completion_markers=run.completion_markers or {};run.completion_markers.end_screen=run.completion_markers.end_screen or t
                    if api.end_screen_marked then api.end_screen_marked(api.tracker())end;break
                end
            end
        end
        completed_timing=nil
    end

    -- what a checkpoint keeps of a mission, by reference, shared by the co-op checkpoint and the SoloPlay one the main file saves
    function C.snapshot(m)
        local snapshot={}
        for _,name in ipairs({"collector_faults","part_lost","finished_victory","private_late","roster_initialized","data_only","started_at","started_unix","game_version","timing_origin","completion_time","completion_markers","timing_diagnostics","context","full","exploded","failed","damage","barrel_pops","team_damage","party_records","support","psyk_dps","record_values","record_updates","enemy_updates","replay_best","replay_armour","replay_kill_segments","replay_blo_contexts","replay_blo_best","counted_apart","data_before","ammo","ammo_seen","kills","incidents","friendly_fire_pairs","pickup_pairs","pickup_states","team_psykers","field_improvisation","enemy_lethality","hyper_critical","class_events","clutches","clutch_bot_recovered","operative_clutches","kill_categories","leave_hits","departure_snapshot","departure_events","all_departures","segments","resumed","bot_links","bot_candidates","bot_appearances","bot_pickup_events","last_departure","last_observed_clock","ended_clock","ended_wall","outro_wall","boss_seen","boss_credit_seen","boss_operative_seen","boss_operatives","boss_kills","players_left","lethality_events","lethality_active","enemy_kill_counts","recovery_rows","measurements","combat_timeline","trial"}) do snapshot[name]=m[name] end
        -- talent counts without the run's live state, which a resumed run reads fresh
        local a=m.attribution;if type(a)=="table"then snapshot.attribution={version=a.version,counts=a.counts,exclusions=a.exclusions,audit=a.audit}end
        return snapshot
    end
    function C:checkpoint()
        Damage.checkpoint_party()
        local m=pending_result and pending_result.mission or api.tracker().mission
        Damage.checkpoint_damage(m)
        if not m or m.context.solo or m.context.difficulty=="psykhanium" or m.context.difficulty=="TEST ONLY" or m.history_recorded then
            -- clearing marks the catalog changed, so only clear one that is there or every 15 s hub save builds the catalog again
            if mod.io_data_get("unfinished_run_v1")~=nil then stored_set("unfinished_run_v1",nil)end;return
        end
        local snapshot=C.snapshot(m)
        if api.recovery_delta and m.data_before then snapshot.progress_delta=api.recovery_delta(m)end
        stored_set("unfinished_run_v1",snapshot)
    end
    function C:count_partial()
        if not pending_result then return false end
        local tracker = api.tracker()
        local active,result = tracker.mission,pending_result
        local partial_mission=result.mission
        tracker.mission = partial_mission
        -- a mission that fails to save is let go all the same, so it never holds the next one's place or comes back each launch
        local ok,counted=pcall(function()finish_compact(partial_mission);if C.settle_lost then C.settle_lost(partial_mission)end;return tracker:finish_mission(true, result.victory, not partial_mission.full)end)
        tracker.mission = active
        pending_result = nil
        stored_set("unfinished_run_v1",nil)
        if not ok then mod:error("I/O could not save a mission left part way: %s",tostring(counted));counted=false end
        api.save()
        if api.mission_finished then api.mission_finished() end
        return counted
    end
    function C:forget_partial() pending_result=nil end
    function C:partial_pending() return pending_result ~= nil end
    -- the co-op mission left part way that waits, one a match ending as only part of one stands before too
    function C:partial_mission() return C.waited or pending_result and pending_result.interrupted and pending_result.mission or nil end
    -- nothing asks: back in the Mourningstar, a mission left and not rejoined counts as a loss, and a rejoin later merges with it; a finished
    -- result left waiting by an error is tried once more and then let go, so nothing that waits on it waits forever
    function C:settle_pending()
        local result=pending_result;if not result or api.tracker().mission or not api.enabled()then return false end
        if result.interrupted then if api.in_hub and api.in_hub()then return self:count_partial()end;return false end
        if result.tried then pending_result=nil;stored_set("unfinished_run_v1",nil);return false end
        result.tried=true;return self:count_partial()
    end

    function C:update(dt)
        self.clock = self.clock + dt
        self.frame = (self.frame or 0) + 1
        invoke(drain_attacks)
        if dt>=.05 then self.last_busy_frame=self.clock end
        SocialNames.update_clock(self.clock)
        sample_prophet()
        invoke(unheard_end)
        local timing_mission=api.tracker().mission
        -- the last mission clock seen, which times a match left part way
        if timing_mission and not ended then local t=mission_time();if t then timing_mission.completion_markers=timing_mission.completion_markers or {};timing_mission.completion_markers.left=t end end
        timeline(true)
        if timing_mission and timing_mission.timing_origin==nil then
            if intro_origin~=nil then timing_mission.timing_origin=intro_origin
            else
                local mode=Managers.state and Managers.state.game_mode
                local mechanism=Managers.mechanism and Managers.mechanism._mechanism
                local state=mechanism and mechanism._mechanism_data
                if timing_mission.full and (mode and mode._game_mode and mode._game_mode._skip_intro_cinematic or state and state.skip_intro_cinematic)then timing_mission.timing_origin=0 end
            end
        end
        -- the game mode's own state, as subclasses copied the transition method before it was hooked
        if timing_mission and not (timing_mission.completion_markers and timing_mission.completion_markers.outro_start)then
            local manager=Managers.state and Managers.state.game_mode
            local game_mode=manager and manager._game_mode
            if game_mode and game_mode._state=="outro_cinematic"then marker(timing_mission,"outro_start")end
        end

        if not self.next_context or self.clock>=self.next_context then self.next_context=self.clock+.25;deps.live_context()end
        if pending_result then C.settle_pending(self)end
        if api.enabled()and api.tracker().mission then sample_controls()end
        if deps.Attribution then invoke(deps.Attribution.update)end
        Measurements.tick(dt)
    end
    function C:recovery_ready()
        if not api.tracker().mission then return true end
        if self.last_combat and self.clock-self.last_combat<3 then return false end
        if self.last_busy_frame and self.clock-self.last_busy_frame<.25 then return false end
        return true
    end
    -- an intro belongs to the mission it played in, also when that one was left before I/O first saw the operative
    function C:forget_intro()pending_intro,saw_intro,intro_manager=nil,false,nil end
    function C:boundary()
        if deps.Attribution and deps.Attribution.stop then invoke(deps.Attribution.stop)end
        Context.reset()
        local m=api.tracker().mission
        local tracked=m~=nil
        -- a match whose outro played but whose end I/O never heard, as one quit during it or a patch that reshapes the call would leave, is
        -- saved as it ended and not as a match left early; it is said once in the log. Switched off, it may be switched on before its end
        local victory;if m and not ended and not pending_result and not m.data_only then victory=outcome_of(m)end
        if victory~=nil then
            local word=victory and "won"or "lost"
            if not outro_told then outro_told=true;if mod.info then mod:info("the end of a "..word.." match was not reported; it is saved from its outro")end end
            local ok,err=pcall(Mission.end_conditions,Mission,word);if not ok then mod:error("I/O could not save a "..word.." match: %s",tostring(err))end
            if mission_manager then known[mission_manager]="ended"end
            m=api.tracker().mission
        end
        if m and not ended then invoke(Attacks.settle);invoke(finish_compact,m)end
        if m and not ended then
         for _,person in pairs(m.departure_snapshot and m.departure_snapshot.people or {})do if person.personal then m.all_departures=m.all_departures or {};local existing=false;for _,event in ipairs(m.all_departures)do if event.personal and not event.returned then existing=true end end;if not existing then m.all_departures[#m.all_departures+1]={player=person.key,character_id=person.id,name=person.name,class=person.class,personal=true,steam_id=person.steam_id,steam_name=person.steam_name,at=C.clock,mission_at=mission_time(),wall_at=os and os.time and os.time()or nil}end end end
         local pending=DepartureTracking.capture_self(m,C.clock);if pending then api.tracker().data.self_leave_pending=pending;api.tracker().dirty=true;api.save(true)end end
        -- a SoloPlay match left part way counts as an early-leave loss, as a private game left part way does
        if m and m.context.solo and not ended then
            m.interrupted=true;m.full=false;m.ended_clock=m.ended_clock or C.clock;m.ended_wall=m.ended_wall or os and os.time and os.time()or nil
            if C.settle_lost then invoke(C.settle_lost,m)end
            api.tracker():finish_mission(true,false,true);api.save();ended=true;m=nil
        end
        if m and not ended and not pending_result and m.context.difficulty~="psykhanium" and m.context.difficulty~="TEST ONLY" then

            m.interrupted=true;m.full=false;m.ended_clock=m.ended_clock or C.clock;m.ended_wall=m.ended_wall or os and os.time and os.time()or nil
            pending_result={mission=m,victory=false,interrupted=true}
        end
        self:checkpoint()
        if tracked then pending_intro=nil end
        self.attacks, self.expected, self.projectiles = {}, {}, {}
        Attacks.reset();Incidents.reset_dodge()
        Incidents.reset_transients()
        Bosses.reset_kills()
        intro_origin=nil;self.last_combat=nil;self.last_busy_frame=nil;Incidents.reset_sampling()
        saw_intro, intro_manager, mission_manager, ended = false, nil, nil, false
        api.tracker():boundary()
        api.save()
    end

    Mission.mission_time,Mission.marker,Mission.update,Mission.end_mark,Mission.elapsed=mission_time,marker,C.update,end_mark,elapsed
    return Mission
end
