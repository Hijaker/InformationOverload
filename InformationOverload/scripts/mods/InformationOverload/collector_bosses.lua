-- Boss/kill observation state, owned by one collector factory.
return function(mod,api,C,D)
    local breed,extension,is_enemy,enemy_display,local_unit,live_context,member=D.breed,D.extension,D.is_enemy,D.enemy_display,D.local_unit,D.context,D.member
    local marker,timeline,Timeline=D.marker,D.timeline,D.Timeline
    local BossIdentity,EnemyCatalog,Grouping,last_enemy_attack,predicted_kill=D.BossIdentity,D.EnemyCatalog,D.Grouping,D.last_enemy_attack,D.predicted_kill
    local invoke=D.invoke or function(fn,...)fn(...)end
    local credited_kills=setmetatable({}, {__mode="k"})
    local boss_identity_cache=setmetatable({},{__mode="k"})
    -- ids and handles are reused, so each spawn seen at health init gets its own serial
    local spawn_serial=setmetatable({},{__mode="k"});local serials=0
    local function boss_token(unit)
        local serial=unit and spawn_serial[unit];local suffix=serial and "#"..serial or ""
        local spawner=Managers.state and Managers.state.unit_spawner
        if spawner and spawner.game_object_id then local value=spawner:game_object_id(unit);if value then return "network:"..tostring(value)..suffix end end
        return tostring(unit)..suffix
    end
    local prophet_unit,prophet_health,prophet_mission
    local function watch_prophet(health,context,unit)
        local m=api.tracker().mission;if not m or m.context.mission_name~="spillway"then return end;local b=breed(unit)
        if b and b.name=="renegade_wizard"then prophet_unit=unit;prophet_health=health;prophet_mission=m end
    end
    local function sample_prophet()
        if not prophet_unit then return end
        local m=api.tracker().mission
        if m~=prophet_mission or not Unit.alive(prophet_unit)then prophet_unit=nil;prophet_health=nil;prophet_mission=nil;return end
        local maximum=prophet_health:max_health();local hp=prophet_health:current_health()
        if maximum and maximum>0 and hp and hp<=0 then
            marker(m,"boss_death");if not (m.completion_markers and m.completion_markers.boss_death)then return end;m.completion_markers.boss_death_basis="replicated_prophet_health_depleted"
            local label=EnemyCatalog.name("renegade_wizard")
            api.tracker():boss_defeated("renegade_wizard",label,boss_token(prophet_unit),false);api.save()
            if mod.io_small_boards then pcall(mod.io_small_boards.dead,m,prophet_unit,label)end
            prophet_unit=nil;prophet_health=nil;prophet_mission=nil
        end
    end
    -- a captain map's boss is the captain the game makes its kill objective; any other captain reads "default" or has no objective
    local FINAL_TARGET={km_station="objective_km_station_eliminate_target",km_enforcer="objective_km_enforcer_eliminate_target"}
    local function final_captain(m,unit,b)
        local want=FINAL_TARGET[m.context.mission_name];if not want or not (b.name=="renegade_captain"or b.name=="cultist_captain")then return false end
        local target=extension(unit,"mission_objective_target_system")
        return target and type(target.objective_name)=="function"and target:objective_name()==want or false
    end
    local function boss_label(id,label,b)label=label or EnemyCatalog.name(id);if (label=="Unknown enemy"or label=="Unknown Enemy")and b then label=EnemyCatalog.name(enemy_display(b))end;return label end
    local function boss_death(unit,profile_name)
        if not api.enabled() then return end
        local b=breed(unit);if not BossIdentity.is_boss(b)then return end
        if not api.tracker().mission and not live_context() then return end
        local id,captain_label,weakened=BossIdentity.identify(unit,b,extension,profile_name or false);if not id then return end;local label=boss_label(id,captain_label,b)
        local m=api.tracker().mission
        if m and final_captain(m,unit,b)then marker(m,"boss_death")end
        boss_identity_cache[unit]={id=id,label=label,weakened=weakened,token=boss_token(unit)}
        if api.tracker():boss_defeated(id,label,boss_token(unit),weakened) then api.save() end
        -- the popup hears last, and cannot cost the record or the save
        if mod.io_small_boards then pcall(mod.io_small_boards.dead,m,unit,label)end
    end
    -- DMF takes one hook a mod per function, so the Support page's pinned saves hear of each death here too
    mod:hook_safe("MinionDeathManager","set_dead",function(manager,unit,_,_,profile_name)if C.support then invoke(C.support.dead,unit)end;if C.enemy_dead then pcall(C.enemy_dead,manager,unit,profile_name)end;invoke(boss_death,unit,profile_name)end)
    local function boss_report_credit(target,attacker,profile,result)
        if not api.enabled()or result~="died"or not attacker then return end
        if not target and D.found_kill then target=D.found_kill()end
        if not (C.live_frame~=nil and C.live_frame==C.frame and api.tracker().mission) and not live_context()then return end
        local m=api.tracker().mission;if not m then return end
        local b=breed(target);local cached=target and boss_identity_cache[target]
        if not cached and not BossIdentity.is_boss(b)then return end
        local id,label,weakened
        if cached then id,label,weakened=cached.id,cached.label,cached.weakened else id,label,weakened=BossIdentity.identify(target,b,extension,profile and profile.name or false)end
        if not id or id=="hexbound_ritual"then return end
        local actor,class,personal=member(attacker);if not actor then return end
        local ids=m.context.operative_identities;local identity=ids and ids[actor]
        api.tracker():boss_operative_killing_blow(actor,class,personal,identity,id,boss_label(id,label,b),cached and cached.token or boss_token(target),weakened)
    end
    local function kill_credit(target,attacker,profile,damage,weakspot,attack_type)
        if attacker~=local_unit() then return end
        local c=live_context()
        if not c then return end
        -- an enemy the report left out is the one the squad tally found for it, so both sort the kill alike
        local found_breed
        if not target and D.found_kill then target,found_breed=D.found_kill()end
        if not target and profile then local _,e=predicted_kill(profile,damage,weakspot,attack_type);target=e and e.target end
        if target and credited_kills[target] then return end
        local enemy,b=is_enemy(target);if found_breed then enemy,b=true,found_breed end
        if target and not enemy then return end
        local tags=b and b.tags or {};local boss=BossIdentity.is_boss(b)
        local category
        if not boss then
            category=tags.special and "special" or tags.elite and "elite" or enemy and "regular" or nil
        else category="boss"
        end
        if target and boss then
            local id,label,weakened=BossIdentity.identify(target,b,extension,profile and profile.name or false)
            if id and id~="hexbound_ritual" then api.tracker():boss_killing_blow(id,boss_label(id,label,b),boss_token(target),weakened)end
        end
        if target then credited_kills[target]=true end
        -- a kill whose enemy was never found still counts, so it still moves the kill streaks
        if enemy or not target then local data,t=timeline();if data then Timeline.kill(data,t)end end
        local m=api.tracker().mission;local before=m and m.kills
        api.tracker():kill_credit(c,category,b and Grouping.trash_ranged(b.name,b.ranged,last_enemy_attack[target]));
        if m and m.kills~=before and D.kill_minute then D.kill_minute(m,attacker)end
    end
    return {watch_prophet=watch_prophet,sample_prophet=sample_prophet,
        boss_report_credit=boss_report_credit,kill_credit=kill_credit,
        reset_kills=function()credited_kills=setmetatable({}, {__mode="k"})end,
        leave=function()credited_kills=setmetatable({}, {__mode="k"});boss_identity_cache=setmetatable({},{__mode="k"});spawn_serial=setmetatable({},{__mode="k"})end,
        forget=function(unit)if unit then credited_kills[unit]=nil;boss_identity_cache[unit]=nil;serials=serials+1;spawn_serial[unit]=serials end end}
end
