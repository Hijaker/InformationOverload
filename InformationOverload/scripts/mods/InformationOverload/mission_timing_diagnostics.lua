-- the server's clear time from its end-of-round report, matched to the mission by session id, and whether the server's clock synced for it
return function(mod,api,C)
    local Times=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/mission_times")
    local D={}
    local synced,synced_manager,observed,observed_tracker
    local function seconds(n)return type(n)=="number"and n==n and n>=0 and n<=86400 end
    local function session()
        local connection=Managers.connection
        return connection and connection.session_id and connection:session_id()
    end
    local function eligible(m)
        local c=m and m.context
        return type(c)=="table"and type(c.mission_instance)=="string"and c.mission_instance~=""and c.difficulty~="psykhanium"and c.difficulty~="TEST ONLY"
    end
    local function data(m)
        m.timing_diagnostics=m.timing_diagnostics or {version=1}
        return m.timing_diagnostics
    end
    -- a late join's timer runs on the server's clock once it has synced for this mission
    function D.observe(m)
        if not api.enabled()or not eligible(m)then return end
        observed,observed_tracker=m,api.tracker()
        if synced and synced_manager==Managers.state.mission and synced==m.context.mission_instance then m.server_clock_synced=true end
    end
    function D.sync(clock_start)
        if not api.enabled()or not seconds(clock_start)then return end
        local id=session()
        if type(id)~="string"or id==""then return end
        synced,synced_manager=id,Managers.state.mission
        D.observe(api.tracker().mission)
    end
    function D.complete(m,victory)
        if not eligible(m)then return end
        local d=data(m)
        if type(victory)=="boolean"then d.outcome=victory and "won"or "lost"
        elseif type(m.victory)=="boolean"then victory=m.victory
        else victory=d.outcome=="won"end
        local completion=victory and Times.backend(m)
        if completion then
            local previous=m.completion_time
            if not previous or previous.source~=completion.source or previous.seconds~=completion.seconds then mod.io_times_revision=(mod.io_times_revision or 0)+1 end
            m.completion_time=completion
        end
    end
    function D.report(manager,eor)
        if not api.enabled()or manager and manager._session_report_is_dummy==true or type(eor)~="table"then return end
        local id=eor.sessionId;local mission=eor.mission
        if type(id)~="string"or id==""or type(mission)~="table"then return end
        local play=seconds(mission.playTimeSeconds)and mission.playTimeSeconds or nil
        local extra=mission.additionalData
        local horde=type(extra)=="table"and extra.hordeData
        local completion=type(horde)=="table"and seconds(horde.completionTime)and horde.completionTime or nil
        if play==nil and completion==nil then return end
        local tracker=api.tracker();local target=tracker.mission;local saved=false
        if not eligible(target)or target.context.mission_instance~=id then target=nil end
        if not target then
            local history=tracker.data and tracker.data.run_history or {}
            for i=#history,1,-1 do local run=history[i]
                if eligible(run)and run.context.mission_instance==id then target=run;saved=true;break end
            end
        end
        if not target and observed_tracker==tracker and eligible(observed)and not observed.history_recorded and observed.context.mission_instance==id then target=observed end
        if not target then return end -- Never guess the latest match for an unmatched/dummy report.
        local d=data(target);local old=d.backend
        if old and old.play_time_seconds==play and old.game_mode_completion_time_seconds==completion then return end
        d.backend={session_id=id,play_time_seconds=play,game_mode_completion_time_seconds=completion,source="ProgressionManager._parse_mission_stats:eor.mission"}
        D.complete(target)
        -- a saved match's pages are drawn again, a lost one's too, as its length is known only now
        if saved then mod.io_times_revision=(mod.io_times_revision or 0)+1 end
        tracker.dirty=true
        if mod.info then mod:info("I/O mission time: session=%s playTimeSeconds=%s completionTime=%s",id,play and string.format("%.3f",play)or "Not recorded",completion and string.format("%.3f",completion)or "Not recorded")end
        -- spread over frames, as on the End Screen and in the Mourningstar the player is watching, unless another mission is under way
        if saved then api.save(true,not tracker.mission)end
    end
    return D
end
