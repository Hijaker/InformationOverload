return function(mod, api, discovery, target_debuffs, rules)
    local P = {}
    local generic_errors={}
    local function generic(method,...)
        if not P.generic then return end
        local ok,value=pcall(P.generic[method],...)
        if ok then return value end
        if not generic_errors[method]then generic_errors[method]=true;mod:error("Attribution %s: %s",method,tostring(value))end
    end
    local Weakspot=require("scripts/utilities/attack/weakspot")
    local Armor=require("scripts/utilities/attack/armor")
    local DamageSettings=require("scripts/settings/damage/damage_settings")
    P.far_range=DamageSettings.ranged_far
    
    P.talents = {
        {"Punching Above One's Weight", "broker_passive_damage_vs_elites_monsters"},
        {"The Sweet Spot", "broker_passive_increased_weakspot_damage"},
        {"Fly Like a Butterfly", "broker_passive_ninja_grants_crit_chance"},
        {"Quick and Deadly", "broker_passive_close_range_damage_on_dodge"},
        {"Hive City Brawler", "broker_passive_dr_damage_tradeoff_on_stamina"},
    }
    P.rules=rules
    P.catalogue=discovery and discovery.catalogue or {}
    local session, mission, rpc, executing
    local function clock()
        local manager=Managers.time
        if manager and (not manager.has_timer or manager:has_timer("gameplay")) then
            return manager:time("gameplay")
        end
    end
    function P.enabled()
        return mod.stage1_enabled()
    end
    function P.ranged_enabled()
        return P.enabled() and mod:get("direct_ranged")==true
    end
    function P.diagnostics()
        return P.enabled() and mod:get("report_diagnostics")==true
    end
    function P.target_trace()
        return target_debuffs and P.enabled() and mod:get("target_debuff_trace")==true
            and (mod:get("enemy_buffs_player")==true or mod:get("enemy_buffs_team")==true)
    end
    function P.toxin_trace()
        return P.enabled() and mod:get("targeted_toxin_trace")==true
    end
    function P.target_scope(relationship)
        local setting=relationship=="local" and "enemy_buffs_player" or "enemy_buffs_team"
        return P.target_trace() and mod:get(setting)==true
    end
    function P.stop_diagnostics()
        if session then session.pending={} end
        executing=nil
    end
    local function current()
        if not P.enabled() then return end
        local active = api.tracker().mission
        if mission and active~=mission then
            generic("stop")
            local finished=session
            mission=nil
            finished.finished=true
            if P.on_finished then P.on_finished(finished) end
        end
        if not active then return end
        if active ~= mission then
            mission = active
            session = {origin=active.timing_origin or 0, attacks={}, hits={}, ranged_hits={}, reports={}, rule_counts={}, assists={}, incoming_exclusions={}, controls=setmetatable({},{__mode="k"}), samples={}, pending={}, incoming={}, target_hits={}, target_hits_dropped=0, toxin_hits={}, toxin_hits_dropped=0, enemy_states={buff_states={},discovery_index={},discovery_dropped=0}, buff_states={}, discovery_index={}, discovery_dropped=0, dropped=0}
        end
        if active and session then
            active.attribution=active.attribution or {version=1,counts={},assists={},exclusions={}}
            session.rule_counts=active.attribution.counts
            session.assists=active.attribution.assists
            session.incoming_exclusions=active.attribution.exclusions
        end
        return active and session
    end
    function P.session() return P.enabled() and session or nil end
    local function append(run, list, item, limit)
        if list==run.samples then list[1]=item end
        return item
    end
    local function sample(run, unit, t, event)
        local needs=rules and rules.sample_needs and rules.sample_needs(run,event,'local')
        local broad=discovery and mod:get('broad_buff_discovery')==true
        if needs and not next(needs)and not broad then return {known=false,active={}}end
        local all=needs==nil
        local head=all or needs.headtaker;local wrath=all or needs.wrath
        local active=all or needs.active;local brawler=all or needs.brawler_dr;local balance=all or needs.good_balance
        local ext=ScriptUnit.has_extension(unit,'buff_system')
        local buffs=ext and (ext._buffs or ext._buffs_by_index)
        local state={t=t,known=buffs~=nil,active={}}
        if buffs then if head then state.headtaker=0 end;if wrath then state.wrath=0 end;if balance then state.good_balance=false end end
        for _,buff in pairs(buffs or {})do
            local name=buff._template_name or buff._template and buff._template.name
            if name then
                local field=head and name:match('_increase_power_on_hit_child$')and 'headtaker'
                    or wrath and name:match('_chained_hits_increases_melee_cleave_child$')and 'wrath'
                if field and type(buff.stat_buff_stacking_count)=='function'then
                    local ok,value=pcall(buff.stat_buff_stacking_count,buff)
                    if ok and type(value)=='number'then state[field]=math.max(state[field],value)end
                end
                if active or brawler then for i,talent in ipairs(P.talents)do
                    if (active or i==5 and brawler)and (name==talent[2]or name:sub(1,#talent[2]+1)==talent[2]..'_')then
                        if i==3 or i==4 then if buff.is_proc_active then state.active[i]=buff:is_proc_active(t)end else state.active[i]=true end
                        if i==5 and brawler then state.brawler=buff._template end
                    end
                end end
                if balance and name=='zealot_damage_reduction_after_dodge'then
                    state.good_balance=nil
                    if type(buff.is_proc_active)=='function'then local ok,value=pcall(buff.is_proc_active,buff,t);if ok and type(value)=='boolean'then state.good_balance=value end end
                end
            end
        end
        if broad then state.buff_state_id=discovery.snapshot(run,buffs,t)end
        if brawler then
            local data=ScriptUnit.has_extension(unit,'unit_data_system');local stamina=data and data:read_component('stamina')
            state.stamina=stamina and stamina.current_fraction
            if state.brawler and state.stamina then state.brawler_dr=(state.brawler.damage_reduction_multiplier or 0)*state.stamina end
        end
        state.brawler=nil
        return state
    end
    function P.tick(unit,player)
        local run=current()
        if not run or not unit then return end
        run.origin=mission.timing_origin or run.origin
        if discovery then discovery.loadout(run,player) end
        local t=clock()
        if not t or run.last_sample and t-run.last_sample<0.1 then return end
        run.last_sample=t
        generic("tick",run,unit,t)
        append(run,run.samples,sample(run,unit,t),40000)
        if not P.diagnostics() then return end
        local pending={}
        for _, hit in ipairs(run.pending) do
            if t-hit.t<=2 then pending[#pending+1]=hit end
        end
        run.pending=pending
    end
    local function observe(run,event,scope,data)
        if rules then rules.observe(run,event,scope,data) end
    end
    function P.rule_wants(event,scope)
        local run=current()
        return run and ((rules and rules.wants(run,event,scope))or generic("wants",event,scope))
    end
    function P.control(unit,name,scope)
        if not unit or not name then return end
        local run=current()
        if not run then return end
        local previous=run.controls[unit]
        if name==previous then return end
        run.controls[unit]=name
    end
    function P.crit_check(unit,attack_type)
        local run=current()
        if run then generic("crit",run,unit,attack_type)end
    end
    function P.exclude_incoming(reason)
        local run=current()
        if run then run.incoming_exclusions[reason]=(run.incoming_exclusions[reason] or 0)+1 end
    end
    function P.block(attack_type)
        local run=current()
        if run then observe(run,"block","local",{attack_type=attack_type});generic("block",run,nil,attack_type) end
    end
    function P.target_hit(manager,profile,target,relationship,attack_type,result,own,breed_name)
        local run=current()
        local t=run and clock()
        if not t then return end
        generic("target",run,target,relationship,attack_type,nil,nil,profile)
        local diagnostic=P.target_scope(relationship)
        if not diagnostic and not (rules and rules.wants(run,'enemy_target',relationship))then return end
        local ext=target and ScriptUnit.has_extension(target,"buff_system")
        local buffs=ext and (ext._buffs or ext._buffs_by_index)
        local state_id
        if diagnostic and discovery and type(buffs)=="table" then
            state_id=discovery.snapshot(run.enemy_states,buffs,t,own)
        end
        local state=target_debuffs.read(target)
        if rules and rules.wants(run,"enemy_target",relationship) then
            local found={}
            for _,buff in pairs(type(buffs)=="table" and buffs or {}) do
                local name=buff._template_name or buff._template and buff._template.name
                if name=="zealot_bled_enemies_take_more_damage_effect" then found[name]=true end
            end
            observe(run,"enemy_target",relationship,{readable=type(buffs)=="table",buffs=found,skullcrusher=state.skullcrusher})
        end
        if not diagnostic then return end
        if #run.target_hits>=40000 then run.target_hits_dropped=run.target_hits_dropped+1;return end
        run.target_hits[#run.target_hits+1]={t=t,target=target and tostring(target),breed=breed_name,enemy_buff_state_id=state_id,
            attacker=relationship,profile=profile and profile.name,attack_type=attack_type,
            result=result,source=rpc and "server_rpc" or manager._is_server and "host_report" or "client_report",
            state=state}
    end
    local inactive_states={knocked_down=true,dead=true}
    function P.incoming_state(unit)
        local run=current();if not run or not unit then return end
        local data=ScriptUnit.has_extension(unit,'unit_data_system')
        local component=data and type(data.read_component)=='function'and data:read_component('character_state')
        local state=component and component.state_name
        local previous=run.controls[unit]
        local eligible
        if inactive_states[state]then eligible=previous~=nil and not inactive_states[previous]
        else eligible=state~=nil or not inactive_states[previous]end
        return {state=state,eligible=eligible}
    end
    function P.finish_incoming(unit,relationship,observation)
        if observation.state then P.control(unit,observation.state,relationship)end
    end
    function P.toxin_hit(profile,victim,attacker,relationship,attack_type,result,breed_name,observation)
        local run=current()
        local t=run and clock()
        if not t then return end
        observation=observation or P.incoming_state(victim)
        local legacy=rules and rules.wants(run,'enemy_attacker',relationship)
        if observation and observation.eligible then generic("attacker",run,attacker,relationship,attack_type)end
        if not P.toxin_trace()and not legacy then return end
        local ext=ScriptUnit.has_extension(attacker,"buff_system")
        local buffs=ext and (ext._buffs or ext._buffs_by_index)
        local normal,monster
        if type(buffs)=="table" then
            normal,monster=false,false
            for _,buff in pairs(buffs) do
                local name=buff._template_name or buff._template and buff._template.name
                if name=="toxin_damage_debuff" then normal=true end
                if name=="toxin_damage_debuff_monster" then monster=true end
            end
        end
        local victim_state
        local data=ScriptUnit.has_extension(victim,"unit_data_system")
        if data and type(data.read_component)=="function" then
            local ok,value=pcall(function() return data:read_component("character_state").state_name end)
            if ok then victim_state=value end
        end
        if observation and observation.eligible then
            observe(run,"enemy_attacker",relationship,{normal=normal,monster=monster})
        end
        if not P.toxin_trace() then return end
        if #run.toxin_hits>=40000 then run.toxin_hits_dropped=run.toxin_hits_dropped+1;return end
        run.toxin_hits[#run.toxin_hits+1]={t=t,victim_scope=relationship,victim=tostring(victim),
            attacker=tostring(attacker),breed=breed_name,profile=profile and profile.name,attack_type=attack_type,
            result=result,normal=normal,monster=monster,victim_state=victim_state,
            source=rpc and "server_rpc" or "non_rpc_report"}
    end
    function P.incoming(unit,attacker,profile,attack_type,result,amount,observation)
        if not P.enabled() or not unit then return end
        if result=="blocked" or result=="dodged" then return end
        local landed=result=="toughness_absorbed" or result=="toughness_absorbed_melee" or result=="toughness_broken"
        if not landed and not (type(amount)=="number" and amount>0) then return end
        local run=current()
        local t=run and clock()
        if not t then return end
        local state
        local eligible=observation and observation.eligible
        if observation==nil then eligible=run.controls[unit]~='knocked_down'end
        if eligible then
            state=sample(run,unit,t,'incoming')
            observe(run,"incoming","local",{state=state,attack_type=attack_type})
            generic("incoming",run,unit,attacker,profile,attack_type,amount)
        else
            run.incoming_exclusions.already_downed=(run.incoming_exclusions.already_downed or 0)+1
        end
        append(run,run.incoming,{id=#run.incoming+1,t=t,source="report_receipt",
            attacker=attacker and tostring(attacker),profile=profile and profile.name,attack_type=attack_type,
            result=result,state=state,timeline=run.samples[#run.samples]},40000)
    end
    function P.begin(id, category)
        local run=current()
        if run then return append(run,run.attacks,{id=id,t=clock(),category=category,contacts={},enemies={},seen={}},20000) end
    end
    function P.close(attack)
        if not attack or attack.closed then return end
        attack.closed=true
        attack.closed_t=clock()
        local run=current()
        if attack.category=="melee" and run and rules and rules.wants(run,"cleave","local") then
            local n=0
            for _ in pairs(attack.enemies) do n=n+1 end
            if n>0 then observe(run,"cleave","local",{targets=n}) end
        end
    end
    function P.kind(target,breed,enemy,zone,own)
        local tags=breed and breed.tags or {}
        local name=breed and breed.name or ""
        local _,shield=Weakspot.hit_weakspot(breed,zone,own)
        if enemy and Armor.armor_type(target,breed,zone)=="void_shield" then return "Captain shield" end
        if shield then
            return name:find("bulwark") and "Bulwark shield" or tags.captain and "Captain shield"
                or name:find("vanguard") and "Vanguard shield" or "Other shield"
        end
        if enemy then
            return HEALTH_ALIVE and HEALTH_ALIVE[target]==false and "Already dead enemy" or "Enemy"
        end
        if ScriptUnit.has_extension(target,"hazard_prop_system") or ScriptUnit.has_extension(target,"prop_health_system") then
            return "Breakable"
        end
        return "unknown"
    end
    function P.collision(attack,target,kind,source)
        if not attack then return end
        local key=tostring(target)
        local contact_key=key.."|"..kind
        local seen=attack.seen[contact_key]
        if seen then seen[source]=true;return end
        attack.seen[contact_key]={target=key,kind=kind,t=clock(),[source]=true}
        attack.contacts[kind]=(attack.contacts[kind] or 0)+1
        if kind=="Enemy" then attack.enemies[key]=true end
    end
    function P.contact(attack,target,profile,args,own,breed,enemy)
        local ranged=args.attack_type=="ranged"
        if ranged then
            if not attack or attack.category~="ranged" or not P.ranged_enabled() then return end
        elseif args.attack_type~="melee" then return
        elseif attack and attack.category=="ranged" then attack=nil end
        local run=current()
        if not run or not target or not profile or not own or (args.attacking_unit_owner_unit or args.attacking_unit)~=own then return end
        local data=ScriptUnit.has_extension(own,"unit_data_system")
        if data and data.is_resimulating then return end
        local t=clock()
        if not t then return end
        local tags=breed and breed.tags or {}
        local zone=args.hit_zone_name
        local kind=P.kind(target,breed,enemy,zone,own)
        local hit={t=t,target=tostring(target),profile=profile.name,kind=kind,elite=breed and (tags.elite or tags.monster or false),
            zone=zone,state=sample(run,own,t,ranged and 'ranged_impact'or 'impact'),attack=attack and attack.id}
        local rows=ranged and run.ranged_hits or run.hits
        hit.attack_type=args.attack_type
        hit.id=#rows+1
        hit.timeline=run.samples[#run.samples]
        if Unit.alive(own) and Unit.alive(target) then
            hit.distance=Vector3.distance(Unit.world_position(own,1),Unit.world_position(target,1))
        end
        generic("before_hit",run,hit,args,target,own,breed,profile,attack)
        if not append(run,rows,hit,40000) then return end
        if attack then
            P.collision(attack,target,kind,"local_execute")
            if kind=="Enemy" then attack.enemy_events=(attack.enemy_events or 0)+1 end
        end
        if not ranged and P.diagnostics() then run.pending[#run.pending+1]=hit end
        return hit
    end
    function P.enter(hit)
        local previous=executing
        executing=hit
        return previous
    end
    function P.result(hit, result)
        if not hit then return end
        hit.damage=result[1]
        hit.result=result[2]
        hit.weakspot=result[5]
        local run=current()
        if run and hit.kind=="Enemy" then
            observe(run,hit.attack_type=="ranged" and "ranged_impact" or "impact","local",hit)
            generic("impact",hit)
        end
    end
    function P.report(manager, profile, target, weakspot, result, attack_type)
        if attack_type~="melee" or not P.diagnostics() then return end
        local run=current()
        local t=run and clock()
        if not t then return end
        local row={id=#run.reports+1,t=t,target=target and tostring(target),profile=profile and profile.name,weakspot=weakspot,
            result=result,source=rpc and "Server RPC" or manager._is_server and "Host scoreboard" or "Client scoreboard"}
        if not append(run,run.reports,row,40000) then return end
        local match,count=nil,0
        if row.target and row.profile then
            if executing and executing.target==row.target and executing.profile==row.profile then
                match,count=executing,1
            else
                for _, hit in ipairs(run.pending) do
                    if not (hit.pairs and hit.pairs[row.source]) and t-hit.t>=0 and t-hit.t<=2 and hit.target==row.target and hit.profile==row.profile then
                        match,count=hit,count+1
                    end
                end
            end
        end
        row.candidate_count=count
        if count==1 and not (match.pairs and match.pairs[row.source]) then
            match.pairs=match.pairs or {}
            match.pairs[row.source]=row
            row.match="paired"
            row.contact_id=match.id
        else
            row.match=count>1 and "ambiguous" or "unmatched"
        end
    end
    return P
end
