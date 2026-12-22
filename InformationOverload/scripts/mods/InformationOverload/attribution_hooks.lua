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
    -- probe.generic is read here, not as an argument, so a missing runtime skips the call and the game's own function still runs
    local function generic(label,name,...)
        local runtime=probe.generic
        local fn=runtime and runtime[name]
        if fn then return call(label,fn,...)end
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
    -- one attack for the whole action: a sweep, or the Melta Gun's beam, which shoots over many frames
    local function held(action,category)
        local attack=sweeps[action]
        if not attack then attack=begin(category);sweeps[action]=attack end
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
            generic('native crit bonus','crit_bonus',context.unit,context.kind,false,context.slot,context.pre)
        end
        return unpack(result,1,result.n)
    end)
    local checking=setmetatable({},{__mode='k'})
    local function crit_check(func,action,is_melee,is_ranged,auto,should_crit,...)
        if checking[action]then return func(action,is_melee,is_ranged,auto,should_crit,...)end
        checking[action]=true
        local slot=action._inventory_component and action._inventory_component.wielded_slot
        local eligible=should_crit or slot~="slot_combat_ability" and slot~="slot_grenade_ability"
        -- ranged figures are for guns and staffs: Assail rolls from the grenade slot and thrown shivs from the melee slot
        if is_ranged and slot~="slot_secondary" then eligible=false end
        if probe.enabled() and action==starting_sweep and is_melee and eligible and not auto then
            call("melee crit opportunity",probe.crit_check,action._player_unit,nil,slot)
        elseif probe.enabled()and is_ranged and eligible and not auto and local_action(action)then
            call("ranged crit opportunity",probe.crit_check,action._player_unit,'ranged',slot)
        end
        if probe.enabled()and is_ranged and eligible and local_action(action)then generic('guaranteed crit','forced_crit',action,auto)end
        local previous=crit_context
        local context
        if probe.enabled()and eligible and not auto and (is_melee or is_ranged)and local_action(action)and generic('crit bonus scope','crit_bonus_enabled')then
            context={unit=action._player_unit,kind=is_melee and 'melee'or 'ranged',slot=slot}
            context.pre=generic('guarantee precheck','crit_begin',action,context.kind)
        end
        crit_context=context
        local result=pack(func(action,is_melee,is_ranged,auto,should_crit,...))
        if context and not context.sampled then generic('bypassed crit bonus','crit_bonus',context.unit,context.kind,true,context.slot,context.pre)end
        crit_context=previous
        checking[action]=nil
        return unpack(result,1,result.n)
    end
    -- The game copies inherited methods; patch the concrete action classes too.
    for _,class in ipairs({'ActionWeaponBase','ActionSweep','ActionSweepAllies','ActionMeleeExplosive','ActionShoot','ActionShootHitScan','ActionShootPellets',
        'ActionShootProjectile','ActionShootBeam','ActionShootFlamerGas','ActionShootFlamerGasBurst','ActionSpawnProjectile','ActionChainLightning','ActionExplosion'})do
        observer:wrap(class,'_check_for_critical_strike',crit_check)
    end
    observer:after("PlayerUnitBuffExtension","add_proc_event",function(ext,event,params)
        if probe.enabled() then generic("proc event","proc_event",ext,event,params) end
    end)
    for _,method in ipairs({"rpc_add_buff","rpc_add_buff_with_stacks"})do
        observer:after("PlayerUnitBuffExtension",method,function(ext,_,_,_,index)
            if probe.enabled() then generic("buff added","buff_added",ext,index) end
        end)
    end
    observer:after("ActionSweep","finish",function(action)sweeps[action]=nil end)
    observer:wrap("ActionSweep","_process_hit",function(func,action,...)
        if not probe.enabled() or not local_action(action) then return func(action,...) end
        local previous=scope
        scope=call("sweep contact",held,action,"melee")
        local result=pack(func(action,...))
        scope=previous
        return unpack(result,1,result.n)
    end)
    local function ranged_shot(class,method,whole)
        observer:wrap(class,method,function(func,action,...)
            local template=action._weapon_template
            local name=template and template.name
            if not probe.enabled() or not local_action(action) or scope and scope.category=="ranged"
                or type(name)=="string" and name:find("force_staff",1,true) then
                return func(action,...)
            end
            local previous=scope
            if whole then scope=call("beam shot",held,action,"ranged")else scope=call("direct ranged shot",begin,"ranged")end
            local result=pack(func(action,...))
            scope=previous
            return unpack(result,1,result.n)
        end)
    end
    ranged_shot("ActionShootHitScan","_shoot")
    ranged_shot("ActionShootPellets","_process_hits")
    observer:after("ActionShootBeam","start",function(action)sweeps[action]=nil end)
    ranged_shot("ActionShootBeam","_shoot",true)
    observer:after("ActionShootBeam","finish",function(action)sweeps[action]=nil end)
    -- capture decides which hits count
    local function contact(target,profile,...)
        local args={}
        for i=1,select("#",...),2 do local k,v=select(i,...);args[k]=v end
        return probe.contact(scope,target,profile,args,player_unit(),breed)
    end
    observer:wrap(Attack,"execute",function(func,target,profile,...)
        if not probe.enabled() then return func(target,profile,...) end
        local hit=call("local contact",contact,target,profile,...)
        local generic_previous=generic('hit scope','enter',hit)
        local report_previous=generic('report scope','enter_report',generic('enemy pre-hit state','execution_state',hit,target,profile,...))
        local result=pack(func(target,profile,...))
        generic('report scope','enter_report',report_previous)
        generic('hit scope','enter',generic_previous)
        call("impact result",probe.result,hit,result)
        return unpack(result,1,result.n)
    end)
    local function target_report(profile,target,attacker,attack_type,own)
        local state=Managers.state
        local spawn=state and state.player_unit_spawn
        local owner=spawn and spawn:owner(attacker)
        if attacker~=own and not owner then return end
        local sides=state and state.extension and state.extension:system("side_system")
        local by_unit=sides and sides.side_by_unit
        local operative=owner and owner.player_unit or attacker
        if attacker~=own and by_unit and by_unit[own]~=by_unit[operative] then return end
        local relationship=(attacker==own or operative==own)and "local" or "ally"
        if not probe.wants("enemy_target",relationship) then return end
        local b=target and breed(target)
        if not b or b.breed_type~="minion" then return end
        probe.target_hit(profile,target,relationship,attack_type)
    end
    local function attacker_report(target,attacker,attack_type,taken,own,observation)
        if not taken then return end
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
        probe.attacker_hit(target,attacker,target==own and "local" or "ally",attack_type,observation)
        return true
    end
    local function report(manager,profile,target,attacker,weakspot,amount,result,attack_type,critical,dead_breed)
        if not probe.enabled() then return end
        local own=player_unit()
        generic('effect reports','report',profile,target,attacker,result,amount,attack_type,critical,weakspot,dead_breed)
        local victim_scope=target==own and "local" or "ally"
        -- a hit that landed: not blocked or dodged, and it took toughness or health
        local taken=result~="blocked" and result~="dodged" and (result=="toughness_absorbed" or result=="toughness_absorbed_melee"
            or result=="toughness_broken" or type(amount)=="number" and amount>0)
        local observation
        if own and target and (target==own or probe.wants('enemy_attacker','ally'))then
            local spawn=Managers.state and Managers.state.player_unit_spawn
            local owner=spawn and spawn:owner(target)
            if target==own or owner and owner.player_unit==target then observation=call('incoming state',probe.incoming_state,target)end
        end
        local incoming_handled
        if own and target and probe.wants("enemy_attacker",victim_scope) then
            incoming_handled=call("enemy attacker report",attacker_report,target,attacker,attack_type,taken,own,observation)
        end
        if own and target==own then
            if result=="blocked" then call("shared block",probe.block,attack_type) end
            local source=attacker and breed(attacker)
            if source and source.breed_type=="minion" then
                if taken then call("incoming observation",probe.incoming,own,attacker,profile,attack_type,amount,observation)end
            elseif not incoming_handled and result~="blocked" and result~="dodged" and type(amount)=="number" and amount>0 then
                call("excluded incoming source",probe.exclude_incoming,"unresolved_local_source")
            end
        end
        local attacker_scope=attacker==own and "local" or "ally"
        if own and attacker and type(amount)=="number" and amount>0
            and probe.wants("enemy_target",attacker_scope) then
            call("target report",target_report,profile,target,attacker,attack_type,own)
        end
        if observation then call('incoming state transition',probe.finish_incoming,target,observation)end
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
                        if state then probe.control(unit,state.state_name) end
                    end
                end)
            end
        end
    end}
end

