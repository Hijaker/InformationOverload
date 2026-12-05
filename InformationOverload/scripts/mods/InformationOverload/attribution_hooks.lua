return function(observer,probe)
    local Attack=require("scripts/utilities/attack/attack")
    local CriticalStrike=require("scripts/utilities/attack/critical_strike")
    local scope,sequence=nil,0
    local sweeps=setmetatable({},{__mode="k"})
    local errors={}
    local function call(label,fn,...)
        local ok,value=pcall(fn,...)
        if not ok then
            if not errors[label] then errors[label]=true;observer:error("Attribution %s: %s",label,tostring(value)) end
            return
        end
        return value
    end
    local function pack(...) return {n=select("#",...),...} end
    local function player_unit()
        local player=Managers.player and Managers.player:local_player_safe(1)
        return player and player.player_unit
    end
    local function local_action(action)
        local unit=player_unit()
        if not unit or action._player_unit~=unit then return end
        local data=ScriptUnit.has_extension(unit,"unit_data_system")
        if data and data.is_resimulating then return end
        return unit
    end
    local function breed(unit)
        local data=unit and ScriptUnit.has_extension(unit,"unit_data_system")
        return data and data:breed()
    end
    local function begin(category)
        sequence=sequence+1
        return probe.begin(sequence,category)
    end
    local function sweep(action)
        local attack=sweeps[action]
        if not attack then attack=begin("melee");sweeps[action]=attack end
        return attack
    end
    local starting_sweep
    observer:wrap("ActionSweep","start",function(func,action,...)
        sweeps[action]=nil
        if not probe.enabled() or not local_action(action) then return func(action,...) end
        local previous=starting_sweep
        starting_sweep=action
        local result=pack(func(action,...))
        starting_sweep=previous
        return unpack(result,1,result.n)
    end)
    local crit_context
    observer:wrap(CriticalStrike,'chance',function(func,...)
        if not crit_context then return func(...)end
        local result=pack(func(...))
        local context=crit_context
        if context and not context.sampled then
            context.sampled=true
            call('native crit bonus',probe.generic.crit_bonus,context.unit,context.kind,false,context.slot,context.pre)
        end
        return unpack(result,1,result.n)
    end)
    local checking=setmetatable({},{__mode='k'})
    local function crit_check(func,action,is_melee,is_ranged,auto,should_crit,...)
        if checking[action]then return func(action,is_melee,is_ranged,auto,should_crit,...)end
        checking[action]=true
        local slot=action._inventory_component and action._inventory_component.wielded_slot
        local eligible=should_crit or slot~="slot_combat_ability" and slot~="slot_grenade_ability"
        if probe.enabled() and action==starting_sweep and is_melee and eligible and not auto then
            call("melee crit opportunity",probe.crit_check,action._player_unit)
        elseif probe.enabled()and is_ranged and eligible and not auto and local_action(action)then
            call("ranged crit opportunity",probe.crit_check,action._player_unit,'ranged')
        end
        if probe.enabled()and is_ranged and eligible and local_action(action)and probe.generic then call('guaranteed crit',probe.generic.forced_crit,action,auto)end
        local previous=crit_context
        local context
        if probe.enabled()and eligible and not auto and (is_melee or is_ranged)and local_action(action)and probe.generic and probe.generic.crit_bonus and (not probe.generic.crit_bonus_enabled or call('crit bonus scope',probe.generic.crit_bonus_enabled))then
            context={unit=action._player_unit,kind=is_melee and 'melee'or 'ranged',slot=slot}
            if probe.generic.crit_begin then context.pre=call('guarantee precheck',probe.generic.crit_begin,action,context.kind)end
        end
        crit_context=context
        local result=pack(func(action,is_melee,is_ranged,auto,should_crit,...))
        if context and not context.sampled then call('bypassed crit bonus',probe.generic.crit_bonus,context.unit,context.kind,true,context.slot,context.pre)end
        crit_context=previous
        checking[action]=nil
        return unpack(result,1,result.n)
    end
    -- The game copies inherited methods; patch the concrete action classes too.
    for _,class in ipairs({'ActionWeaponBase','ActionSweep','ActionShootHitScan','ActionShootPellets'})do
        observer:wrap(class,'_check_for_critical_strike',crit_check)
    end
    observer:after("ActionSweep","finish",function(action)
        if probe.enabled() then probe.close(sweeps[action]) end
        sweeps[action]=nil
    end)
    observer:after("ActionSweep","_exit_damage_window",function(action,_,_,aborted)
        if not probe.enabled() or not local_action(action) then return end
        local attack=call("sweep end",sweep,action)
        if attack then attack.sweep_complete=not aborted;probe.close(attack) end
    end)
    observer:wrap("ActionSweep","_process_hit",function(func,action,t,target,actor,units,settings,position,direction,zone,...)
        local unit=probe.enabled() and local_action(action)
        if not unit then return func(action,t,target,actor,units,settings,position,direction,zone,...) end
        local previous=scope
        scope=call("sweep contact",function()
            local attack=sweep(action)
            if target then
                local b=breed(target)
                probe.collision(attack,target,probe.kind(target,b,b and b.breed_type=="minion",zone,unit),"sweep_collision")
            end
            return attack
        end)
        local result=pack(func(action,t,target,actor,units,settings,position,direction,zone,...))
        scope=previous
        return unpack(result,1,result.n)
    end)
    local function ranged_shot(class,method)
        observer:wrap(class,method,function(func,action,...)
            local template=action._weapon_template
            local name=template and template.name
            if not probe.ranged_enabled() or not local_action(action) or scope and scope.category=="ranged"
                or type(name)=="string" and name:find("force_staff",1,true) then
                return func(action,...)
            end
            local previous=scope
            local shot=call("direct ranged shot",begin,"ranged")
            scope=shot
            local result=pack(func(action,...))
            scope=previous
            if shot then probe.close(shot) end
            return unpack(result,1,result.n)
        end)
    end
    ranged_shot("ActionShootHitScan","_shoot")
    ranged_shot("ActionShootPellets","_process_hits")
    local function contact(target,profile,...)
        local args={}
        for i=1,select("#",...),2 do local k,v=select(i,...);args[k]=v end
        if args.attack_type~="melee" and not (args.attack_type=="ranged" and scope and scope.category=="ranged") then return end
        local own=player_unit()
        if not own or (args.attacking_unit_owner_unit or args.attacking_unit)~=own then return end
        local b=breed(target)
        return probe.contact(scope,target,profile,args,own,b,b and b.breed_type=="minion")
    end
    observer:wrap(Attack,"execute",function(func,target,profile,...)
        if not probe.enabled() then return func(target,profile,...) end
        local hit=call("local contact",contact,target,profile,...)
        local diagnostics=probe.diagnostics()
        local previous=diagnostics and probe.enter(hit and hit.attack_type=="melee" and hit or nil)
        local generic_previous=probe.generic and probe.generic.enter(hit)
        local report_previous
        if probe.generic and probe.generic.execution_state then
            local state=call('enemy pre-hit state',probe.generic.execution_state,hit,target,profile,...)
            report_previous=probe.generic.enter_report(state)
        end
        local result=pack(func(target,profile,...))
        if probe.generic and probe.generic.execution_state then probe.generic.enter_report(report_previous)end
        if probe.generic then probe.generic.enter(generic_previous)end
        if diagnostics then probe.enter(previous) end
        call("impact result",probe.result,hit,result)
        return unpack(result,1,result.n)
    end)
    local function target_report(manager,profile,target,attacker,attack_type,result,own)
        local state=Managers.state
        local spawn=state and state.player_unit_spawn
        local owner=spawn and spawn:owner(attacker)
        if attacker~=own and not owner then return end
        local sides=state and state.extension and state.extension:system("side_system")
        local by_unit=sides and sides.side_by_unit
        local operative=owner and owner.player_unit or attacker
        if attacker~=own and by_unit and by_unit[own]~=by_unit[operative] then return end
        local relationship=(attacker==own or operative==own)and "local" or "ally"
        if not probe.target_scope(relationship) and not probe.rule_wants("enemy_target",relationship) then return end
        local b=target and breed(target)
        if not b or b.breed_type~="minion" then return end
        probe.target_hit(manager,profile,target,relationship,attack_type,result,own,b and b.name)
    end
    local function toxin_report(profile,target,attacker,attack_type,result,amount,own,observation)
        local landed=result=="toughness_absorbed" or result=="toughness_absorbed_melee" or result=="toughness_broken"
        if result=="blocked" or result=="dodged" or not (landed or type(amount)=="number" and amount>0) then return end
        if target~=own then
            local state=Managers.state
            local spawn=state and state.player_unit_spawn
            local owner=spawn and spawn:owner(target)
            if not owner or owner.player_unit~=target then return end
            local sides=state.extension and state.extension:system("side_system")
            local by_unit=sides and sides.side_by_unit
            if by_unit and by_unit[own]~=by_unit[target] then return end
        end
        local b=breed(attacker)
        if not b then
            probe.exclude_incoming("unresolved_enemy_source")
            return true
        end
        if b.breed_type~='minion'then return true end
        probe.toxin_hit(profile,target,attacker,target==own and "local" or "ally",attack_type,result,b.name,observation)
        return true
    end
    local function report(manager,profile,target,attacker,weakspot,amount,result,attack_type,critical)
        if not probe.enabled() then return end
        local own=player_unit()
        if probe.generic then call('effect reports',probe.generic.report,profile,target,attacker,result,amount,attack_type,critical)end
        local victim_scope=target==own and "local" or "ally"
        local observation
        if own and target and probe.incoming_state and (target==own or probe.toxin_trace()or probe.rule_wants('enemy_attacker','ally'))then
            local spawn=Managers.state and Managers.state.player_unit_spawn
            local owner=spawn and spawn:owner(target)
            if target==own or owner and owner.player_unit==target then observation=call('incoming state',probe.incoming_state,target)end
        end
        local incoming_handled
        if own and target and (probe.toxin_trace() or probe.rule_wants("enemy_attacker",victim_scope)) then
            incoming_handled=call("targeted toxin report",toxin_report,profile,target,attacker,attack_type,result,amount,own,observation)
        end
        if own and target==own then
            if result=="blocked" then call("shared block",probe.block,attack_type) end
            local source=attacker and breed(attacker)
            if source and source.breed_type=="minion" then
                call("incoming observation",probe.incoming,own,attacker,profile,attack_type,result,amount,observation)
            elseif not incoming_handled and result~="blocked" and result~="dodged" and type(amount)=="number" and amount>0 then
                call("excluded incoming source",probe.exclude_incoming,"unresolved_local_source")
            end
        end
        local attacker_scope=attacker==own and "local" or "ally"
        if own and attacker and type(amount)=="number" and amount>0
            and (probe.target_trace() or probe.rule_wants("enemy_target",attacker_scope)) then
            call("target debuff report",target_report,manager,profile,target,attacker,attack_type,result,own)
        end
        if probe.diagnostics() and attacker and attacker==player_unit() then
            call("scoreboard report",probe.report,manager,profile,target,weakspot,result,attack_type)
        end
        if observation and probe.finish_incoming then call('incoming state transition',probe.finish_incoming,target,victim_scope,observation)end
    end
    return {report=report,update=function()
        if probe.enabled() then
            local player=Managers.player and Managers.player:local_player_safe(1)
            local own=player and player.player_unit
            call("timeline",probe.tick,own,player)
            if own and Managers.player.players then
                call("control state",function()
                    for _,member in pairs(Managers.player:players()) do
                        local unit=member.player_unit
                        local ext=unit and ScriptUnit.has_extension(unit,"unit_data_system")
                        local state=ext and ext:read_component("character_state")
                        if state then probe.control(unit,state.state_name,unit==own and "local" or "ally") end
                    end
                end)
            end
        end
    end}
end

