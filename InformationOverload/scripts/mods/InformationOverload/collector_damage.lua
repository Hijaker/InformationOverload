local DOT_CATEGORY={bleeding="Bleed",burning="Burn",phosphor_burning="Burn",warpfire="Soulblaze",toxin_variant_1="Toxin",toxin_variant_2="Toxin",toxin_variant_3="Toxin",dauntless_holy_damage="Sanctification"}
return function(mod,api,C,Timeline,mission_time)
    local Blitz=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/blitz_sources")
    local WeaponExplosions=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/weapon_explosions")
    local HyperCritical=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/hyper_critical")
    local DPS
    local Compact,Party,PartyWeapon,local_unit,breed,Armor,member,Grouping,last_enemy_attack
    local BossIdentity,extension,EnemyCatalog,Context,Measurements,Loadouts,WeaponTemplate,invoke,is_enemy,enemy_display
    local party_kill,collect_team_damage,predicted_kill,awaiting
    -- the enemy a killing report left out, as this report found it: handed to the death manager, or the player's own predicted kill.
    -- The squad tally and the player's own kill credit sort the kill by the same enemy
    local found_unit,found_breed,found_armour,found_name
    -- whether this report's kill is still in doubt, and of which enemy; whether it is of an enemy already dead, and by an earlier report,
    -- not the death a host has just been told of; and what credits a kill no longer in doubt
    local unsure,body,again,credit_kill=false,false,false,nil
    local function timeline(heartbeat)
        local m=api.tracker().mission
        if not m or not api.enabled()or m.context and m.context.excluded then return end
        local t=mission_time();if not t then return end
        m.combat_timeline=m.combat_timeline or Timeline.new(t,m.timing_origin)
        if heartbeat then Timeline.heartbeat(m.combat_timeline,t,m.timing_origin)else Timeline.touch(m.combat_timeline,t,m.timing_origin)end
        return m.combat_timeline,t
    end
    mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/kill_streaks").install(
        mod,api,C,Timeline,timeline,function()return local_unit()end)
    local dps_mission,dps_state
    local function ensure_dps()
        local m=api.tracker().mission;if not m then return end
        if dps_mission~=m then dps_mission=m;dps_state=m.psyk_dps or DPS.new();if m.context.difficulty=="psykhanium"then m.psyk_dps=dps_state end end
        return m
    end
    local function dps_report(profile,target,attacker,damage,result,kind)
        local m=ensure_dps();if not m or attacker~=local_unit()or m.context.difficulty~="psykhanium"then return end
        local b=target and breed(target);local armour=target and Armor.armor_type(target,b,nil,kind)or "unknown"
        if armour~="void_shield"then DPS.hit(dps_state,C.clock,damage)end
    end
    -- a Psykhanium session just reset reads its own empty counter, not the last session's, before its first hit
    function C:dps_snapshot()local m=api.tracker().mission;if m and m.context and m.context.difficulty=="psykhanium"then ensure_dps()end;return dps_state end
    local party_mission,party_state;local weapon_info=setmetatable({},{__mode="k"})
    local function party(m)
     if party_mission~=m then party_mission=m;party_state=Party.new(m.party_records,m.enemy_kill_counts);weapon_info=setmetatable({},{__mode="k"})end
     for id,p in pairs(m.context.operative_roster or {})do Party.register(party_state,tostring(id),p.class,p.personal)end
     return party_state
    end
    local function template_of(item)local ok,v=pcall(WeaponTemplate.weapon_template_from_item,item);return ok and v or nil end
    local function party_weapon(m,unit,id)
     local info=unit and weapon_info[unit];if info then return info end
     local player=Context.player_of(unit)
     local profile=player and player.profile and player:profile();if not profile then return {}end
     local loadout=profile.loadout or {};local snapshot=(m.context.operative_loadouts or {})[id]or Loadouts.weapon_names(profile)
     info={melee=snapshot.melee,ranged=snapshot.ranged,melee_template=template_of(loadout.slot_primary),ranged_template=template_of(loadout.slot_secondary)}
     if unit then weapon_info[unit]=info end;return info
    end
    local function enemy_kind(b)
     if not b then return nil end;local group=EnemyCatalog.group(b)
     return group=="normal"and "horde"or group
    end
    local damage_mission,damage_state
    -- the 0:00 the squad's minutes count from: the mission's own, or for a rejoin, which saw no start, that of the part it rejoins and is merged
    -- with when it saves; else the gameplay clock's
    local function origin_ms(m)
     if type(m.timing_origin)=="number"then return math.floor(m.timing_origin*1000+.5)end
     local c,runs=m.context or {},api.tracker().data and api.tracker().data.run_history or {}
     if c.mission_instance and c.mission_instance~=""then for i=#runs,1,-1 do local r=runs[i];local x=r.context
      if r.interrupted and type(r.timing_origin)=="number"and x and x.mission_instance==c.mission_instance and x.character==c.character and x.class==c.class and x.patch==c.patch then return math.floor(r.timing_origin*1000+.5)end end end
     return 0
    end
    local function compact(m)
     if damage_mission~=m then damage_mission=m;damage_state=Compact.new(m.team_damage)end
     local w=damage_state and damage_state.data and damage_state.data.minutes;if type(w)=="table"and w.origin_ms==nil then w.origin_ms=origin_ms(m)end
     return damage_state
    end
    local function now_ms()local t=mission_time();return t and math.floor(t*1000+.5)end
    -- the player's own kills go in their minute as This Mission counts them, which their squad card shows, a teammate's as the party counts them
    local function kill_minute(m,attacker)local id=m and member(attacker);if id then Compact.kill(compact(m),id,now_ms())end end
    party_kill=function(target,attacker)
     local m=api.tracker().mission;if not m then return end
     -- a client's kill report can leave the enemy out; the kill still counts, unsorted
     if not target then local id,class,personal=member(attacker);if id and Party.kill(party(m),{actor=id,class=class,personal=personal,target={}})then api.tracker().dirty=true;if attacker~=local_unit()then Compact.kill(compact(m),id,now_ms())end end;return end
     local enemy,b=is_enemy(target);if not enemy then return end;local id,class,personal=member(attacker);if not id then return end
     local group=enemy_kind(b);if group=="horde"then group="normal"end
     local kill_id,kill_label=b.name,EnemyCatalog.name(b.name)
     if group=="boss"then local resolved,label=BossIdentity.identify(target,b,extension);kill_id=resolved or kill_id;kill_label=label or kill_label end
     local kind,fixed_kind,subgroup=Grouping.kill_kinds(kill_id,group,b.ranged,last_enemy_attack[target],b.tags and b.tags.horde and true or false)
     if Party.kill(party(m),{actor=id,class=class,personal=personal,target=target,kind=kind,fixed_kind=fixed_kind,enemy=kill_id,label=kill_label,group=group,subgroup=subgroup})then api.tracker().dirty=true;if attacker~=local_unit()then Compact.kill(compact(m),id,now_ms())end end
    end
    -- one table for every hit the party's records hear of, as nothing keeps it past the call
    local party_entry={}
    local function party_hit(m,id,class,personal,target,attacker,profile,damage,attack_type,category,armour,enemy_name,result,critical,weakspot)
     if result=="died"and not body then party_kill(target or found_unit,attacker)end
     -- an execution is reported as a hit for all the enemy's health: a kill, and nobody's biggest hit
     if (result=="died"or unsure)and profile and (profile.name=="killing_blow"or HyperCritical.signature(profile,"died",attack_type,critical))then return end
     local state=party(m);local info=party_weapon(m,attacker,id)or {};local component=attacker and extension(attacker,"unit_data_system");component=component and component.read_component and component.read_component(component,"weapon_action")
     local current=component and WeaponTemplate.current_weapon_template(component)
     local group=PartyWeapon.group(info,profile,attack_type,component,current)
     -- a weapon's shout is its hit on each enemy as a swing is
     if category=="shout"or category=="unknown"then category=PartyWeapon.damage_slot(info,profile,attack_type)or category end
     local own=attacker==local_unit();target=target or found_unit;local e=party_entry;e.actor=id;e.class=class;e.personal=personal;e.target=target;e.damage=damage;e.category=category;e.armour=armour;e.enemy=enemy_name
     e.weapon=PartyWeapon.attribute(info,profile,attack_type);e.group=group;e.clock=C.clock;e.shot=own and target and profile and awaiting and awaiting(target,profile,attack_type,damage,weakspot)or not own and group and PartyWeapon.saws(component,current)and group or nil;e.shell=not own and attack_type=="ranged"and PartyWeapon.shell(info.ranged_template,profile)
     Party.hit(state,e);e.target=nil
    end
    -- one report kept as a whole hit, for what no attack was matched to
    local function alone(m,stat,category,weapon,enemy,damage,armour)
        local c={category=category,weapon=weapon,explosive=stat=="explosive_single_hit" or nil,enemy=enemy}
        for _,field in ipairs({"mode","patch","difficulty","class","character","character_name","mission_name","mission_display_name","solo","private_game","excluded"}) do c[field]=m.context[field] end
        api.tracker():reported_explosion_hit(c,{damage=damage,armour=armour},stat)
    end
    local function weapon_report(profile,target,attacker,damage,result,attack_type,measurement,context,armour,calculated,health)
        if not api.enabled() or attacker~=local_unit() or not attacker or not profile
            or type(damage)~="number" or damage<=0 then return end
        local m=api.tracker().mission
        if not m or m.context.excluded then return end
        local slot,special,source_template,source_breed
        local blitz=profile.name=="psyker_smite_kill"and "brain_burst"
            or Blitz.profiles[profile.name]=="smite"and "smite"
        if not blitz and Blitz.excluded(profile.name,context)==true then return end
        -- a killing report that leaves the enemy out takes the one the squad tally found, with what was read of it then
        local enemy,b,left;if blitz or not (context and context.weapon_slot)then enemy,b=is_enemy(target);left=not target and result=="died"and found_breed~=nil;if left then enemy,b=true,found_breed;if armour==nil or armour=="unknown"then armour=found_armour end end end
        -- a blitz hit no attack was matched to brings no armour; read the target's, as the fallback below does
        if blitz and enemy then slot,special=blitz,false;if not left and (armour==nil or armour=="unknown")then armour=Armor.armor_type(target,b,nil,attack_type)end end
        -- a Brain Burst that was no cast of the player's, as Kinetic Flayer's, stands alone too
        if blitz=="brain_burst"and not context and m.context.class=="psyker"then
            if enemy then alone(m,"single_hit","ranged","psyker_smite",left and found_name or enemy_display(b,target or found_unit),damage,armour)end
        end
        if context and not slot then
            if context.grenade then return end
            slot,special=context.weapon_slot,context.weapon_special
        end
        if not slot then
            if not enemy then return end
            local id=member(attacker)
            local info=party_weapon(m,attacker,id)
            source_breed=b
            slot,special=PartyWeapon.damage_slot(info,profile,attack_type)
            source_template=slot and info[slot.."_template"]
            if not slot then return end
            if not left then armour=Armor.armor_type(target,b,nil,attack_type)end
        end
        -- Online hitscan blasts can be server-only. Keep a per-target report;
        -- never invent a whole-shot sum from neighbouring reports or the held weapon.
        -- a staff's orb, a thrown shiv, a lightning cast, a weapon's shout or a wind slash no attack was matched to is kept the same way, as
        -- its hit on that enemy
        local stat,swung
        if not context and attack_type~="melee" and source_template then stat,swung=WeaponExplosions.reported(source_template,profile)end
        if stat and (attack_type=="explosion")==(stat=="explosive_single_hit") then
            alone(m,stat,swung,source_template.name,left and found_name or enemy_display(source_breed,target or found_unit),damage,armour)
        end
        health=health or measurement and measurement.health_known and measurement.health_before
        if not health and result=="damaged" then health=damage end
        api.tracker():weapon_damage_hit(slot,special,armour,calculated or damage,health,Blitz.ticks[profile.name]==true)
    end
    local spawn_health=setmetatable({},{__mode="k"})
    -- a client hears an enemy is with the death manager before the killing report the server then sends without it: each waits a second
    -- for a report of the profile that killed it, with what is read off it read now, while it is whole. Hand-overs and reports come in
    -- different orders, so a report takes the enemy with the most health left that its damage could have taken. An enemy whose killing
    -- report named it is handed over seconds later, as its death animation ends, and waits for nothing
    local dead,died={},setmetatable({},{__mode="k"})
    local function expire_dead()while dead[1]and (C.clock-dead[1].at>1 or #dead>256)do table.remove(dead,1)end end
    function C.enemy_dead(manager,unit,profile_name)
        if not manager or manager._is_server or not unit then return end
        local enemy,b=is_enemy(unit);if not enemy then return end
        if died[unit]then return end
        local health=extension(unit,"health_system")
        dead[#dead+1]={unit=unit,profile=profile_name,at=C.clock,b=b,armour=Armor.armor_type(unit,b),name=enemy_display(b,unit),
            maximum=health and health.max_health and health.max_health(health)}
        expire_dead()
    end
    local function health_left(d)
        if d.b.clamp_health_percent_damage or d.armour=="void_shield"then return 0 end
        local hp=damage_state and damage_state.health[d.unit]
        if hp==nil then local s=spawn_health[d.unit];hp=s and s.mission==(Managers.state and Managers.state.mission)and s.hp or d.maximum end
        return type(hp)=="number"and hp or 0
    end
    local function claim_dead(name,damage)
        expire_dead()
        local pick,most,over,least
        for i,d in ipairs(dead)do if d.profile==name then
            local hp=health_left(d)
            if hp<=damage+.5 then if not pick or hp>most then pick,most=i,hp end
            elseif not over or hp<least then over,least=i,hp end
        end end
        pick=pick or over
        return pick and table.remove(dead,pick)
    end
    -- a hit on the Karnak Twins is reported as the kill whenever it is past the health they have left, though the cap on one hit can leave
    -- them standing: the last such report waits, as doubts, until the enemy is seen dead, and is then the kill. One made just before
    -- the death is its killer's; an older one gives way for a second to the report of whoever did kill it
    local doubts={}
    local function health_of(unit)local h=extension(unit,"health_system");local hp=h and h.current_health and h.current_health(h);return type(hp)=="number"and hp or nil end
    -- each doubt lists what waits to hear whether it was the kill
    local function tell(d,killed)for i=1,#d do local f=d[i];d[i]=nil;invoke(f,killed)end end
    local function close(unit,killed)local d=doubts[unit];if d then doubts[unit]=nil;tell(d,killed)end end
    local function in_doubt(unit,attacker,profile)
        if died[unit]then return false end
        close(unit,false)
        local hp=health_of(unit);if not hp or hp<=0 then return false end
        doubts[unit]={attacker=attacker,profile=profile,at=C.clock,mission=api.tracker().mission};return true
    end
    local function sample_doubts(last)
        for unit,d in pairs(doubts)do
            local hp=health_of(unit)
            if d.mission~=api.tracker().mission then doubts[unit]=nil
            elseif not Unit.alive(unit)or not hp and not d.dead_at then close(unit,false)
            else
                if not d.dead_at and hp<=0 then d.dead_at=C.clock end
                if d.dead_at and (last or d.dead_at-d.at<=.2 or C.clock-d.dead_at>=1)then close(unit,true);died[unit]=true;invoke(credit_kill,unit,d.attacker,d.profile)
                elseif not d.dead_at and (last or C.clock-d.at>2)then tell(d,false)end
            end
        end
    end
    local function forget_dead(unit)
        died[unit]=nil;close(unit,false)
        for i=#dead,1,-1 do if dead[i].unit==unit then table.remove(dead,i)end end
    end
    local function leave()
        dead,doubts={},{};died=setmetatable({},{__mode="k"});spawn_health=setmetatable({},{__mode="k"})
    end
    -- one argument and one answer for every hit the squad tally hears of: neither is kept past the report
    local hit,answer={},{}
    collect_team_damage=function(profile,target,attacker,weakspot,damage,result,attack_type,_,critical)
        found_unit,found_breed,found_armour,found_name=nil,nil,nil,nil;unsure,body,again=false,false,false
        local m=api.tracker().mission;if not m then return end
        local enemy,b=is_enemy(target);if not enemy and target then return end
        if type(damage)~="number"or damage~=damage or damage<=0 or damage>=math.huge then return end
        C.last_combat=C.clock
        compact(m)
        local name=profile and profile.name or "unknown"
        local settled=not target and result=="died"and claim_dead(name,damage)or nil
        if settled then target,b,enemy=settled.unit,settled.b,true;found_unit,found_breed,found_armour,found_name=target,b,settled.armour,settled.name
        elseif not target and result=="died"and profile and predicted_kill and attacker==local_unit()then
            local _,p=predicted_kill(profile,damage,weakspot,attack_type);local known,pb=is_enemy(p and p.target)
            if known then found_unit,found_breed=p.target,pb end
        end
        -- a Brain Burst picks its own hit zone: it is no weakspot hit and no critical hit
        if Blitz.profiles[name]=="brain_burst"then weakspot,critical=false,false end
        if settled then close(target,false)end
        if target and result=="died"and not settled and b and b.clamp_health_percent_damage and in_doubt(target,attacker,profile)then unsure=target;result="damaged"end
        if target and result=="died"then local was=died[target];body=was~=nil;again=body and was~=C.clock;died[target]=true end
        local spawn=target and spawn_health[target]
        if spawn and spawn.mission==(Managers.state and Managers.state.mission)then Compact.seed(damage_state,target,spawn.hp,spawn.maximum);spawn_health[target]=nil end
        local id,class,personal=member(attacker);local account
        local identity_info=attacker and Context.cached_identity(attacker)
        if identity_info and identity_info.mission==m then account=identity_info.account end
        local health=target and not settled and extension(target,"health_system")
        local maximum=settled and settled.maximum or health and health.max_health and health.max_health(health)
        local hp=health and health.current_health and health.current_health(health)
        local armour=settled and settled.armour or target and Armor.armor_type(target,b,nil,attack_type)or "unknown"
        local category=DOT_CATEGORY[name]or attack_type or "unknown"
        -- a grenade's fire pool is its thrower's blitz, counted where the grenade's blast is; a tick of it is nobody's biggest explosion
        local pool=attack_type==nil and Blitz.pools[name]and Blitz.pool(name,Context.player_of(attacker))
        if pool then category="explosion"end
        local shield=armour=="void_shield"and target and not settled and extension(target,"toughness_system");local shield_maximum=shield and shield.max_toughness and shield.max_toughness(shield);local shield_damage=shield and shield.toughness_damage and shield.toughness_damage(shield);local shield_hp=type(shield_maximum)=="number"and type(shield_damage)=="number"and math.max(0,shield_maximum-shield_damage)or nil
        local enemy_name=settled and settled.name or b and enemy_display(b,target)or "Unknown Enemy"
        local e,kind=hit,enemy_kind(b)
        e.shield_hp=shield_hp;e.shield_maximum=shield_maximum;e.target=target;e.actor=id;e.class=class;e.personal=personal;e.boss=kind=="boss";e.kind=kind;e.account=account
        e.profile=name;e.enemy=enemy_name;e.armour=armour;e.category=category;e.damage=damage;e.result=result;e.maximum=maximum;e.hp=hp;e.health_cap=b and b.clamp_health_percent_damage
        local counted=enemy or not target and result=="died"
        e.weakspot=counted and weakspot==true;e.critical=counted and critical==true;e.at=now_ms()
        if id then
            local party_category=Compact.category(e)=="companion"and "companion"or pool and "pool"or category
            invoke(party_hit,m,id,class,personal,target,attacker,profile,damage,attack_type,party_category,armour,enemy_name,result,critical,weakspot)
        end
        local r=Compact.hit(damage_state,e,answer);e.target=nil
        local small=mod.io_small_boards;if small and small.capture then pcall(small.hit,m,target,id,kind=="boss",enemy_name,r,armour,result)end
        -- the squad tally alone takes the settled kill: the player's own weapon figures still read a report with no enemy
        if settled and r then return {total=r.total,health_known=false,breed=b}end
        return r
    end
    function C:damage_snapshot(m)
        if m and m==damage_mission and damage_state then return Compact.results(damage_state)end
        return m and m.team_damage
    end
    -- the live squad tables themselves, uncopied, for the scoreboard to read
    function C:live_squad(m)
        if not m then return end
        return damage_mission==m and damage_state and damage_state.data or m.team_damage,party_mission==m and party_state and party_state.data or m.party_records
    end
    local function finish_compact(m)
        sample_doubts(true)
        Measurements.finish(m)
        if m and party_mission==m and party_state then m.party_records,m.enemy_kill_counts=Party.export(party_state);party_state=nil;party_mission=nil;weapon_info=setmetatable({},{__mode="k"})end
        if m and m==damage_mission and damage_state then m.team_damage=Compact.results(damage_state);damage_state=nil;damage_mission=nil end
    end
    local function install_health_hooks(watch_prophet,forget)
    local function reused(unit)if not unit then return end;forget(unit);forget_dead(unit);if party_state then party_state.killed[unit]=nil end end
    mod:hook_safe("HuskHealthExtension","init",function(health,ctx,unit)
        invoke(reused,unit)
        invoke(watch_prophet,health,ctx,unit)
        invoke(function()
            local hp=health.current_health and health:current_health();local maximum=health.max_health and health:max_health()
            if type(hp)=="number"and type(maximum)=="number"and maximum>0 then spawn_health[unit]={hp=hp,maximum=maximum,mission=Managers.state and Managers.state.mission}end
        end)
    end)
    mod:hook_safe("HealthExtension","init",function(health,ctx,unit,data)
        invoke(reused,unit)
        invoke(watch_prophet,health,ctx,unit)
        invoke(function()local hp=data and data.health;if unit and type(hp)=="number"and hp>0 then spawn_health[unit]={hp=hp,maximum=hp,mission=Managers.state and Managers.state.mission}end end)
    end)
    mod:hook_safe("HealthExtension","add_heal",function(health)
        invoke(function()
            local m=api.enabled()and api.tracker().mission
            if m and m==damage_mission and health._unit and damage_state.health[health._unit]~=nil then
                Compact.health_restored(damage_state,health._unit,health:current_health())
            end
        end)
    end)
    end
    local function checkpoint_party()
        local active=api.tracker().mission;if active and party_mission==active and party_state then active.party_records,active.enemy_kill_counts=Party.checkpoint(party_state)end
    end
    local function checkpoint_damage(m)
        if m and m==damage_mission and damage_state and C.clock>=(damage_state.next_checkpoint or 0)then m.team_damage=damage_state.data;damage_state.next_checkpoint=C.clock+15 end
    end
    local function refresh_squad(m)
        if not m and (party_mission or damage_mission)then finish_compact(party_mission or damage_mission)end
        if m and party_mission~=m then party(m)end
    end
    local function bind_dps(counter)
        DPS=counter
    end
    local function bind_squad(D)
        Compact,Party,PartyWeapon=D.Compact,D.Party,D.PartyWeapon
        local_unit,breed,Armor,member,is_enemy,enemy_display=D.local_unit,D.breed,D.Armor,D.member,D.is_enemy,D.enemy_display
        Grouping,last_enemy_attack,BossIdentity=D.Grouping,D.last_enemy_attack,D.BossIdentity
        extension,EnemyCatalog,Context,Measurements=D.extension,D.EnemyCatalog,D.Context,D.Experimental
        Loadouts,WeaponTemplate,invoke,predicted_kill,awaiting=D.Loadouts,D.WeaponTemplate,D.invoke,D.predicted_kill,D.awaiting
    end
    return {timeline=timeline,dps_report=dps_report,party_kill=party_kill,kill_minute=kill_minute,found_kill=function()return found_unit,found_breed,found_armour,found_name end,
        collect_team_damage=collect_team_damage,weapon_report=weapon_report,finish_compact=finish_compact,
        install_health_hooks=install_health_hooks,
        no_kill=function()return unsure or body end,false_kill=function()return unsure or again end,dead=function(unit)died[unit]=C.clock;close(unit,false)end,
        in_doubt=function()return unsure~=false end,when_known=function(fn)local d=unsure and doubts[unsure];if d then d[#d+1]=fn end end,sample_doubts=sample_doubts,leave=leave,bind_credit=function(fn)credit_kill=fn end,
        checkpoint_party=checkpoint_party,checkpoint_damage=checkpoint_damage,
        refresh_squad=refresh_squad,bind_dps=bind_dps,bind_squad=bind_squad}
end
