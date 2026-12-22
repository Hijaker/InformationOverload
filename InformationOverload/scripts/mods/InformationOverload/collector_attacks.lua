-- Attack hooks and correlation state share the collector's routed tracker and tables.
return function(mod,api,C,deps)
    local Armor,Attack,DamageCalculation,Damage=deps.Armor,deps.Attack,deps.DamageCalculation,deps.Damage
    local local_unit,extension,breed=deps.local_unit,deps.extension,deps.breed
    local enemy_display,is_enemy,live_context=deps.enemy_display,deps.is_enemy,deps.context
    local Measurements,invoke,contained=deps.Experimental,deps.invoke,deps.contained
    local WeaponExplosions=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/weapon_explosions")
    local BossIdentity=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/boss_identity")
    local scope,processing_explosions
    local special_queues={}
    local action_ids=setmetatable({},{__mode="k"})
    local function pack(...) return {n=select("#",...),...} end
    -- flags: context marks known before the attack is queued (explosive, grenade)
    local function new_attack(action, category, flags)
        local c = live_context(action, category)
        if not c then return end
        local template=action._weapon_template
        -- a blitz or ability wielded as a weapon (missile launcher, transonic claw) is not the loadout's melee or ranged
        local wielded=action._wielded_slot
        if template and not c.grenade and (wielded==nil or wielded=="slot_primary" or wielded=="slot_secondary") then
            c.weapon_slot=deps.PartyWeapon.slot(template)
            if c.weapon_slot then
                local component=action._weapon_action_component
                local settings=action._action_settings or {}
                local powered=component and component.special_active_at_start
                    and (category=="melee" or settings.fire_special_configuration~=nil or deps.PartyWeapon.special_shell(template,settings)~=nil)
                c.weapon_special=deps.PartyWeapon.action_special(template,settings,c.weapon_slot,category)
                    or powered==true
            end
        end
        local explosion_profiles=category=="ranged" and WeaponExplosions.profiles(template)
        if type(explosion_profiles)=="table" and next(explosion_profiles) then c.explosive=true;c.hitscan_explosive=true end
        if flags then for k,v in pairs(flags) do if v then c[k]=v end end end
        -- measured before it is queued, so a fault here leaves no queued attack that never resolves
        local measurement=Measurements.attack(action,category)
        local id = api.tracker():begin_attack(c)
        C.attacks[id] = {action=action,id = id, context = c, measurement=measurement, start = C.clock, remaining = 0, closed = false}

        C.attacks[id].hitscan_explosions=type(explosion_profiles)=="table" and next(explosion_profiles) and explosion_profiles or nil
        return id
    end
    local function close_attack(id)
        local a = id and C.attacks[id]
        if a and not a.closed then a.closed = true; a.closed_at = C.clock end
    end
    -- a swing's attack, started once its damage window is reached; force starts it at the first damage it deals
    local function melee_attack(action, force)
        local id = action_ids[action]
        if not id then
            local component = action._action_sweep_component
            if force or component and component.sweep_state ~= "before_damage_window" then
                id = new_attack(action, "melee"); action_ids[action] = id
            end
        end
        return id
    end
    local function scoped_hook(class_name, method, before, after)
        local tag=class_name..":"..method
        mod:hook(class_name, method, function(func, action, ...)
            local previous = scope
            local ok,s=contained(tag,pcall(before,action,...))
            scope = ok and s or previous
            local result = pack(func(action, ...))
            if after then contained(tag,pcall(after,action,scope,...)) end
            scope = previous
            return unpack(result,1,result.n)
        end)
    end
    scoped_hook("ActionShootHitScan", "_shoot", function(action) return new_attack(action, "ranged") end,
        function(_, id) close_attack(id) end)
    -- Shotgun pellets may span several simulation frames; collect at the
    -- concrete damage-processing call, which executes once for the shell.
    scoped_hook("ActionShootPellets", "_process_hits", function(action) return new_attack(action, "ranged") end,
        function(_, id) close_attack(id) end)
    -- a Brain Burst picks its own hit zone, a head wherever the enemy has one: it is never a headshot, and neither adds to a headshot streak nor ends it
    scoped_hook("ActionDamageTarget", "_deal_damage", function(action) local id=new_attack(action,"ranged");if id then C.attacks[id].unaimed=true;api.tracker():attack_unaimed(id) end;return id end,
        function(_, id) close_attack(id) end)
    mod:hook_safe("ActionSweep", "start", function(action)
        invoke(function() action_ids[action] = nil end)
    end)
    -- a cancelled wind-up is not an attack
    scoped_hook("ActionSweep", "fixed_update", function(action)
        return melee_attack(action) or {action = action, category = "melee"}
    end, function(action, id)
        local component = action._action_sweep_component
        if type(id) == "table" then id = melee_attack(action) end
        -- a blade stuck in its enemy has its damage window behind it and is still sawing
        if component and component.sweep_state == "after_damage_window" and not component.is_sticky then close_attack(id) end
    end)
    mod:hook_safe("ActionSweep", "finish", function(action)
        invoke(function()
            local id = action_ids[action]
            close_attack(id); action_ids[action] = nil
        end)
    end)

    -- Every weapon projectile gets a launch record. Server/Psykhanium damage
    -- retains its unit identity; client reports can be used only when there is
    -- exactly one compatible live projectile, otherwise the whole shot is censored.
    local function launch_projectile(action,template,grenade)
        if not template then return end
        local profiles,explosion_profiles,explosive={},{},nil
        local function profile(p) if p and p.name then profiles[p.name]=true end end
        for _, stage in pairs(template.damage or {}) do
            if type(stage)=="table" then
                profile(stage.damage_profile)
                local explosion=stage.explosion_template
                if explosion then
                    profile(explosion.damage_profile);profile(explosion.close_damage_profile)
                    if explosion.damage_profile then explosion_profiles[explosion.damage_profile.name]=true end
                    if explosion.close_damage_profile then explosion_profiles[explosion.close_damage_profile.name]=true end
                    explosive=true
                end
            end
        end
        local id = new_attack(action,"ranged",{explosive=explosive,grenade=grenade})
        if not id then return end
        -- a mine or drone lies for many seconds and hits as nothing of the throw's: the throw is over as it leaves the hand
        if template.deployable then close_attack(id);return id end
        local a=C.attacks[id]
        a.projectile=true;a.template_name=template.name;a.profiles=profiles;a.explosion_profiles=explosion_profiles
        a.exact=action._is_server==true
        return id
    end
    scoped_hook("ActionShootProjectile", "_shoot", function(action, _, _, _, _, _, charge_or_config, fire_config)
        -- 1.14 adds dt and moves t to the front of the projectile call.
        local config = fire_config or charge_or_config
        if type(config) == "table" then
            return launch_projectile(action, config.projectile)
        end
    end)
    local ActionUtility=(C.game or require)("scripts/extension_systems/weapon/actions/utilities/action_utility")
    scoped_hook("ActionThrowGrenade","_spawn_projectile",function(action)
        local template=ActionUtility.projectile_template(action._ability_type,action._action_settings,action._weapon_template,action._ability_extension)
        return launch_projectile(action,template,true)
    end)
    -- A staff's orbs and a thrown shiv are made as their action starts and paid for as they leave, so the projectile can be seen before its
    -- attack begins: it waits here for it.
    local unclaimed=setmetatable({},{__mode="k"})
    -- what a blitz throws from the weapon in hand is not the weapon's
    local function from_weapon(action)
        local slot=action._wielded_slot
        return (slot==nil or slot=="slot_primary" or slot=="slot_secondary") and not action._ability_type
            and not WeaponExplosions.blitz_action(action._action_settings)
    end
    local function replaying()
        local data=extension(local_unit(),"unit_data_system");return data~=nil and data.is_resimulating==true
    end
    local function launch_spawned(action)
        -- the thrown shiv's class can hold this method already hooked
        if type(scope)=="number" and C.attacks[scope] and C.attacks[scope].action==action then return scope end
        if not from_weapon(action) or replaying() then return end
        local template=action:_projectile_template()
        local id=template and launch_projectile(action,template,false)
        local a=id and C.attacks[id];if not a then return end
        a.loose=true
        for unit,p in pairs(unclaimed)do
            if p.name==template.name and C.clock-p.at<=3 and (not a.unit or p.at<unclaimed[a.unit].at) then a.unit=unit end
        end
        if a.unit then C.projectiles[a.unit]=id;unclaimed[a.unit]=nil end
        return id
    end
    for _,class_name in ipairs({"ActionSpawnProjectile","ActionWeaponThrow"})do
        scoped_hook(class_name,"_pay_for_projectile",launch_spawned)
    end
    -- The server alone deals a Trauma Staff's blast, the lightning staff's cast and the Grenadier Gauntlet's punch blast, all at once: their
    -- reports are the cast's while it is the only one they fit, and it is over a second after the last of them.
    local function cast(action,explosion,profile)
        if not from_weapon(action) or replaying() then return end
        local profiles,explosion_profiles={},{}
        for _,p in ipairs({explosion and explosion.damage_profile or false,explosion and explosion.close_damage_profile or false})do
            if p and p.name then profiles[p.name]=true;explosion_profiles[p.name]=true end
        end
        if profile and profile.name then profiles[profile.name]=true end
        if not next(profiles)then return end
        local id=new_attack(action,"ranged",{explosive=explosion~=nil})
        local a=id and C.attacks[id];if not a then return end
        a.projectile=true;a.loose=true;a.destroyed_at=C.clock;a.profiles=profiles;a.explosion_profiles=explosion_profiles
        -- lightning picks its own spot on each enemy, so it is no headshot and no miss of one
        if profile then a.unaimed=true;api.tracker():attack_unaimed(id)end
        return id
    end
    local function blast(action)return cast(action,action._action_settings and action._action_settings.explosion_template)end
    scoped_hook("ActionExplosion","start",function(action,settings)return cast(action,settings and settings.explosion_template)end)
    scoped_hook("ActionMeleeExplosive","_explode",blast)
    scoped_hook("ActionChainLightning","finish",function(action)return cast(action,nil,action._action_settings and action._action_settings.damage_profile)end)
    -- The Melta Gun's beam deals its damage over many frames of one pull of the trigger, which is one attack.
    mod:hook_safe("ActionShootBeam","start",function(action)
        invoke(function() action_ids[action] = nil end)
    end)
    scoped_hook("ActionShootBeam","_shoot",function(action)
        local id=action_ids[action]
        if not id then id=new_attack(action,"ranged");action_ids[action]=id end
        return id
    end)
    mod:hook_safe("ActionShootBeam","finish",function(action)
        invoke(function() close_attack(action_ids[action]);action_ids[action] = nil end)
    end)
    local function attach_projectile(unit,owner,template_name)
        if owner~=local_unit() then return end
        local chosen
        if type(scope)=="number" and C.attacks[scope] and C.attacks[scope].projectile then chosen=scope end
        if not chosen then
            for id,a in pairs(C.attacks) do
                if a.projectile and not a.unit and a.template_name==template_name and (not chosen or id<chosen) then chosen=id end
            end
        end
        if chosen then C.projectiles[unit]=chosen;C.attacks[chosen].unit=unit
        elseif not C.projectiles[unit] then unclaimed[unit]={name=template_name,at=C.clock} end
    end
    local function damage_init(unit,data)attach_projectile(unit,data.owner_unit,data.projectile_template.name)end
    local function fx_init(unit,data)attach_projectile(unit,data.owner_unit,data.projectile_template_name)end
    mod:hook_safe("ProjectileDamageExtension","init",function(_,ctx,unit,data)invoke(damage_init,unit,data)end)
    mod:hook_safe("ProjectileFxExtension","init",function(fx,ctx,unit,data)invoke(fx_init,unit,data)end)
    mod:hook_safe("ProjectileFxExtension","destroy",function(fx)
        invoke(function()
            if fx._unit then unclaimed[fx._unit]=nil end
            local id=C.projectiles[fx._unit];local a=id and C.attacks[id]
            if a then a.destroyed_at=C.clock; end
        end)
    end)
    -- A ragdoll is never attacked: the game only pushes it about, naming the player for a shot or swing, and nobody for a blast. A
    -- projectile's own strike is told below. The attack that struck it struck a body.
    local function body(target,id)
        if not id or not is_enemy(target) then return end
        if type(id)=="table" then id=melee_attack(id.action,true);scope=id end
        if id then api.tracker():attack_body(id) end
    end
    local function ragdoll(target,attacker)
        if attacker~=nil then if attacker==local_unit() then body(target,scope) end;return end
        local system=processing_explosions;local queue=system and system._queued_explosions
        if not queue then return end
        for i=queue[0],system._queued_explosion_request_index-1 do
            local data=queue[i];local own=special_queues[data]
            local id=own and own.id or C.projectiles[data.attacking_unit]
            if id then for j=1,data.num_hit_units do if data[(j-1)*2+1]==target then body(target,id);break end end end
        end
    end
    mod:hook_safe((C.game or require)("scripts/utilities/minion_death"),"attack_ragdoll",function(target,_,_,_,_,_,attacker)invoke(ragdoll,target,attacker)end)
    mod:hook_safe("ProjectileDamageExtension","on_impact",function(damage,_,target)
        local id=C.projectiles[damage._projectile_unit]
        if id and target and HEALTH_ALIVE and not HEALTH_ALIVE[target] then invoke(body,target,id) end
    end)
    -- Queued blasts from empowered melee and explosive hitscan firing keep
    -- their originating attack, including every affected target.
    mod:hook("WeaponSystem", "prepare_queued_explosion", function(func, system, ...)
        local returns = pack(func(system, ...))
        local index, data = returns[1], returns[2]
        invoke(function()
            local id = scope
            if type(id)=="table" and id.category=="melee" then
                id=melee_attack(id.action,true)
                scope=id
            end
            local a=id and C.attacks[id]
            if a and (a.context.category=="melee" or a.hitscan_explosions) then
                special_queues[data]={id=id,index=index,system=system}
                a.queues=(a.queues or 0)+1
            end
        end)
        return unpack(returns, 1, returns.n)
    end)
    mod:hook("WeaponSystem", "_update_queued_explosions", function(func, system, ...)
        local previous=processing_explosions
        processing_explosions=system
        local result=pack(func(system,...))
        processing_explosions=previous
        invoke(function()
            for data,q in pairs(special_queues) do
                if q.system==system and system._queued_explosions[0]>q.index then
                    local a=C.attacks[q.id]
                    if a then a.queues=math.max(0,(a.queues or 1)-1) end
                    special_queues[data]=nil
                end
            end
        end)
        return unpack(result,1,result.n)
    end)
    local function special_explosion_id(target,profile,args)
        if not processing_explosions or args.attack_type~="explosion" or args.attacking_unit~=local_unit() then return end
        local pos=args.hit_world_position
        if not pos then return end
        local x,y,z=Vector3.to_elements(pos)
        local match
        for data,q in pairs(special_queues) do
            local t=data.explosion_template
            if q.system==processing_explosions and t and data.attacking_unit==local_unit()
                and data.source_position_x==x and data.source_position_y==y and data.source_position_z==z
                and (t.damage_profile==profile or t.close_damage_profile==profile)
                and (not C.attacks[q.id] or not C.attacks[q.id].hitscan_explosions or C.attacks[q.id].hitscan_explosions[profile.name]) then
                for i=data[0],data.num_hit_units do
                    if data[(i-1)*2+1]==target then
                        if match and match~=q.id then return end
                        match=q.id;break
                    end
                end
            end
        end
        return match
    end
    local function expect(target, profile, args)
        local projectile_id = C.projectiles[args.attacking_unit]
        local special_id = special_explosion_id(target,profile,args)
        local attack_id = special_id or projectile_id or scope
        if not attack_id then return end
        local category = args.attack_type
        local scoped=type(scope)=="number" and C.attacks[scope]
        local hitscan_id=scoped and scoped.hitscan_explosions and scoped.hitscan_explosions[profile.name] and scope
        if category ~= "melee" and category ~= "ranged" and not ((projectile_id or special_id or hitscan_id) and category=="explosion") then return end
        if not projectile_id and args.attacking_unit ~= local_unit() then return end
        local enemy, b = is_enemy(target)
        if not enemy then return end -- barrels/props/friendly fire never count
        if type(attack_id) == "table" then
            attack_id = melee_attack(attack_id.action, true)
            if not attack_id then return end
            scope = attack_id
        end
        local a = C.attacks[attack_id]
        if not a then return end
        -- an enemy already dead, still falling over, is no hit: the game never reports it
        if HEALTH_ALIVE and not HEALTH_ALIVE[target] then api.tracker():attack_body(attack_id);return end
        local health = extension(target, "health_system")
        local cleave=profile.cleave_distribution and profile.cleave_distribution.attack
        local can_cleave=category=="melee" and (type(cleave)=="number" and cleave>0 or type(cleave)=="table" and ((cleave[2] or cleave[1] or 0)>0))
        local entry = {id = attack_id, at = C.clock, target = target, profile = profile.name,
            headshot = not a.unaimed and category~="explosion" and args.hit_zone_name == "head", headshot_unknown=a.unaimed, category = category, cleave=can_cleave,
            armour = Armor.armor_type(target,b,args.hit_zone_name,category),
            boss_max = BossIdentity.is_boss(b) and health and health:max_health() or nil}
        C.expected[#C.expected + 1] = entry
        a.remaining = a.remaining + 1
        return entry
    end
    local DPS=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/dps_counter")
    Damage.bind_dps(DPS)
    local dps_report=Damage.dps_report
    local calculation_entry
    -- read by the place of each argument: 37 today, the damage profile 1st, the attack type 17th, the unit hit 30th, its health 23rd. A call
    -- of another shape inside an attack means a patch has moved them, so this stands down and says so once rather than read the wrong ones.
    local shape
    local function fits(...)
        if shape~=nil then return shape end
        local n,profile,kind=select("#",...),(select(1,...)),(select(17,...))
        shape=n==37 and (not profile or type(profile)=="table") and (not kind or type(kind)=="string")
        if not shape then mod:error("I/O damage measurement: the game's damage calculation has changed (%d arguments where 37 are read), so it is left out",n)end
        return shape
    end
    -- the arguments the measurement reads, each in its own place: one table for every calculation, as nothing keeps it
    local calculated={}
    local function measure(entry,result,kind,health,distance,owner,attacker)
            entry.general_damage=result[1]
            local args=calculated;args[17]=kind;args[29]=distance;args[34]=owner;args[35]=attacker
            entry.measurement=Measurements.calculate(args,result)
            health=health or extension(entry.target,"health_system")
            if health and type(health.max_health)=="function" and type(health.damage_taken)=="function" then
                local remaining=health:max_health()-health:damage_taken()
                if type(remaining)=="number" and remaining==remaining and remaining>0 and remaining<math.huge then entry.general_health=remaining end
            end
    end
    mod:hook(DamageCalculation,"calculate",function(func,...)
        local entry=calculation_entry
        if not entry or not fits(...) or select(30,...)~=entry.target then return func(...) end
        local result=pack(func(...))
        -- only the five it reads are taken from the 37
        invoke(measure,entry,result,(select(17,...)),(select(23,...)),(select(29,...)),(select(34,...)),(select(35,...)))
        return unpack(result,1,result.n)
    end)
    -- Explicit tick profiles from weapon/minion interval buffs; never infer
    -- DoT from all buff attacks (which also include direct ability impacts).
    local dot_profiles={bleeding="bleed",burning="burn",phosphor_burning="burn",warpfire="soulblaze",
        toxin_variant_1="toxin",toxin_variant_2="toxin",toxin_variant_3="toxin",dauntless_holy_damage="sanctification"}
    -- a grenade's fire pool ticks as attacks of its buff that name no attack type: its thrower's blitz, counted with the grenade's
    -- blast as ranged damage and never as a burn
    local Blitz=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/blitz_sources")
    local function pool(name,attack_type)return attack_type==nil and Blitz.pools[name]~=nil end
    local dot_snapshot
    -- What of yours last set each enemy alight, as one burn takes stacks from every fire and its ticks do not say which lit it: the
    -- Flamer's own hits keep it the Flamer's while their burn lasts, until an Immolation Grenade, an explosion or an
    -- incendiary round of yours lights it after them. A Flamer's is any assault profile of the Flamer family, the Flamer Pistol's among them.
    local function flamer_profile(name)return name:find("^default_flamer_")~=nil and name:find("_assault",1,true)~=nil end
    -- each damage profile's kind of fire, worked out once: this runs on every attack report
    local fire=setmetatable({},{__index=function(t,name)
        local v=flamer_profile(name)and "flamer"or not dot_profiles[name]and (name=="fire_grenade_impact"or name:find("incendiary",1,true)or name:find("phosphor",1,true))and "other"or false
        t[name]=v;return v end})
    local lit=setmetatable({},{__mode="k"})
    -- the Flamer in hand stacks its burn on a target once an application interval, up to its own cap, as the game's flamer action does;
    -- what was last read stands when it cannot be read, and at first the fastest interval and the most stacks any Flamer has
    local flamer_cap,flamer_rate=20,0.25
    local function flamer_stats()
        local ok,t=pcall(function()local w=extension(local_unit(),"weapon_system");return w and w:burninating_template()end)
        if ok and type(t)=="table"then local n,r=tonumber(t.max_stacks),tonumber(t.stack_application_rate)
            if n and n>0 then flamer_cap=math.ceil(n)end;if r and r>0 then flamer_rate=r end end
    end
    -- the burn runs 4 s past the last stack, then sheds a stack each half second
    local function flamer_stacks(l)return l.flamer and math.max(0,l.stacks-math.max(0,math.floor((C.clock-l.flamer-4.5)/0.5)))or 0 end
    local function flamer_hit(l)local left=flamer_stacks(l)
        if l.stacked and C.clock-l.stacked<flamer_rate-1e-6 then l.stacks=left else flamer_stats();l.stacks=math.min(flamer_cap,left+1);l.stacked=C.clock end
    end
    local function by_flamer(target)local l=lit[target];return l~=nil and flamer_stacks(l)>0 and not (l.other and l.other>=l.flamer)end
    -- one table for every tick of the player's own, as the records keep none of it
    local dot_tick,pool_tick,tick={category="dot"},{category="ranged"},{}
    local function dot_report(profile,target,attacker,damage,result,attack_type)
        local name=profile and profile.name
        if name and target then local f=fire[name]or attack_type=="explosion"and "other"
            if f and attacker==local_unit()then local l=lit[target]or {};lit[target]=l;if f=="flamer"then flamer_hit(l)end;l[f]=C.clock end
        end
        local kind=profile and attack_type=="buff"and dot_profiles[profile.name]
        local blitz=not kind and name~=nil and pool(name,attack_type)
        if not (kind or blitz) or attacker~=local_unit() or not api.enabled() then return end
        if blitz and not Blitz.pool(name,deps.player_of(attacker))then return end
        if type(damage)~="number" or damage<=0 then return not blitz end
        local enemy,b=is_enemy(target)
        if target and not enemy then return not blitz end
        -- a context built earlier this frame, its mission still under way, says there is one as well as building another does
        if not (C.live_frame~=nil and C.live_frame==C.frame and api.tracker().mission) and not live_context(nil,"dot") then return not blitz end
        local snapshot=dot_snapshot
        if not snapshot or snapshot.target~=target or snapshot.profile~=profile.name then snapshot=nil end
        local armour=snapshot and snapshot.armour or b and Armor.armor_type(target,b,nil,"buff") or "unknown"
        -- A nonlethal damaged result proves the reported tick fit in health.
        -- Fatal remote ticks lack reliable pre-health; leave their split unknown.
        local health=snapshot and snapshot.general_health
        if not health and result=="damaged" then health=damage end
        local e=tick;e.damage=damage;e.health_before=health;e.armour=armour
        if blitz then e.dot_type=nil;e.flamer=nil;api.tracker():run_damage_hit(pool_tick,e);return end
        e.dot_type=kind;e.flamer=name=="burning"and by_flamer(target)or nil
        api.tracker():run_damage_hit(dot_tick,e)

        return true
    end
    -- what an attack is to I/O: an execution, a damage-over-time tick of ours, or an ordinary hit it expects to see land
    local function attack_plan(target, profile, ...)
        local args = {}
        for i = 1, select("#", ...), 2 do local k, v = select(i, ...); args[k] = v end
        -- Execution attacks apply a kill, not another ordinary weapon impact.
        if args.instakill then return "instakill" end
        local kind=profile and dot_profiles[profile.name]
        local owner=args.attacking_unit_owner_unit or args.attacking_unit
        if (kind and args.attack_type=="buff" or profile and pool(profile.name,args.attack_type)) and owner==local_unit() and is_enemy(target) then
            local _,b=is_enemy(target)
            return "dot",{target=target,profile=profile.name,armour=Armor.armor_type(target,b,args.hit_zone_name,"buff")}
        end
        return "hit",expect(target, profile, args)
    end
    local function predict(entry,result)entry.predicted_damage, entry.predicted_result, entry.weakspot = result[1], result[2], result[5] end
    mod:hook(Attack, "execute", function(func, target, profile, ...)
        local ok,kind,entry=contained("Attack.execute",pcall(attack_plan,target,profile,...))
        -- unplanned, nothing of this attack is credited to an attack around it
        if not ok then local previous=calculation_entry;calculation_entry=nil;local result=pack(func(target,profile,...));calculation_entry=previous;return unpack(result,1,result.n)end
        local previous,previous_dot=calculation_entry,dot_snapshot
        calculation_entry=entry;if kind=="dot"then dot_snapshot=entry end
        local result=pack(func(target,profile,...))
        calculation_entry=previous;if kind=="dot"then dot_snapshot=previous_dot end
        if kind=="hit"and entry then invoke(predict,entry,result)end
        return unpack(result,1,result.n)
    end)

    -- The server can omit units transferred to the death manager. Accept a
    -- compatible locally predicted killing hit. Several that fit alike are a
    -- cleave's or blast's equal kills and stand in for each other, oldest
    -- first; with a boss among them the report stays censored, never guessed
    -- into a boss hit.
    local function predicted_kill(profile,damage,weakspot,attack_type)
        local found, entry
        for i,e in ipairs(C.expected) do
            if e.profile == profile.name and e.category == attack_type and e.predicted_result == "died"
                and e.weakspot == weakspot and type(e.predicted_damage) == "number"
                and math.abs(e.predicted_damage - (damage or 0)) <= math.max(1, math.abs(e.predicted_damage)*0.001) then
                if not found then found, entry = i, e elseif e.boss_max or entry.boss_max then return end
            end
        end
        return found, entry
    end
    -- A client's projectile report names no hit zone, only the weakspot flag. A headshot is a hit on the head zone, as the host reads it:
    -- the flag tells that only for an enemy whose one weakspot is its head, from an attacker whose hits are not all made weakspot hits.
    -- true or false when the flag tells it, nil when it cannot
    local function client_headshot(b,attacker,weakspot)
        local zones=b and b.hit_zone_weakspot_types
        if type(zones)~="table"or zones.head==nil then return nil end
        if not weakspot then return false end
        for zone in pairs(zones)do if zone~="head"and zone~="shield"then return nil end end
        local buffs=attacker and extension(attacker,"buff_system")
        if buffs and type(buffs.has_keyword)=="function"and buffs:has_keyword("guaranteed_weakspot_on_hit")then return nil end
        return true
    end
    -- an enemy's number within its attack: the game prints every enemy of one body alike, so its name never tells two of them apart
    local function enemy_id(a,unit)
        local ids=a.ids
        if not ids then ids={};a.ids=ids;a.ids_n=0 end
        local n=ids[unit]
        if not n then n=a.ids_n+1;a.ids_n=n;ids[unit]=n end
        return n
    end
    -- which awaited hit on this enemy a report is for: the one foreseen with its damage and weak spot, else the oldest. Reports come in
    -- order, so an older swing or shot at that enemy still waiting when a newer one is told by its damage was never counted by the server
    -- and stops waiting; a launched projectile or a queued blast may yet land. One foreseen under half a second ago may still have its own
    -- report coming, its damage having climbed unforeseen: the oldest is taken then, and none dropped
    local function pick(target,name,category,damage,weakspot)
        local first,fresh
        for i,e in ipairs(C.expected) do
            if e.target==target and e.profile==name and e.category==category then
                first=first or i
                local foreseen=e.predicted_damage
                if type(foreseen)=="number" and (e.weakspot or false)==(weakspot or false)
                    and math.abs(foreseen-(damage or 0))<=math.max(1,math.abs(foreseen)*0.001) then
                    return fresh and fresh<e.id and first or i,true,first
                end
                local a=category~="explosion" and C.clock-e.at<0.5 and C.attacks[e.id]
                if a and not a.projectile and not (fresh and fresh<e.id) then fresh=e.id end
            end
        end
        return first,false,first
    end
    local function awaited(target,name,category,damage,weakspot)
        local at,foreseen,first=pick(target,name,category,damage,weakspot)
        if not foreseen or at==first or category=="explosion" then return at end
        local id=C.expected[at].id
        for j=at-1,first,-1 do
            local old=C.expected[j];local a=C.attacks[old.id]
            if old.target==target and old.profile==name and old.category==category and old.id<id and not (a and a.projectile) then
                table.remove(C.expected,j);at=at-1
                if a then a.remaining=a.remaining-1 end
            end
        end
        return at
    end
    -- the attack a report of the player's own is for, if one waits for it
    local function awaiting(target,profile,category,damage,weakspot)
        local at=pick(target,profile.name,category,damage,weakspot);return at and C.expected[at].id
    end
    -- which awaited hit a killing report that leaves the enemy out is for: the one on the enemy the squad tally settled it by, when its
    -- damage was foreseen; else a predicted kill; else any on that enemy. A boss is taken only when no other enemy's hit fits as well
    local function left_out(profile,damage,weakspot,attack_type)
        local unit=Damage.found_kill();local at,foreseen
        if unit then at,foreseen=pick(unit,profile.name,attack_type,damage,weakspot) end
        local boss=at and C.expected[at].boss_max
        if foreseen and boss then
            for _,e in ipairs(C.expected) do if e.target~=unit and select(2,pick(e.target,profile.name,attack_type,damage,weakspot)) then foreseen=false;break end end
        end
        if foreseen then return awaited(unit,profile.name,attack_type,damage,weakspot) end
        local i=predicted_kill(profile,damage,weakspot,attack_type)
        return i or not boss and at or nil
    end
    -- one table for every hit of the player's own that lands, as the records keep none of it
    local landed={origin="player_attack"}
    -- a kill in doubt joins its attack's once it is known to be one
    local function late_kill(id,a,category,distance)
        Damage.when_known(function(k)if k then
            api.tracker():late_kill(id,a.context)
            if category then Measurements.distance_kill(category,distance,a.measurement)end
        end end)
    end
    local function match_report(profile,target,attacker,weakspot,damage,result,attack_type,measurement,reported_distance,killed)
        -- Exact target/profile matching avoids crediting any unrelated explosion
        -- or DoT just because its owner happens to be the local player.
        local i
        if target then i = awaited(target,profile.name,attack_type,damage,weakspot)
        elseif result == "died" then i = left_out(profile,damage,weakspot,attack_type) end
        do
            local e = i and C.expected[i]
            if e then
                table.remove(C.expected, i)
                local a = C.attacks[e.id]
                if not a then return end
                a.remaining = a.remaining - 1
                a.last_report = C.clock
                Measurements.confirm(e.measurement,damage,killed,reported_distance,measurement and measurement.useful,a.measurement)
                local spare=result=="died"and not killed or nil;if spare then late_kill(e.id,a,e.measurement and e.measurement.snapshot.category,reported_distance)end
                C.event_id = (C.event_id or 0) + 1
                local h=landed;h.is_explosion=e.category=="explosion";h.calculated_damage=e.general_damage;h.health_before=e.general_health;h.event_id=C.event_id;h.damage=damage;h.target_id=enemy_id(a,e.target)
                h.killed=killed;h.spare=spare;h.headshot=e.headshot;h.headshot_unknown=e.headshot_unknown;h.cleave=e.cleave;h.armour=e.armour;h.enemy=enemy_display(breed(e.target),e.target)
                h.boss_id=e.boss_max and h.target_id or nil;h.boss_max_health=e.boss_max
                api.tracker():hit(e.id,h)
                return a.context,e.armour,e.general_damage,e.general_health
            end
        end
        local candidates={}
        for id,a in pairs(C.attacks) do
            if a.projectile and not a.exact and not a.closed and a.profiles[profile.name] then candidates[#candidates+1]=id end
        end
        if #candidates>1 then
            for _,id in ipairs(candidates) do C.attacks[id].ambiguous=true end
            ;return
        end
        if #candidates==1 then
            local id=candidates[1];local a=C.attacks[id]
            local enemy,b=is_enemy(target);local left_armour,left_name
            -- a killing report that leaves the enemy out takes the one the squad tally settled it by, but never as a boss, as that is a guess
            if not target and result=="died" then
                local unit,ub,armour,name=Damage.found_kill()
                if unit and name and not BossIdentity.is_boss(ub) then target,enemy,b,left_armour,left_name=unit,true,ub,armour,name end
            end
            if not enemy then
                -- Missing dying target identity cannot safely exclude props.
                if not target then a.ambiguous=true end
                return
            end
            if a.ambiguous then return end
            local health=extension(target,"health_system")
            C.event_id=(C.event_id or 0)+1;a.last_report=C.clock
            local blast=attack_type=="explosion" or a.explosion_profiles and a.explosion_profiles[profile.name]==true
            local headshot=not blast and not a.unaimed and client_headshot(b,attacker,weakspot)
            local armour=blast and (left_armour or Armor.armor_type(target,b,"center_mass","explosion")) or "unknown"
            local h=landed;h.is_explosion=blast;h.calculated_damage=nil;h.health_before=nil;h.event_id=C.event_id;h.damage=damage;h.target_id=enemy_id(a,target)
            h.killed=killed;h.spare=result=="died"and not killed or nil;if h.spare then late_kill(id,a)end;h.headshot=headshot==true;h.headshot_unknown=headshot==nil or a.unaimed or nil;h.cleave=nil;h.armour=armour;h.enemy=left_name or enemy_display(b,target)
            h.boss_id=BossIdentity.is_boss(b) and h.target_id or nil;h.boss_max_health=health and health:max_health() or nil
            api.tracker():hit(id,h)
            return a.context,armour
        end

    end
    -- an attack leaves one way: measured, settled with the tracker, and nothing left keyed on its id
    -- part: what landed counts and what is not known leaves the streaks as they are
    local function drop(id,a,censored,part)
        if part then api.tracker():settle(id)elseif censored then api.tracker():cancel(id)else api.tracker():resolve(id)end
        C.attacks[id]=nil
        if a.unit then C.projectiles[a.unit]=nil end
        for i = #C.expected, 1, -1 do if C.expected[i].id == id then table.remove(C.expected, i) end end
    end
    -- an enemy the server had already killed as the hit landed gets no report: its hit waits 2 s past the death for a late one, and the
    -- rest of the swing then stands without it
    local function forget_dead()
        if not HEALTH_ALIVE then return end
        for i=#C.expected,1,-1 do local e=C.expected[i]
            if not e.dead_at then if not HEALTH_ALIVE[e.target] then e.dead_at=C.clock end
            elseif C.clock-e.dead_at>=2 then
                table.remove(C.expected,i);local a=C.attacks[e.id]
                if a then a.remaining=a.remaining-1;api.tracker():attack_body(e.id) end
            end
        end
    end
    -- the mission ends: every attack still waiting is settled now, oldest first, so what the server confirmed counts in the match
    local function settle_attacks()
        local ids={};for id in pairs(C.attacks)do ids[#ids+1]=id end;table.sort(ids)
        for _,id in ipairs(ids)do local a=C.attacks[id]
            drop(id,a,false,a.projectile or a.remaining>0 or not a.last_report)
        end
    end
    local function drain_attacks()
            forget_dead()
            for id, a in pairs(C.attacks) do
                if a.projectile and a.destroyed_at and C.clock - math.max(a.destroyed_at,a.last_report or 0) >= 1 then
                    if a.ambiguous then drop(id,a,true,true)else close_attack(id) end
                -- one whose projectile never showed
                elseif a.loose and not a.unit and not a.destroyed_at and C.clock-a.start>=3 then drop(id,a,true,true)
                end
                if C.attacks[id] and a.closed and (a.queues or 0)==0 and a.remaining == 0 and C.clock - a.closed_at >= 0.1 then
                    drop(id,a,false)
                elseif C.attacks[id] and C.clock - a.start > (a.projectile and 30 or 8) then
                    drop(id,a,true,a.projectile)
                end
            end
    end
    local function reset()
        special_queues={}
        action_ids=setmetatable({},{__mode="k"})
        unclaimed=setmetatable({},{__mode="k"})
        scope=nil
    end
    return {dot_report=dot_report,dps_report=dps_report,pack=pack,drain_attacks=drain_attacks,match_report=match_report,reset=reset,settle=settle_attacks,
        predicted_kill=predicted_kill,awaiting=awaiting,forget=function(unit)if unit then lit[unit]=nil end end,leave=function()lit=setmetatable({},{__mode="k"})end}
end
