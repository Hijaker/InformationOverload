-- Game adapter for the loadout-wide engine. Capture reads the same buff state once per event.
return function(mod,options,api,observer)
 local base='InformationOverload/scripts/mods/InformationOverload/'
 local function load(n)return mod:io_dofile(base..'attribution_'..n)end
 local Settings=require('scripts/settings/buff/buff_settings')
 local Buffs=require('scripts/settings/buff/buff_templates')
 local Traits=require('scripts/settings/equipment/weapon_traits/weapon_trait_templates')
 local Archetypes=require('scripts/settings/archetype/archetypes')
 local Master=require('scripts/backend/master_items')
 local Armor=require('scripts/utilities/attack/armor')
 local Damage=require('scripts/utilities/attack/damage_calculation')
 local DamageSettings=require('scripts/settings/damage/damage_settings')
 local Stagger=require('scripts/settings/damage/stagger_settings')
 local HyperCritical=mod:io_dofile(base..'hyper_critical')
 local Blitz=mod:io_dofile(base..'blitz_sources')
 local MinionState=require('scripts/utilities/minion_state')
 local FixedFrame=require('scripts/utilities/fixed_frame')
 local Block=require('scripts/utilities/attack/block')
 local Reader=load('buff_reader')(observer,Settings)
 local Effects=load('effect_rules')
 local Roster=load('roster')(Buffs,Traits,load('sources'),Effects,load('overrides'),require('scripts/settings/talent/talent_settings').broker_stimm,load('scope'),load('blessing_names'))
 local Engine=load('engine')(options,Reader,Settings,Roster,Effects)
 local function pack(...)return {n=select('#',...),...}end
 local activations
 local F={};local session,signature,last_time,local_unit,executing,report_context;local reader_active=false
 local function active()return options.stage1_enabled()end
 local function synchronous_reports()
  local game=Managers.state and Managers.state.game_session
  return not game or not game.is_server or game:is_server()
 end
 function F.stop()if not reader_active and not session then return end;if activations then activations.finish()end;reader_active=false;Reader.enable(false);Engine.detach();session,signature,last_time,local_unit,executing,report_context=nil,nil,nil,nil,nil,nil end
 -- a finished mission is saved at its outcome: close what is still running into it first
 function F.flush()if not session then return end;if activations then activations.finish()end;Engine.flush()end
 function F.enable(value)if not value then F.stop()end end
 -- the one place a mission's attribution table is made
 function F.attribution(m)
  local a=m.attribution or {version=1,counts={}};m.attribution=a
  a.exclusions=a.exclusions or {}
  return a
 end
 local function prepare(run,unit)
  if not active()or not run or not run.loadout then return end
  local key=tostring(options:get('talents'))..'|'..tostring(options:get('melee'))..'|'..tostring(options:get('ranged'))
  if session==run and signature==key and local_unit==unit then return true end
  local arch=Archetypes[run.loadout.class];if not arch then return end
  local selectable={}
  for _,path in ipairs({arch.talent_layout_file_path,arch.specialization_talent_layout_file_path})do
   local layout=require(path);for _,node in pairs(layout.nodes or {})do if node.type~='start'and node.talent then selectable[node.talent]=node.type end end
  end
  local items=Master.get_cached and Master.get_cached()
  if not items and (#(run.loadout.melee_traits or {})>0 or #(run.loadout.ranged_traits or {})>0)then return end
  local m=api.tracker().mission;if not m then return end
  F.attribution(m)
  if activations then activations.finish()end
  Engine.configure(m.attribution,run.loadout,arch.talents or {},selectable,items,unit)
  if not synchronous_reports()then Engine.host_only()end
  reader_active=true;Reader.enable(true);session,signature,local_unit,last_time=run,key,unit,nil
  return true
 end
 -- a client has no blackboard; the enemy's target is a field of its game object (minion_perception.lua)
 local function targeting_other(unit,target)
  if not HEALTH_ALIVE[target]then return end
  local spawner=Managers.state.unit_spawner;local id=spawner:game_object_id(target)
  if not id then return end
  local target_id=GameSession.game_object_field(Managers.state.game_session:game_session(),id,'target_unit_id')
  return target_id==NetworkConstants.invalid_game_object_id or spawner:unit(target_id)~=unit
 end
 local target_keywords={'bleeding','burning','toxin','taunted'}
 -- 'other' is neither weapon out (whip, Chordclaw, blitz): no blessing's; nil only when the slot could not be read
 local function weapon_slot(wielded)return wielded=='slot_primary'and 'melee'or wielded=='slot_secondary'and 'ranged'or wielded and 'other'or nil end
 local function event(unit,target,args,breed)
  local data=unit and ScriptUnit.has_extension(unit,'unit_data_system');local inventory=data and data:read_component('inventory')
  local wielded=inventory and inventory.wielded_slot
  local state={attack_type=args.attack_type,slot=weapon_slot(wielded),
   ability_slot=wielded=='slot_combat_ability'or nil,crit=args.is_critical_strike,charge=args.charge_level,tags=breed and breed.tags,source_breed=breed and breed.name}
  if target and breed then local ok,value=pcall(Armor.armor_type,target,breed,args.hit_zone_name);if ok then state.armour=value end end
  if unit and target and Unit.alive(unit)and Unit.alive(target)then state.distance=Vector3.distance(Unit.world_position(unit,1),Unit.world_position(target,1))end
  local blackboard=BLACKBOARDS and target and BLACKBOARDS[target];local perception=blackboard and blackboard.perception
  if perception then state.targeting_other=perception.target_unit~=unit;state.unaggroed=perception.aggro_state~='aggroed'
  elseif target and Engine.nonthreat_wants()then local ok,value=pcall(targeting_other,unit,target);if ok then state.targeting_other=value end end
  local target_buffs=target and ScriptUnit.has_extension(target,'buff_system')
  if target_buffs and type(target_buffs.has_keyword)=='function'then
   for _,key in ipairs(target_keywords)do state[key]=target_buffs:has_keyword(key)==true end
   state.electrocuted=MinionState.is_electrocuted(target_buffs)
  end
  local health=target and ScriptUnit.has_extension(target,'health_system')
  if health and type(health.current_health_percent)=='function'then state.target_health=health:current_health_percent()end
  return state
 end
 function F.tick(run,unit,t)
  Engine.time(t)
  if not prepare(run,unit)then return end
  if last_time and t>=last_time and t-last_time<=1 then Engine.observe('uptime','local',{elapsed=t-last_time},Engine.snapshot(unit,false,nil,nil,nil,'uptime'))end
  last_time=t
 end
 function F.before_hit(run,hit,args,target,unit,breed,profile,attack)
  if Managers.time then Engine.time(Managers.time:time('gameplay'))end
  if not prepare(run,unit)then return end
  local read_mode;if not synchronous_reports()then read_mode='values'end
  hit.effects=Engine.snapshot(unit);hit.enemy_effects=Engine.snapshot(target,true,'local','out',args.attack_type,read_mode);hit.effect_event=event(unit,target,args,breed)
  if Engine.strength_wants(args.attack_type)and hit.enemy then hit.strength_attack=attack end
  hit.effect_event.profile=profile;hit.effect_event.damage_type=args.damage_type or profile and profile.damage_type
  hit.effect_event.warp=hit.effect_event.damage_type and DamageSettings.warp_damage_types[hit.effect_event.damage_type]==true
  -- Capacitor Reclamation Loop (178): the native proc reads these arguments; on_hit is not raised for a skip_on_hit_proc profile, grimoire damage
  -- or a hit whose attack already procced on_hit (attack.lua:583-585). The fixed time is the proc's own clock.
  if hit.enemy then
   local triggered=args.triggered_proc_events;local damage_type=args.damage_type
   local procs=not (profile and profile.skip_on_hit_proc)and damage_type~='grimoire'and not (type(triggered)=='table'and triggered.on_hit)
   local t=type(FixedFrame)=='table'and FixedFrame.get_latest_fixed_time and FixedFrame.get_latest_fixed_time()
   Engine.multi_hit(args.target_number,args.target_index,t,procs)
  end
 end
 function F.enter(hit)local previous=executing;executing=hit;return previous end
 -- Synchronous native reports can reuse pre-application state. RPC receipts are observed as receipts,
 -- never guessed/matched back to predicted swings or reconstructed with a tooltip timer.
 function F.execution_state(hit,target,profile,...)
  if not session or not active()or not synchronous_reports()or not Engine.coverage_wants('out')then return end
  if hit and hit.effect_event then return {target=target,profile=profile,event=hit.effect_event,state=hit.enemy_effects}end
  local attack_type,attacker,owner,damage_type
  for i=1,select('#',...),2 do local key,value=select(i,...)
   if key=='attack_type'then attack_type=value elseif key=='attacking_unit'then attacker=value elseif key=='attacking_unit_owner_unit'then owner=value elseif key=='damage_type'then damage_type=value end
  end
  if (owner or attacker)~=local_unit or not Engine.coverage_wants('out',attack_type)then return end
  local data=target and ScriptUnit.has_extension(target,'unit_data_system');local breed=data and data:breed()
  if not breed or breed.breed_type~='minion'then return end
  return {target=target,profile=profile,event={attack_type=attack_type,tags=breed.tags,source_breed=breed.name,warp=damage_type~=nil and DamageSettings.warp_damage_types[damage_type]==true},state=Engine.snapshot(target,true,'local','out',attack_type,true)}
 end
 function F.enter_report(state)local previous=report_context;report_context=state;return previous end
 local function capture_damage(...)
  if executing and executing.effect_event and tostring(select(30,...))==executing.target then
   local e=executing.effect_event
   local attack=executing.strength_attack
   if attack and not (attack.strength_counted or attack.strength_sampled)and executing.enemy and Engine.strength_wants(e.attack_type)then
    attack.strength_sampled=true;attack.strength_effects=Engine.snapshot(local_unit,false,nil,nil,nil,'strength');attack.strength_event=e
   end
   e.crit=select(11,...);
   e.weakspot=select(12,...);e.backstab=select(14,...);e.flanking=select(15,...);e.armour=select(25,...);e.target_index=select(37,...)
   e.auto_completed=select(31,...);e.close=DamageSettings.ranged_close;e.far=DamageSettings.ranged_far
   e.profile=select(1,...);e.damage_type=select(2,...);e.charge=select(7,...);e.suppressed=select(28,...)
   local attacker=select(10,...);e.companion=attacker and attacker.breed_type=='companion'or false
   -- Stagger lives on the server's blackboard (177): a client's call passes 0, so off the host it is unknown unless the target holds count_as_staggered.
   local host=synchronous_reports()
   local count=select(27,...);if host then e.staggered=type(count)=='number'and count>0 or false else e.staggered=nil end
   local target_buffs=select(21,...);if target_buffs and target_buffs:has_keyword('count_as_staggered')then e.staggered=true end
   local impact=select(32,...)
   if host and type(impact)=='number'then e.heavy_staggered=e.staggered and impact>=Stagger.stagger_impact_comparison[Stagger.stagger_types.heavy];e.medium_staggered=e.staggered and impact>=Stagger.stagger_impact_comparison[Stagger.stagger_types.medium]end
   e.warp=DamageSettings.warp_damage_types[e.damage_type]==true
   if not executing.impact_bonus_event and executing.enemy and Engine.impact_bonus_wants(e)then
    -- These arguments were observed at the native call: nil has the game's false semantics.
    local frozen={attack_type=e.attack_type,slot=e.slot,ability_slot=e.ability_slot,crit=not not e.crit,weakspot=not not e.weakspot,backstab=not not e.backstab,flanking=not not e.flanking,staggered=e.staggered,stagger_count=host and select(26,...)or nil,suppressed=not not e.suppressed,distance=select(29,...)or 0,close=DamageSettings.ranged_close,far=DamageSettings.ranged_far}
    executing.impact_bonus_event=frozen
    local values,bleeding,electrocuted,toxin=Engine.impact_bonus_inputs(frozen)
    if bleeding or electrocuted or toxin then
     local target_buffs=select(21,...)
     if not target_buffs then frozen.bleeding=false;frozen.electrocuted=false;frozen.toxin=false
     elseif type(target_buffs.has_keyword)=='function'then
      if bleeding then frozen.bleeding=not not target_buffs:has_keyword('bleeding')end
      if electrocuted then frozen.electrocuted=MinionState.is_electrocuted(target_buffs)end
      if toxin then frozen.toxin=not not target_buffs:has_keyword('toxin')end
     end
    end
    if values then executing.impact_bonus_effects=Engine.snapshot(local_unit,false,nil,nil,nil,'impact_bonus')end
   end
   if (executing.attack_type=='ranged'or executing.attack_type=='melee')and executing.enemy and Engine.critical_damage_wants()and e.crit~=false then executing.critical_damage_effects=Engine.snapshot(local_unit,false,nil,nil,nil,'crit_damage')end
  end
 end
 local damage_error
 -- read by the place of each argument (37 today); a call of another shape inside an attack means a patch has moved them, so this stands down
 local shape
 local function fits(...)
  if shape~=nil then return shape end
  local n,profile,kind=select('#',...),(select(1,...)),(select(17,...))
  shape=n==37 and (not profile or type(profile)=='table')and (not kind or type(kind)=='string')
  if not shape then mod:error('Attribution damage metadata: the game\'s damage calculation has changed (%d arguments where 37 are read), so it is left out',n)end
  return shape
 end
 observer:wrap(Damage,'calculate',function(func,...)
  if executing and fits(...)then local ok,err=pcall(capture_damage,...);if not ok and not damage_error then damage_error=true;mod:error('Attribution damage metadata: %s',tostring(err))end end
  return func(...)
 end)
 function F.impact(hit)
  if not hit.effect_event or not hit.enemy then return end
  local e=hit.effect_event;e.damage=hit.damage;
  if (hit.impact_bonus_event or Engine.impact_bonus_wants(e))then
   -- Pre-hit target state is not a substitute for an unobserved native calculation.
   Engine.impact_bonus(hit.impact_bonus_event or {attack_type=e.attack_type,slot=e.slot},hit.impact_bonus_effects)
  end
  hit.impact_bonus_event=nil;hit.impact_bonus_effects=nil
  Engine.critical_damage(e,hit.critical_damage_effects)
  hit.critical_damage_effects=nil;if hit.weakspot~=nil then e.weakspot=hit.weakspot end
  local attack=hit.strength_attack
  Engine.connected_strength(attack,attack and attack.strength_event or e,attack and attack.strength_effects)
  if attack and attack.strength_counted then attack.strength_effects=nil;attack.strength_event=nil end
  hit.strength_attack=nil
  Engine.observe(hit.attack_type=='ranged'and 'ranged_impact'or 'impact','local',e,hit.effects)
  Engine.observe('enemy_target','local',e,hit.enemy_effects)
 end
 -- Server-only next-attack buffs (4, 5): the wearer's own shots, sweep finishes and triggers as this machine raises them.
 function F.proc_event(ext,event,params)
  if not session or not local_unit or type(ext)~='table'or ext._unit~=local_unit or not Engine.proc_wants(event)or not active()then return end
  local data=ScriptUnit.has_extension(local_unit,'unit_data_system');if data and data.is_resimulating then return end
  Engine.proc_event(event,params)
 end
 function F.buff_added(ext,index)
  if not session or not local_unit or type(ext)~='table'or ext._unit~=local_unit or not active()then return end
  local map,list=ext._buff_index_map,ext._buffs_by_index;if type(map)~='table'or type(list)~='table'then return end
  if type(index)=='table'then for _,i in ipairs(index)do Engine.buff_added(list[map[i]or false])end else Engine.buff_added(list[map[index]or false])end
 end
 function F.crit(run,unit,attack_type,wielded)
  if prepare(run,unit)then Engine.observe(attack_type=='ranged'and 'crit_check_ranged'or 'crit_check','local',{attack_type=attack_type or 'melee',slot=weapon_slot(wielded)},Engine.snapshot(unit))end
 end
 -- The action wrapper supplies one opportunity, after native chance reads but before roll procs.
 function F.crit_bonus_enabled()return active()and session~=nil and Engine.crit_bonus_wants()end
 function F.crit_begin(action,attack_type)
  if not active()or action._player_unit~=local_unit or attack_type~='melee'or not Engine.guarantee_wants()then return end
  local slot=action._inventory_component and action._inventory_component.wielded_slot
  if slot~='slot_primary'and slot~='slot_secondary'then return end
  local buffs=action._buff_extension;local prevented
  if buffs and type(buffs.has_keyword)=='function'then prevented=buffs:has_keyword('prevent_critical_strike')==true end
  return {effects=Engine.snapshot(local_unit,false,nil,nil,nil,'guarantee'),prevented=prevented}
 end
 function F.crit_bonus(unit,attack_type,bypassed,wielded_slot,pre)
  if not active()or unit~=local_unit or not Engine.crit_bonus_wants()then return end
  local slot=wielded_slot=='slot_primary'and 'melee'or wielded_slot=='slot_secondary'and 'ranged'
  if not slot then return end
  Engine.guarantee_check({attack_type=attack_type,slot=slot},pre,bypassed)
  local snapshot=not bypassed and Engine.snapshot(unit,false,nil,nil,nil,'crit_bonus')or {}
  Engine.observe(attack_type=='ranged'and 'crit_check_ranged'or 'crit_check','local',
   {attack_type=attack_type,slot=slot,crit_bonus_only=true,crit_bypassed=bypassed},snapshot)
 end
 function F.incoming(run,unit,attacker,profile,attack_type,amount)
  if not prepare(run,unit)then return end
  local data=attacker and ScriptUnit.has_extension(attacker,'unit_data_system');local breed=data and data:breed()
  local e=event(unit,attacker,{attack_type=attack_type},breed);e.damage_type=profile and profile.damage_type;e.damage=amount
  Engine.observe('incoming','local',e,Engine.snapshot(unit))
 end
 -- A client hears of a block a round trip after the server judged it, so its own perfect windows are kept and read at the newest
 -- server frame it holds. Within EDGE seconds of either end the hit is not known to be inside.
 local EDGE,windows=.05,{}
 local function block_started(t,ends)
  if type(t)~='number'or type(ends)~='number'or synchronous_reports()then return end
  -- an online correction plays the block's start again
  for i=#windows,1,-1 do if windows[i].start>=t then windows[i]=nil end end
  if #windows>=4 then table.remove(windows,1)end
  windows[#windows+1]={start=t,ends=ends}
 end
 local block_error
 observer:wrap(Block,'start_block_action',function(func,t,...)
  local result=pack(func(t,...));local ok,err=pcall(block_started,t,result[1])
  if not ok and not block_error then block_error=true;mod:error('Attribution perfect blocks: %s',tostring(err))end
  return unpack(result,1,result.n)
 end)
 local function perfect_at_server(data)
  local step=Managers.state.game_session.fixed_time_step
  local frame=data and type(data.last_received_fixed_frame)=='function'and data:last_received_fixed_frame()
  if type(step)~='number'or type(frame)~='number'then return end
  local t=frame*step
  for i=#windows,1,-1 do local w=windows[i]
   if t>=w.start+EDGE then if t<=w.ends-EDGE then return true elseif t>=w.ends+EDGE then return false end;return end
   if t>w.start-EDGE then return end
  end
 end
 function F.block(run,unit,attack_type)
  unit=unit or local_unit
  if prepare(run,unit)then
   local data=ScriptUnit.has_extension(unit,'unit_data_system');local block=data and data:read_component('block');local inventory=Engine.block_source_wants()and data and data:read_component('inventory')
   local slot=inventory and inventory.wielded_slot=='slot_primary'and 'melee'or inventory and inventory.wielded_slot=='slot_secondary'and 'ranged'or nil
   local perfect;if synchronous_reports()then perfect=block and block.is_perfect_blocking else perfect=perfect_at_server(data)end
   Engine.observe('block','local',{attack_type=attack_type,slot=slot,perfect=perfect},Engine.snapshot(unit))
  end
 end
 function F.target(run,target,scope,attack_type,unit,breed,profile)
  unit=unit or local_unit;local d=target and ScriptUnit.has_extension(target,"unit_data_system");breed=breed or d and d:breed()
  if not prepare(run,unit)or not Engine.wants('enemy_target',attack_type)then return end
  local generic=not (scope=='local'and executing)and Engine.wants('enemy_target',attack_type,true)
  local context=scope=='local'and report_context
  if context and (context.target~=target or context.profile~=profile)then context=nil end
  local e=context and context.event or generic and event(unit,target,{attack_type=attack_type},breed)or {attack_type=attack_type,tags=breed and breed.tags,source_breed=breed and breed.name}
  if e.warp==nil then e.warp=Effects.warp(profile,DamageSettings.warp_damage_types)end
  local snapshot=context and context.state or Engine.snapshot(target,true,scope,'out',attack_type,not generic)
  Engine.enemy_event('out',scope,e,snapshot)
  if generic then Engine.observe('enemy_target',scope,e,snapshot)end
 end
 function F.attacker(run,attacker,scope,attack_type,unit,breed)
  unit=unit or local_unit;local d=attacker and ScriptUnit.has_extension(attacker,"unit_data_system");breed=breed or d and d:breed()
  if not prepare(run,unit)or not Engine.wants('enemy_attacker',attack_type)then return end
  local generic=Engine.wants('enemy_attacker',attack_type,true)
  local e=generic and event(unit,attacker,{attack_type=attack_type},breed)or {attack_type=attack_type,tags=breed and breed.tags,source_breed=breed and breed.name}
  local snapshot=Engine.snapshot(attacker,true,scope,'in',attack_type,not generic)
  Engine.enemy_event('in',scope,e,snapshot)
  if generic then Engine.observe('enemy_attacker',scope,e,snapshot)end
 end
 -- a target's Hyper-Critical execution counts once, as the Career page counts it; a reused handle is a new extension
 local executions,executed_in
 local function executed(target)if executed_in~=session then executed_in=session;executions=setmetatable({},{__mode='k'})end;local seen=executions[target];executions[target]=true;return seen end
 function F.report(profile,target,attacker,result,amount,attack_type,critical,weakspot,dead_breed)
  -- A 0-damage report still is a hit: the Discharge explosion and the field's arcs arrive online as 'damaged' with 0 (match 596). Shield results are not hits.
  if not session or not active()or attacker~=local_unit or type(amount)~='number'or amount<0 or amount==0 and result~='died'and result~='staggered'and result~='hit'and result~='damaged'then return end
  local data=target and ScriptUnit.has_extension(target,'unit_data_system');local breed=data and data:breed()
  -- a client's killing report leaves the enemy out; the squad tally says which kind it settled, and its kill metrics need no more
  if not target and result=='died'and dead_breed and dead_breed.breed_type=='minion'then Engine.report(profile,result,dead_breed,nil,attack_type,weakspot);Engine.blitz(Blitz.profiles[profile and profile.name],result,nil,amount,profile and profile.name,Blitz.ticks[profile and profile.name]);return end
  if breed and breed.breed_type=='minion'then if HyperCritical.signature(profile,result,attack_type,critical)and HyperCritical.counts(breed)and not executed(data)then Engine.metric('hyper_critical','execution_kills',true)end;Engine.report(profile,result,breed,target,attack_type,weakspot);Engine.blitz(Blitz.profiles[profile and profile.name],result,target,amount,profile and profile.name,Blitz.ticks[profile and profile.name])end
 end
 function F.lucky_check(action)
  if not session or not active()or action._player_unit~=local_unit or not Engine.lucky_wants()then return end
  local slot=action._inventory_component and action._inventory_component.wielded_slot
  if slot=='slot_combat_ability'or slot=='slot_grenade_ability'then return end
  Engine.lucky_check(Engine.snapshot(local_unit,false,nil,nil,nil,'lucky'))
 end
 function F.ammo_returned(unit,amount)
  if session and active()and unit==local_unit then Engine.ammo_returned(amount)end
 end
 function F.forced_crit(action,auto)
  if session and active()and action._player_unit==local_unit then Engine.metric('lucky_crit','lucky_crit',auto==true and action._leadbelcher_shot==true)end
 end
 function F.wants(event_name)return session and Engine.wants(event_name)or false end
 load('resources')(observer,Reader,Engine,function()return local_unit end,active,mod)
 load('heat')(observer,Engine,function()return local_unit end,active,mod)
 local native_budgets=load('native_budget')(observer,Engine,function()return local_unit end,active,mod)
 load('penetration')(observer,Engine,load('penetration_math'),function()return local_unit end,active,mod,native_budgets)
 load('charge')(observer,Engine,load('charge_math'),function()return local_unit end,active,mod)
 activations=load('activations')(observer,Engine,load('activation_math'),function()return local_unit end,active,mod)
 load('wind_slash')(observer,Engine,function()return local_unit end,active,mod)
 load('ammo')(observer,Engine,load('ammo_math'),function()return local_unit end,active,mod)
 load('special_reach')(observer,Engine,function()return local_unit end,active,mod)
 load('cleave')(observer,Engine,load('cleave_math'),function()return local_unit end,active,mod,native_budgets)
 local resource_error
 observer:wrap('PlayerUnitAbilityExtension','restore_ability_resource',function(func,ext,kind,amount,...)
  local buff=active()and Reader.context()
  local results=pack(func(ext,kind,amount,...))
  if buff and ext._unit==local_unit then
   local ok,err=pcall(function()
    -- an ability that spends a pool (a Sister's Faith) gets points back, not seconds or charges
    local ability=(ext._equipped_abilities or {})[kind]
    local metric=ability and ability.usage_cost_type=='resource'and 'faith'or kind=='combat_ability'and 'cooldown'or kind=='pocketable_ability'and 'stimm_cooldown'or kind=='grenade_ability'and 'blitz_charge'or 'ability_resource'
    local requested,actual=results[1],results[2]
    if metric=='blitz_charge'then local cost=ext:get_ability_resource_cost_per_charge(kind);if cost and cost>0 then requested=(requested or 0)/cost;actual=(actual or 0)/cost end end
    Engine.resource(buff,metric,requested,actual)
   end)
   if not ok and not resource_error then resource_error=true;mod:error('Attribution resource: %s',tostring(err))end
  end
  return unpack(results,1,results.n)
 end)
 load('reload')(observer,Engine,function()return local_unit end,active,mod)
 local interactions=setmetatable({},{__mode='k'})
 observer:after('PlayerInteracteeExtension','started',function(ext,actor)
  if active()and actor==local_unit then
   local kind=ext:interaction_type()
   if kind=='revive'or kind=='pull_up'or kind=='remove_net'or kind=='rescue'then interactions[ext]={kind=kind,state=Engine.snapshot(local_unit)}end
  end
 end)
 observer:after('PlayerInteracteeExtension','stopped',function(ext,result,actor)
  local pending=interactions[ext];interactions[ext]=nil
  if active()and pending and result=='success'and (not actor or actor==local_unit)then Engine.observe('support','local',{support_kind=pending.kind},pending.state)end
 end)
 observer:after('PlayerUnitAbilityExtension','consume_ability_usage_cost',function(ext,ability_type)
  if active()and ext._unit==local_unit and ext._equipped_abilities and ext._equipped_abilities[ability_type]then
   -- a rollback replays the predicted action start, and the cast with it
   local data=ScriptUnit.has_extension(local_unit,'unit_data_system');if data and data.is_resimulating then return end
   Engine.ability(ext._equipped_abilities[ability_type].name)
  end
 end)
 -- a use the game makes no call for here (Telekine Shield, Stimm Supply, Chorus, Brain Burst, Smite), seen by the Support page
 function F.ability_used(name)if session and active()then Engine.ability(name)end end
 -- Grenadier (139): the server spawns the extra grenade beside the first; every client builds both projectiles' fx extensions with owner and template.
 local grenade_projectiles={frag_grenade=true,krak_grenade=true,smoke_grenade=true}
 observer:after('ProjectileFxExtension','init',function(ext,context,unit,data)
  if active()and data and data.owner_unit==local_unit and grenade_projectiles[data.projectile_template_name]then Engine.throw_spawn(data.projectile_template_name,Managers.time and Managers.time:time('gameplay'))end
 end)
 return F
end
