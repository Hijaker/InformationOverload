-- Read-only game adapter. Confirmed reports are matched to locally observed
-- direct attacks by target/profile, in firing order. Unconfirmed hits censor
-- streaks instead of inventing damage. Projectile and melee-special explosions retain their launch/swing identity.
return function(mod, api)
    local C = {projectiles = {}, attacks = {}, expected = {}, clock = 0}
    -- what a game patch took away, by tag. A game file that is gone costs only what reads it, a stand-in taking its place
    local lost = {}
    C.lost = lost
    function C.game(path, stand_in)
        local ok, v = pcall(require, path)
        if ok and type(v) == "table" then return v end
        lost["missing "..path] = true;mod:error("I/O: a game file is gone, so part of each match is not recorded: %s", path)
        return stand_in or {}
    end
    local game = C.game
    local TALENTS="Talents & Blessings"
    -- game functions a match cannot be whole without, looked for as it ends, when their classes have long loaded; one not loaded says nothing
    local NEEDED={{"AttackReportManager","add_attack_result"},{"MinionDeathManager","set_dead"},{"PlayerInteracteeExtension","stopped"},
        {"PlayerCharacterStateKnockedDown","on_enter"},{"PlayerCharacterStateDead","on_enter"},{"PlayerHuskHealthExtension","fixed_update"}}
    local function dealt(data)
        for _,p in pairs(data and data.members or {})do for _,g in pairs(p.groups or {})do for _,b in pairs(g)do if (b.reported or 0)>0 then return true end end end end
        return false
    end
    -- a match a game patch took part of says so and counts in no record, streak or average (history_recalculation.lua); a loss of
    -- Talents & Blessings alone leaves the rest of it whole. Damage that never came is not known, never 0
    function C.settle_lost(m)
        if not m or m.history_recorded or m.context.difficulty=="psykhanium"then return end
        local faults={}
        for tag in pairs(lost)do faults[tag]=true end
        local classes=rawget(_G,"CLASS")
        for _,e in ipairs(NEEDED)do local class=classes and rawget(classes,e[1])if type(class)=="table"and class[e[2]]==nil then faults["missing "..e[1].."."..e[2]]=true end end
        local none=not dealt(m.team_damage)
        if none and not faults["missing AttackReportManager.add_attack_result"]then
            local seen=0;for _,s in ipairs(m.combat_timeline and m.combat_timeline.segments or {})do seen=seen+(s.last_ms-s.start_ms)end
            none=not m.interrupted and seen>=180000;if none then faults["no attack reports"]=true end
        end
        if none then m.part_lost="damage";m.team_damage,m.party_records,m.enemy_kill_counts,m.damage,m.kill_categories=nil,nil,nil,nil,nil end
        for tag in pairs(faults)do m.collector_faults=m.collector_faults or {};m.collector_faults[tag]=true;if tag~=TALENTS then m.part_lost=m.part_lost or "part"end end
    end
    local Mission
    local function mission_time(...)return Mission.mission_time(...)end
    local function marker(...)return Mission.marker(...)end
    local Faction=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/havoc_faction")
    local Private=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/private_games")
    local Loadouts=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/operative_loadout")
    local Armor = game("scripts/utilities/attack/armor", {armor_type=function()return "unknown"end})
    local CircumstanceTemplates=game("scripts/settings/circumstance/circumstance_templates")
    local MutatorTemplates=game("scripts/settings/mutator/mutator_templates")
    -- a modifier's shown name, or nil when the game has none for it
    local function modifier_label(key)
        if type(key)~="string" then return end
        local label=Localize(key)
        if type(label)=="string" and label~="" and label~=key and not label:find("<unlocalized",1,true) then return label end
    end
    local Attack = game("scripts/utilities/attack/attack")
    local DamageCalculation = game("scripts/utilities/attack/damage_calculation")
    local Dodge = game("scripts/extension_systems/character_state_machine/character_states/utilities/dodge")
    local WeaponTemplate = game("scripts/utilities/weapon/weapon_template", {current_weapon_template=function()end})
    local SocialNames=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/social_names")
    -- I/O's own work inside a hook runs contained, so a fault in it is told once and never stops the game's call or the frame.
    local trace=mod.io_slow_trace
    local failed={}
    local function contained(tag,ok,...)
        if not ok and mod.io_collector_fault then mod.io_collector_fault(tag)end
        if not ok and not failed[tag] then failed[tag]=true;mod:error("I/O collector %s: %s",tag,tostring((...))) end
        return ok,...
    end
    local function invoke(fn, ...)
        local began=trace and trace.start()
        local ok,err=pcall(fn,...)
        if trace then trace.finish(fn,began)end
        if not ok then local info=debug and debug.getinfo and debug.getinfo(fn,"S")
            contained("callback at "..tostring(info and info.source and info.source:match("[^/]+$"))..":"..tostring(info and info.linedefined),false,err)end
    end
    -- the level's own special condition, read live, so no match takes another's
    local function special_condition()local manager=Managers.state.circumstance;if manager and manager.circumstance_name then local ok,name=pcall(manager.circumstance_name,manager);return ok and name or nil end end
    mod:hook_safe("CinematicSceneSystem","init",function(system)Mission:scene_init(system)end)
    mod:hook("CinematicManager","update",function(func,manager,...)
        invoke(function()
            local story=manager._active_story
            Mission:cinematic_update(manager,story)
        end)
        return func(manager,...)
    end)
    local Timeline=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/combat_timeline")
    local Damage=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/collector_damage")(mod,api,C,Timeline,mission_time)
    local timeline=Damage.timeline

    -- Watched presence entries can publish a profile at the title screen,
    -- before UIManager's callback has a local player to dereference.
    mod:hook("UIManager", "event_player_profile_updated", function(func, ui, ...)
        local manager = Managers.player
        -- only a player manager that can say there is no local player yet holds the call back; one that cannot, as after a rename, or fails, never does
        local ok,player=true,manager;if manager and manager.local_player_safe then ok,player=pcall(manager.local_player_safe,manager,1)end;if ok and not player then return end
        return func(ui, ...)
    end)


    local RunResume=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/run_resume")
    local PsykerEligibility=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/psyker_eligibility")
    local Context
    local function crystalline(unit)
        local p=Context.player_of(unit);if not p then return false end
        return PsykerEligibility.crystalline(type(p.profile)=="function" and p:profile())
    end
    local HyperCritical=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/hyper_critical")
    local ClassEvents
    local hyper_report
    local BossIdentity=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/boss_identity")
    local live_context
    Context=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/collector_context")(
        mod,api,C,WeaponTemplate,Loadouts,SocialNames,BossIdentity,crystalline,invoke,
        function(...)return live_context(...)end)
    local local_unit,extension,field,breed=Context.local_unit,Context.extension,Context.field,Context.breed
    local enemy_display,is_enemy,human=Context.enemy_display,Context.is_enemy,Context.human
    local identity,member,peril_players=Context.identity,Context.member,Context.peril_players
    live_context=function(action, category, template)
        local c=Context.observe_context(action,category,template)
        if not c then return end
        Mission:observe_context(c)
        local m=api.tracker().mission
        if m then
            -- found private only part way in, what it already wrote went under its real mode, which its save has the rebuild put right
            if c.private_game==true then if m.context.private_game~=true and not m.context.solo and not Private.on()then m.private_late=true end;m.context.private_game=true elseif m.context.private_game==nil then m.context.private_game=c.private_game end
            c.private_game=m.context.private_game
            m.context.mission_instance=m.context.mission_instance or c.mission_instance
            m.context.mission_name=m.context.mission_name or c.mission_name
            m.context.mission_display_name=m.context.mission_display_name or c.mission_display_name
            if C.clock>=(m.next_modifier_sample or 0) then invoke(function()
                m.next_modifier_sample=C.clock+2
                local chosen,circumstance_name={},special_condition()
                if circumstance_name then chosen[#chosen+1]=circumstance_name;m.context.circumstance=circumstance_name end
                local difficulty=Managers.state.difficulty
                local havoc=difficulty and difficulty.get_parsed_havoc_data and difficulty:get_parsed_havoc_data()
                Faction.capture(m.context,havoc)
                for _,id in ipairs(havoc and havoc.circumstances or {}) do chosen[#chosen+1]=id end
                local modifiers=m.context.modifiers or {};m.context.modifiers=modifiers
                for _,id in ipairs(chosen) do
                    local template=CircumstanceTemplates[id];local ui=template and template.ui
                    if ui and tostring(ui.icon or ""):find("maelstrom",1,true) then m.context.maelstrom=true end
                    modifiers[id]=modifier_label(template and (template.display_name or ui and ui.display_name)) or modifiers[id]
                end
                local manager=Managers.state.mutator
                for id in pairs(manager and manager._mutators or {}) do
                    local template=MutatorTemplates[id]
                    modifiers[id]=modifier_label(template and (template.display_name or template.name)) or modifiers[id]
                end
            end) end
            Context.sample_loadout(m)
        end
        -- the frame a context was last built in, for the callers that only ask whether there is one
        C.live_frame=C.frame
        return c
    end
    C.context = live_context
    local Incidents=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/collector_incidents")(mod,api,C,{
        local_unit=local_unit,extension=extension,field=field,breed=breed,enemy_display=enemy_display,human=human,member=member,
        live_context=live_context,crystalline=crystalline,Timeline=Timeline,timeline=timeline,player_of=Context.player_of,mission_time=mission_time,
        BossIdentity=BossIdentity,PsykerEligibility=PsykerEligibility,SocialNames=SocialNames})
    local confirmed_dodge=Incidents.confirmed_dodge
    local barrel_key,barrel_colour,barrel_actor,barrel_report=Incidents.barrel_key,Incidents.barrel_colour,Incidents.barrel_actor,Incidents.barrel_report
    local combat_report=Incidents.combat_report
    local helper,pickup,observe_control=Incidents.helper,Incidents.pickup,Incidents.observe_control
    local sample_controls,survival=Incidents.sample_controls,Incidents.survival
    -- Talents & Blessings reads the most game files; without them everything else still records. It hooks nothing until it has loaded whole
    local loaded,Attribution=pcall(function()return mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/attribution_collector")(mod,api)end)
    if not loaded then
        lost[TALENTS]=true;mod:error("I/O %s: %s",TALENTS,tostring(Attribution))
        mod.io_attribution_lucky,mod.io_attribution_ammo_returned=nil,nil
        Attribution={report=function()end,update=function()end}
    end
    mod=Attribution.collector_mod or mod
    local Measurements=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/measurement_collector")(mod,api,C,{local_unit=local_unit,extension=extension,context=live_context,is_enemy=is_enemy,enemy_display=enemy_display,peril_players=peril_players,identity=identity,invoke=invoke})
    -- The gameplay function is always called unchanged; errors in collection
    -- are isolated. Only the original gameplay errors propagate normally.
    local PartyWeapon=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/party_weapon")
    local Attacks=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/collector_attacks")(mod,api,C,{
        Armor=Armor,Attack=Attack,DamageCalculation=DamageCalculation,Damage=Damage,local_unit=local_unit,
        extension=extension,breed=breed,enemy_display=enemy_display,is_enemy=is_enemy,context=live_context,
        Experimental=Measurements,invoke=invoke,contained=contained,PartyWeapon=PartyWeapon,player_of=Context.player_of})
    local dot_report,dps_report,pack,drain_attacks=Attacks.dot_report,Attacks.dps_report,Attacks.pack,Attacks.drain_attacks
    mod:hook_safe(Dodge, "sucessful_dodge", function(unit, attacker, attack_type, dodge_type)
        invoke(confirmed_dodge, unit, dodge_type, attack_type)
    end)
    -- Only the melee subset of the server dodge signal counts.
    local function private_dodge(name, player, attack_type, dodge_type)
        if name == "hook_dodged_attack" and player then confirmed_dodge(player.player_unit, dodge_type, attack_type) end
    end
    mod:hook_safe("StatsManager", "record_private", function(_, name, player, breed_name, attack_type, dodge_type)
        invoke(private_dodge, name, player, attack_type, dodge_type)
    end)
    -- Dedicated-server melee evasion is also signalled through this exclusive
    -- sound RPC. Resolve the alias instead of guessing an audio resource name.
    mod:hook_safe("PlayerUnitFxExtension", "trigger_exclusive_wwise_event", function(fx, event_name)
        if C.support then invoke(C.support.sound,fx,event_name)end
        invoke(function()
            if fx._unit ~= local_unit() then return end
            if event_name == "wwise/events/player/play_player_dodge_ranged_success" then
                return
            end
            local loadout = fx._visual_loadout_extension
            if not loadout then return end
            local ok, name = loadout:resolve_gear_sound("dodge_success_melee")
            if ok and name == event_name then confirmed_dodge(fx._unit, "dodge", "melee") end
        end)
    end)
    local environmental = {barrel = true, liquid = true, vomit = true, corruption = true,
        grimoire = true, daemonhost_corruption = true, toxic_gas = true, damage_volume = true}
    local function report(profile, target, attacker, weakspot, damage, result, attack_type, measurement)
        if not api.enabled() then return end
        local own=local_unit();if target~=own and attacker~=own then return end
        local c = live_context()
        if not c then return end
        if target == local_unit() then
            -- an overhead that goes through a block is reported as blocked with the damage it did
            if result~="dodged"and ((damage or 0)>0 or result=="toughness_absorbed"or result=="toughness_absorbed_melee"or result=="toughness_broken"or result=="knock_down"or result=="died")then
                local data,t=timeline();if data then Timeline.reset(data,t,result)end
            end

            local enemy = is_enemy(attacker)
            local excluded = false
            for word in pairs(environmental) do if (profile.name or ""):find(word, 1, true) then excluded = true; break end end
            if enemy and attack_type=="melee" and not excluded and ((damage or 0) > 0 or result == "toughness_absorbed") then
                api.tracker():damage_received(c, "enemy_attack"); 
            elseif enemy and attack_type=="melee" and result == "dodged" then confirmed_dodge(target, "dodge", "melee") end
        end
        -- a hit on a body is no kill, and one still in doubt is a kill once it is known to be
        local killed=result=="died"and not Damage.false_kill()
        ClassEvents.report(profile,target,attacker,damage,killed and result or result=="died"and "damaged"or result)
        if result=="died"and not killed and attacker==own then Damage.when_known(function(k)if k then ClassEvents.report(profile,target,attacker,0,"died")end end)end
        if attacker~=own then return end
        if attack_type=="shout" or attack_type=="arc" or attack_type==nil and PartyWeapon.UNTYPED[profile.name] then
            Damage.weapon_report(profile,target,attacker,damage,result,attack_type,measurement)
            return
        end
        if attack_type~="melee" and attack_type~="ranged" and attack_type~="explosion" then return end
        -- Range counters do not depend on attack timing/correlation. Ownership
        -- and enemy identity come from the existing confirmed damage report.
        -- only an enemy's ranged or explosion report keeps a distance, so only that one is read
        local distance
        if (attack_type=="ranged"or attack_type=="explosion")and is_enemy(target)then
            if own and Unit.alive(target)and Unit.alive(own)then distance=Vector3.distance(Unit.world_position(own,1),Unit.world_position(target,1))end
            Measurements.distance_report(attack_type,killed,distance,measurement and measurement.useful)
            if result=="died"and not killed then Damage.when_known(function(k)if k then Measurements.distance_kill(attack_type,distance)end end)end
        end
        local context,armour,calculated,health=Attacks.match_report(profile,target,attacker,weakspot,damage,result,attack_type,measurement,distance,killed)
        Damage.weapon_report(profile,target,attacker,damage,result,attack_type,measurement,context,armour,calculated,health)
    end
    local Grouping=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/enemy_grouping")
