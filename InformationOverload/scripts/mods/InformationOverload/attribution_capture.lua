-- Hands local hits, incoming hits and enemy reports to the attribution runtime, with incoming eligibility.
return function(mod, api, discovery)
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
    local session, mission
    local function clock()
        local manager=Managers.time
        if manager and (not manager.has_timer or manager:has_timer("gameplay")) then
            return manager:time("gameplay")
        end
    end
    function P.enabled()
        return mod.stage1_enabled()
    end
    local function current()
        if not P.enabled() then return end
        local active = api.tracker().mission
        if mission and active~=mission then
            generic("stop")
            mission=nil
        end
        if not active then return end
        if active ~= mission then
            mission = active
            session = {controls=setmetatable({},{__mode="k"})}
        end
        return session
    end
    -- the pipeline tests reach the capture session through this
    function P.session() return P.enabled() and session or nil end
    -- the runtime owns the mission's attribution table
    local function exclude(reason)
        local attribution=mission and generic("attribution",mission)
        if attribution then attribution.exclusions[reason]=(attribution.exclusions[reason] or 0)+1 end
    end
    function P.tick(unit,player)
        local run=current()
        if not run or not unit then return end
        if discovery then discovery.loadout(run,player) end
        local t=clock()
        if not t or run.last_sample and t-run.last_sample<0.1 then return end
        run.last_sample=t
        generic("tick",run,unit,t)
    end
    function P.wants(event,scope)
        local run=current()
        return run and generic("wants",event,scope)
    end
    function P.control(unit,name)
        if not unit or not name then return end
        local run=current()
        if run then run.controls[unit]=name end
    end
    function P.crit_check(unit,attack_type,wielded_slot)
        local run=current()
        if run then generic("crit",run,unit,attack_type,wielded_slot)end
    end
    function P.exclude_incoming(reason)
        if current() then exclude(reason) end
    end
    function P.block(attack_type)
        local run=current()
        if run then generic("block",run,nil,attack_type) end
    end
    function P.target_hit(profile,target,relationship,attack_type)
        local run=current()
        if run then generic("target",run,target,relationship,attack_type,nil,nil,profile)end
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
    function P.finish_incoming(unit,observation)
        if observation.state then P.control(unit,observation.state)end
    end
    -- the hooks pass only hits that landed; with no observed state a hit is not counted
    function P.attacker_hit(victim,attacker,relationship,attack_type,observation)
        local run=current()
        if run and observation and observation.eligible then generic("attacker",run,attacker,relationship,attack_type)end
    end
    function P.incoming(unit,attacker,profile,attack_type,amount,observation)
        local run=unit and current()
        if not run then return end
        if observation and observation.eligible then generic("incoming",run,unit,attacker,profile,attack_type,amount)
        else exclude(observation and "already_downed" or "unobserved_state")end
    end
    -- one table per swing or shot: the runtime groups a swing's hits by it
    function P.begin(id, category)
        if current() then return {id=id,category=category} end
    end
    -- a living minion's body, not a shield; the game keeps HEALTH_ALIVE true while alive and clears it on death
    function P.live_enemy(target,breed,zone,own)
        if not breed or breed.breed_type~="minion" then return false end
        if HEALTH_ALIVE and not HEALTH_ALIVE[target] then return false end
        local _,shield=Weakspot.hit_weakspot(breed,zone,own)
        return not shield and Armor.armor_type(target,breed,zone)~="void_shield"
    end
    -- the one gate for local hits: melee, or ranged inside one of our shots, dealt by the local player
    function P.contact(attack,target,profile,args,own,breed_of)
        local ranged=args.attack_type=="ranged"
        if ranged then
            if not attack or attack.category~="ranged" then return end
        elseif args.attack_type~="melee" then return
        elseif attack and attack.category=="ranged" then attack=nil end
        if not target or not profile or not own or (args.attacking_unit_owner_unit or args.attacking_unit)~=own then return end
        local run=current()
        if not run then return end
        local data=ScriptUnit.has_extension(own,"unit_data_system")
        if data and data.is_resimulating then return end
        local breed=breed_of and breed_of(target)
        local hit={target=tostring(target),enemy=P.live_enemy(target,breed,args.hit_zone_name,own),attack_type=args.attack_type}
        generic("before_hit",run,hit,args,target,own,breed,profile,attack)
        return hit
    end
    function P.result(hit, result)
        if not hit then return end
        hit.damage=result[1]
        hit.weakspot=result[5]
        if current() and hit.enemy then generic("impact",hit) end
    end
    return P
end