local last_enemy_attack=setmetatable({},{__mode="k"})
local EnemyCatalog=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/enemy_catalog")
    local party_kill
    local Barrels=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/barrel_tracking")
    local barrel_tracking=Barrels.new();local collect_team_damage
    Incidents.bind_barrels(Barrels,barrel_tracking)
    local Bosses=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/collector_bosses")(mod,api,C,{
        breed=breed,extension=extension,is_enemy=is_enemy,enemy_display=enemy_display,local_unit=local_unit,context=live_context,member=member,
        marker=marker,timeline=timeline,Timeline=Timeline,BossIdentity=BossIdentity,EnemyCatalog=EnemyCatalog,invoke=invoke,
        Grouping=Grouping,last_enemy_attack=last_enemy_attack,kill_minute=Damage.kill_minute,predicted_kill=Attacks.predicted_kill,found_kill=Damage.found_kill})
    local watch_prophet,sample_prophet=Bosses.watch_prophet,Bosses.sample_prophet
    local boss_report_credit,kill_credit=Bosses.boss_report_credit,Bosses.kill_credit
    local function died(target,attacker,profile)boss_report_credit(target,attacker,profile,"died");kill_credit(target,attacker,profile);if party_kill then party_kill(target,attacker)end end
    Damage.bind_credit(died)
    mod:hook_safe("MinionDeathManager","die",function(_,target,attacker,_,_,_,profile)
        -- the game calls this again for a hit on a body still falling over, which is nobody's kill
        local board=target and BLACKBOARDS and BLACKBOARDS[target];if board and board.death and board.death.hit_during_death then return end
        invoke(Damage.dead,target);invoke(died,target,attacker,profile)
    end)
    local Support=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/collector_support")(mod,api,{member=member,local_unit=local_unit,invoke=invoke})
    C.support=Support
    local BlitzSources=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/blitz_sources")
    -- one argument for every hit the timeline takes, which keeps its own row of it
    local timeline_hit={}
    -- the game's returns, held only when there are any: a report returns none
    local function held(...)if select("#",...)>0 then return pack(...)end end
    -- the session goes with the weapon that dealt it: the hits it has are kept ready to save and a new session begins
    local function close_bench()
        Context.rebench();if api.melee_swapped then api.melee_swapped()end
    end
    local function in_timeline(profile,target,attacker,weakspot,damage,result,attack_type,critical,measurement)
        if api.enabled()and attacker==local_unit()and is_enemy(target)and type(damage)=="number"and damage>=0 then
            local data,t=timeline()
            if data then
                local b=breed(target);local armour=Armor.armor_type(target,b,nil,attack_type)
                -- a tick of the player's own grenade fire pool names no attack type: kept as its blast is, so the mission's graph sorts it as the squad tally does
                local kind=attack_type;if kind==nil and profile and BlitzSources.pool(profile.name,Context.player_of(attacker))then kind="explosion"end
                local aimed=not (profile and BlitzSources.profiles[profile.name]=="brain_burst")
                local h=timeline_hit;h.damage=damage;h.useful=measurement and measurement.useful;h.profile=profile and profile.name;h.attack_type=kind;h.result=result
                h.weakspot=aimed and weakspot;h.critical=aimed and critical;h.shield=armour=="void_shield"
                Timeline.hit(data,t,h)
            end
        end
        if api.enabled()and attacker==local_unit()and not target and type(damage)=="number"and damage>=0 then
            -- a report that leaves the enemy out, as a client's killing blows do, is still the player's damage: it goes in the timeline with
            -- what landed left unknown, so the mission graph's bars add up to the Your Damage beside them, and is still counted as unresolved
            local data,t=timeline();if data then local coverage=data.segments[#data.segments].coverage;coverage.unresolved_target_reports=(coverage.unresolved_target_reports or 0)+1
                local aimed=not (profile and BlitzSources.profiles[profile.name]=="brain_burst")
                local h=timeline_hit;h.damage=damage;h.useful=nil;h.profile=profile and profile.name;h.attack_type=attack_type;h.result=result
                h.weakspot=aimed and weakspot;h.critical=aimed and critical;h.shield=nil
                Timeline.hit(data,t,h)
            end
        end
    end
    -- each tally is contained on its own, so a fault in one costs the others no damage
    local function before_report(profile, target, attacker, weakspot, damage, result, attack_type, efficiency, critical)
        if C.bench and attacker==local_unit()then local m=api.tracker().mission;if m and Context.swapped(m)then invoke(close_bench);live_context()end end
        if Support and (result=="blocked"or result=="died")then invoke(Support.report,target,attacker,result)end
        local attack_breed=breed(attacker)
        if attack_breed and attack_breed.breed_type=="minion"and not BossIdentity.is_boss(attack_breed)and (attack_type=="melee"or attack_type=="ranged")then last_enemy_attack[attacker]=attack_type end
        local measurement
        if collect_team_damage then local ok,v=contained("squad damage",pcall(collect_team_damage,profile,target,attacker,weakspot,damage,result,attack_type,efficiency,critical));if ok then measurement=v end end
        if hyper_report then invoke(hyper_report,profile,target,attacker,result,attack_type,critical)end
        invoke(in_timeline,profile,target,attacker,weakspot,damage,result,attack_type,critical,measurement)
        invoke(dps_report,profile,target,attacker,damage,result,attack_type)
        return measurement
    end
    local function after_report(manager, profile, target, attacker, weakspot, damage, result, attack_type, measurement)
        if barrel_report then barrel_report(target,attacker)end
        local no_kill=Damage.no_kill()
        if not no_kill then boss_report_credit(target,attacker,profile,result)end
        if result=="died" and not no_kill and not manager._is_server then kill_credit(target,attacker,profile,damage,weakspot,attack_type) end
        if not dot_report(profile,target,attacker,damage,result,attack_type) then report(profile, target, attacker, weakspot, damage, result, attack_type,measurement) end
    end
    mod:hook("AttackReportManager", "add_attack_result", function(func,manager, profile, target, attacker, direction, position, weakspot, damage, result, attack_type, efficiency, critical,...)
        local began=trace and trace.start()
        local ok,measurement=contained("add_attack_result",pcall(before_report,profile,target,attacker,weakspot,damage,result,attack_type,efficiency,critical))
        if trace then trace.finish("attack before",began)end
        if not ok then measurement=nil end
        local returns=held(func(manager,profile,target,attacker,direction,position,weakspot,damage,result,attack_type,efficiency,critical,...))
        local told=result=="died"and Damage.false_kill()and "damaged"or result
        if told~=result and Damage.in_doubt()then Damage.when_known(function(k)Attribution.report(manager,profile,target,attacker,weakspot,damage,k and result or told,attack_type,critical)end)
        else invoke(Attribution.report,manager,profile,target,attacker,weakspot,damage,told,attack_type,critical,measurement and measurement.breed)end
        began=trace and trace.start()
        contained("add_attack_result",pcall(after_report,manager,profile,target,attacker,weakspot,damage,result,attack_type,measurement))
        if trace then trace.finish("attack after",began)end
        if returns then return unpack(returns,1,returns.n)end
    end)

    local DepartureTracking=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/departure_tracking")
    Incidents.bind_combat({DepartureTracking=DepartureTracking,EnemyCatalog=EnemyCatalog,Grouping=Grouping,
        Hazards=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/hazard_sources")})
    ClassEvents=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/collector_class_events")(mod,api,C,{
        local_unit=local_unit,extension=extension,field=field,identity=identity,breed=breed,is_enemy=is_enemy,
        crystalline=crystalline,context=live_context,invoke=invoke,WeaponTemplate=WeaponTemplate,
        HyperCritical=HyperCritical,found_kill=Damage.found_kill})
    local hyper_register=ClassEvents.hyper_register
    hyper_report=ClassEvents.hyper_report
    local Compact=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/team_damage")
    local Party=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/party_records")
    Damage.bind_squad({Compact=Compact,Party=Party,PartyWeapon=PartyWeapon,
        local_unit=local_unit,breed=breed,Armor=Armor,member=member,is_enemy=is_enemy,enemy_display=enemy_display,Grouping=Grouping,last_enemy_attack=last_enemy_attack,
        BossIdentity=BossIdentity,extension=extension,EnemyCatalog=EnemyCatalog,Context=Context,Experimental=Measurements,
        Loadouts=Loadouts,WeaponTemplate=WeaponTemplate,invoke=invoke,predicted_kill=Attacks.predicted_kill,awaiting=Attacks.awaiting})
    party_kill,collect_team_damage=Damage.party_kill,Damage.collect_team_damage
    local finish_compact=Damage.finish_compact
    -- a health init means the handle now holds a new enemy, so drop what the old one left keyed on it
    Damage.install_health_hooks(watch_prophet,function(unit)Context.forget(unit);Bosses.forget(unit);ClassEvents.forget(unit);Attacks.forget(unit);if Support then Support.forget(unit)end;last_enemy_attack[unit]=nil end)
    local hot_joining=false
    mod:hook("HazardPropExtension","hot_join_sync",function(func,e,...)
        local old=hot_joining;hot_joining=true;local result=pack(func(e,...));hot_joining=old;return unpack(result,1,result.n)
    end)
    mod:hook("HazardPropExtension","set_current_state",function(func,e,state,...)
        local previous=e._current_state;local idle=previous=="idle";local result=pack(func(e,state,...))
        if state=="idle"and previous and not idle and not hot_joining then invoke(function()Barrels.refill(barrel_tracking,api.tracker().mission,barrel_key(e._unit))end)end
        if (idle and state=="triggered"or previous=="triggered"and state=="exploding")and not hot_joining then invoke(function()
            if Barrels.transition(barrel_tracking,api.tracker().mission,barrel_key(e._unit),barrel_colour(e),C.clock,state)then api.tracker().dirty=true;end
        end)end
        return unpack(result,1,result.n)
    end)
    mod:hook("HazardPropExtension","add_damage",function(func,e,amount,actor,direction,attacker,...)
        local previous=e._current_state;local idle=previous=="idle";local result=pack(func(e,amount,actor,direction,attacker,...))
        if e._is_server and (idle and e._current_state~="idle"or previous=="triggered"and e._current_state=="exploding")then invoke(function()
            if Barrels.hit(barrel_tracking,api.tracker().mission,barrel_key(e._unit),barrel_colour(e),barrel_actor(attacker),C.clock,false,idle and "first"or "second")then api.tracker().dirty=true;end
        end)end
        return unpack(result,1,result.n)
    end)
    mod:hook_safe("AttackReportManager","_process_attack_result",function(_,data)invoke(combat_report,data)end)
    local FieldImprovisation=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/field_improvisation")
    local Roster=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/operative_roster")
    local ClutchTracking=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/clutch_tracking")
    Incidents.bind_controls({FieldImprovisation=FieldImprovisation,Roster=Roster,ClutchTracking=ClutchTracking,hyper_register=hyper_register})
    -- Dedicated-server explosions replicate their owning operative to clients.
    mod:hook_safe("WeaponSystem","rpc_trigger_husk_explosion",function(_,_,template_id,position,_,_,_,owner_id)
        invoke(function()
            local names=NetworkLookup and NetworkLookup.explosion_templates
            if not names then return end
            if names[template_id]~="warp_charge_overload" then return end
            local spawner=Managers.state and Managers.state.unit_spawner
            local unit=owner_id and spawner and spawner:unit(owner_id)
            if unit then survival(unit,"peril_detonated") end
        end)
    end)
    for class_name,state in pairs({PlayerCharacterStateKnockedDown="knocked_down",PlayerCharacterStatePounced="pounced",PlayerCharacterStateNetted="netted",PlayerCharacterStateMutantCharged="mutant_charged",PlayerCharacterStateDead="dead",PlayerCharacterStateHogtied="hogtied",PlayerCharacterStateFalling="falling",PlayerCharacterStateWarpGrabbed="warp_grabbed"}) do
        local entered=state
        mod:hook_safe(class_name,"on_enter",function(_,unit)invoke(observe_control,unit,entered,true)end)
        if class_name~="PlayerCharacterStateDead" then
            mod:hook_safe(class_name,"on_exit",function(_,unit,_,next_state)
                if type(next_state)=="string" then invoke(observe_control,unit,next_state,true) end
            end)
        end
    end
    mod:hook_safe("PlayerInteracteeExtension","stopped",function(self,result,actor)
        if C.support then invoke(C.support.stopped,self,result,actor)end
        invoke(function()
            if result~="success" then return end
            local key=member(self._unit);local state=key and Incidents.control_state(key)
            if state=="knocked_down" or state=="hogtied" then pickup(self._unit,actor) end
        end)
    end)
    local Notifications=game("scripts/utilities/player_assist_notifications")
    do mod:hook_safe(Notifications,"show_notification",function(target,actor,kind)
        if target~=actor and (kind=="saved" or kind=="rescued") then invoke(helper,target,actor);if C.support then invoke(C.support.raised,target,actor)end end
    end) end
    mod:hook_safe("PlayerManager","_show_assist_notification",function(self,peer,kind)
        invoke(function()
            if (kind=="saved" or kind=="rescued") and type(self.player)=="function" then local player=self:player(peer,1);if player then helper(local_unit(),player.player_unit);if C.support then C.support.raised(local_unit(),player.player_unit)end end end
        end)
    end)
    -- a Sister's Syringe names who used it and on whom to every client; it can land on someone who needs no help up
    mod:hook_safe("PlayerManager","_show_team_assist_notification",function(self,peer,id,target_peer,target_id,kind)
        if kind=="syringe_dauntless"and C.support then invoke(function()
            local owner,player=self:player(peer,id),self:player(target_peer,target_id);local actor,target=owner and owner.player_unit,player and player.player_unit
            C.support.syringe(actor)
            local from=C.support.raised(target,actor);if from=="knocked_down"or from=="hogtied"then helper(target,actor)end
        end)end
    end)
    local function syringe(owner,target,from_state)
        if owner and (from_state=="knocked_down" or from_state=="hogtied") then helper(target,owner.player_unit) end
    end
    mod:hook_safe("BtInjectSyringeAction","_send_revived_ally_telemetry",function(_,owner,target,from_state)invoke(syringe,owner,target,from_state)end)
    local function overload(action, settings)
        if settings and settings.overload_type == "warp_charge" then
            survival(action._player_unit, "peril_detonated")
        end
    end
    mod:hook_safe("ActionOverloadExplosion", "_explode", function(action, settings)invoke(overload, action, settings)end)
    -- This is the server's mission clock at initial synchronization, not
    -- elapsed time since this client finished loading. Fresh Havoc starts in
    -- the supplied logs synchronize near 1.6 s; late joins near 100/500 s.
    local Timing=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/mission_timing_diagnostics")(mod,api,C)
    mod:hook_safe("ProgressionManager","_parse_mission_stats",function(manager,eor)
        invoke(Timing.report,manager,eor)
    end)
    mod:hook_safe("AdaptiveClockHandlerClient", "rpc_sync_clock", function(_, clock_start, clock_offset, last_frame)
        invoke(function()Mission:sync_clock(clock_start)end)
        invoke(Timing.sync,clock_start,clock_offset,last_frame)
    end)
    -- the replicated game-mode transition, there even when a client skips the cinematic; only promoted after a confirmed win
    mod:hook_safe("GameModeCoopCompleteObjective","_change_state",function(_,new_state)
        if new_state=="outro_cinematic"then invoke(function()marker(api.tracker().mission,"outro_start")end)end
    end)
    mod:hook_safe("CinematicSceneSystem","play_cutscene",function(_,name,channel)
        if name=="outro_win"and channel==nil then invoke(function()marker(api.tracker().mission,"victory_request")end)end
        if name=="outro_fail"and channel==nil then invoke(function()marker(api.tracker().mission,"defeat_request")end)end
    end)
    mod:hook_safe("CinematicSceneSystem", "_play_cutscene", function(system, name, client_channel_id)
        invoke(function()
            Mission:play_cutscene(system,name,client_channel_id)
        end)
    end)
    local Trials=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/mortis_trials")
    Trials.install(mod,api,invoke)
    mod:hook_safe("GameModeManager", "_set_end_conditions_met", function(_, outcome)
        invoke(Trials.ended,outcome)
        invoke(function()Mission:end_conditions(outcome)end)
    end)
    mod:hook_safe("EndPlayerView","on_enter",function()
        invoke(function()Mission:end_screen()end)
    end)
    Mission=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/collector_mission")(mod,api,C,{
        Context=Context,Damage=Damage,RunResume=RunResume,Timeline=Timeline,DepartureTracking=DepartureTracking,
        Attacks=Attacks,Incidents=Incidents,Bosses=Bosses,SocialNames=SocialNames,Experimental=Measurements,Attribution=Attribution,
        timeline=timeline,sample_prophet=sample_prophet,sample_controls=sample_controls,drain_attacks=drain_attacks,
        finish_compact=finish_compact,live_context=live_context,invoke=invoke,Timing=Timing})

    -- a mission is left with its enemies gone: what is kept by enemy goes too, as a weak table never lets go of the game's own unit handles.
    -- Not at a boundary, which can come once the next mission's enemies are there
    function C.leave()
        Damage.leave();Attacks.leave();Bosses.leave();if Support then Support.leave()end
        for unit in pairs(last_enemy_attack)do last_enemy_attack[unit]=nil end
    end
    ClassEvents.install_ammo_hooks()
    local update=C.update
    C.update=function(self,...)
        local result=update(self,...);local m=api.tracker().mission
        Damage.refresh_squad(m);invoke(Damage.sample_doubts)
        if Support then invoke(Support.update,self.clock)end
        if m then invoke(Trials.update)end
        if C.melee_swapped then invoke(close_bench)end

        return result
    end
    -- a mission joined late or picked up after a mods reload has no start, only how long it has been tracked, from the first frame it is asked for; it lasted at least that
    function C:tracked_seconds()
        local m=api.tracker().mission
        if not m or m.context.difficulty=="psykhanium"then return end
        if m.tracked_from==nil then m.tracked_from=mission_time()end;if not m.tracked_from then return end
        return Mission.elapsed(m,m.tracked_from)
    end
    if Attribution.install then invoke(Attribution.install)end
    return C
end












