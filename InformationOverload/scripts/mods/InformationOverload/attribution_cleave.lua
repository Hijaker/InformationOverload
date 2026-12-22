-- Native sweep budgets/consumption shared by the cleave rules. No retained contact log.
return function(observer,engine,maths,own,active,mod,native_budgets)
 local DamageProfile=require('scripts/utilities/attack/damage_profile')
 local PowerLevel=require('scripts/utilities/attack/power_level')
 local HitMass=require('scripts/utilities/attack/hit_mass')
 local Armor=require('scripts/utilities/attack/armor')
 local Health=require('scripts/utilities/health')
 local refund_keyword=(require('scripts/settings/buff/buff_settings').keywords or {}).melee_infinite_cleave_on_headshot or 'melee_infinite_cleave_on_headshot'
 local states=setmetatable({},{__mode='k'});local calculation,contact;local errors={}
 local function pack(...)return {n=select('#',...),...}end
 local function safe(label,fn,...)
  local ok,value=pcall(fn,...)
  if ok then return value,true end
  if not errors[label]then errors[label]=true;mod:error('Attribution cleave %s: %s',label,tostring(value))end
  return nil,false
 end
 local function wanted(action)
  if not active()or not engine.cleave_wants()then return false end
  local unit=own();if not unit or action._player_unit~=unit then return false end
  local data=action._unit_data_extension or ScriptUnit.has_extension(action._player_unit,'unit_data_system')
  return not (data and data.is_resimulating)
 end
 local function guarded(action)local value=safe('wanted',wanted,action);return value==true end
 local function close(action)
  local s=states[action];states[action]=nil
  if s and s.epoch==engine.cleave_epoch()and wanted(action)then
   local result,reason=maths.finish(s.reference);engine.cleave_close(result,reason)
  end
 end
 observer:wrap('ActionSweep','start',function(func,action,...)
  states[action]=nil
  if not guarded(action)then return func(action,...)end
  states[action]=safe('start',function()return {budgets={},reference=maths.new(),epoch=engine.cleave_epoch()}end)
  local result=pack(pcall(func,action,...))
  if not result[1]then states[action]=nil;error(result[2],0)end
  return unpack(result,2,result.n)
 end)
 observer:wrap('ActionSweep','_hit_mass_damage_profile',function(func,action,...)
  if not states[action]then return func(action,...)end
  local result=pack(func(action,...));local s=states[action]
  if s then s.normal,s.special=result[1],result[2]end
  return unpack(result,1,result.n)
 end)
 observer:wrap('ActionSweep','_calculate_max_hit_mass',function(func,action,profile,...)
  local s=states[action]
  if not s or not guarded(action)then return func(action,profile,...)end
  local previous=calculation;local c={profile=profile};calculation=c
  local result=pack(pcall(func,action,profile,...));calculation=previous
  if not result[1]then error(result[2],0)end
  local power,charge,critical=...
  safe('infinite budget',function()
   if result[2]==math.huge and action._auto_completed and engine.cleave_unstoppable_wants()and action._buff_extension:has_keyword('fully_charged_attacks_infinite_cleave')and not action._buff_extension:has_keyword('melee_infinite_cleave')and not action._buff_extension:has_keyword('melee_infinite_cleave_critical_strike')then
    local owners=safe('infinite ownership',engine.cleave_unstoppable_owners,action._buff_extension,(action._inventory_component or {}).wielded_slot)
    local any=false;for _,owned in pairs(owners or {})do if owned==true then any=true end end
    if any then
     local old=calculation;calculation=c
     local recovered,ok=safe('finite budget reference',function()
      local lerps=DamageProfile.lerp_values(profile,own())
      local a,b=DamageProfile.max_hit_mass(profile,power,charge,lerps,critical,own(),'melee')
      return {attack=a,impact=b,owners=owners}
     end)
     calculation=old
     if ok then c.recovered=recovered end
    end
   end
   -- man-stopper on a ranged-slot melee crit; a reference recovered above is kept
   if not c.recovered and result[2]==math.huge and c.uncapped and type(c.uncapped.attack)=='number'and type(c.uncapped.impact)=='number'and native_budgets then
    local owners=safe('critical ownership',engine.manstopper_owners,action._buff_extension,(action._inventory_component or {}).wielded_slot,critical,'melee')
    c.recovered={attack=c.uncapped.attack,impact=c.uncapped.impact,owners=owners or {}}
   end
  end)
  safe('budget',function()
   local limits={}
   if c.recovered then
    for key,owned in pairs(c.recovered.owners)do if owned==true then limits[key]=math.max(c.recovered.attack,c.recovered.impact)end end
   elseif type(c.attack)=='number'and type(c.impact)=='number'and math.max(c.attack,c.impact)==result[2]then
    for key,delta in pairs(c.parameters or {})do local both=type(delta)=='table'and delta;limits[key]=maths.budget(c.attack,c.impact,c.modifier,both and both.attack or delta,both and c.impact_modifier,both and both.impact)end
   end
   s.budgets[profile]={limits=limits,live=result[2],mass_keys=c.mass_keys}
  end)
  return unpack(result,2,result.n)
 end)
 observer:wrap(PowerLevel,'scale_power_level_to_power_type_curve',function(func,level,kind,stats,attack_type,...)
  if not calculation or not calculation.reading or kind~='cleave'or attack_type~='melee'then return func(level,kind,stats,attack_type,...)end
  local result=pack(func(level,kind,stats,attack_type,...));local c=calculation
  safe('modifier',function()
   stats=stats or {}
   c.modifier=(stats.max_hit_mass_attack_modifier or 1)+(c.profile.psyker_smite and stats.psyker_smite_max_hit_mass_attack_modifier or 1)+(stats.max_melee_hit_mass_attack_modifier or 1)-2;c.impact_modifier=(stats.max_hit_mass_impact_modifier or 1)+(c.profile.psyker_smite and stats.psyker_smite_max_hit_mass_impact_modifier or 1)-1
  end)
  return unpack(result,1,result.n)
 end)
 observer:wrap(DamageProfile,'max_hit_mass',function(func,profile,power,charge,lerps,crit,unit,kind,...)
  local c=calculation
  if not c or unit~=own()or kind~='melee'then return func(profile,power,charge,lerps,crit,unit,kind,...)end
  local before=native_budgets and native_budgets.sequence()
  c.reading=true;local result=pack(pcall(func,profile,power,charge,lerps,crit,unit,kind,...));c.reading=false
  if not result[1]then error(result[2],0)end
  if native_budgets then c.uncapped=native_budgets.read(before,profile,'melee')end
  safe('native budget',function()c.attack=result[2];c.impact=result[3];c.parameters,c.mass_keys=engine.cleave_parameters()end)
  return unpack(result,2,result.n)
 end)
 observer:wrap('ActionSweep','_current_max_hit_mass',function(func,action,component,...)
  if not contact or contact.action~=action then return func(action,component,...)end
  local result=pack(func(action,component,...));local c=contact;local s=states[action]
  -- what is read after the game's call is contained, so a patch that reshapes it costs the reading and never the swing
  if c and c.action==action and s then safe('max hit mass',function()
   c.live=result[1];local profile=component.special_active_at_start and s.special or s.normal
   local budget=s.budgets[profile]
   if budget and budget.live==c.live then c.limits=budget.limits;c.mass_keys=budget.mass_keys end
  end)end
  return unpack(result,1,result.n)
 end)
 observer:wrap(HitMass,'target_hit_mass',function(func,attacker,target,weak,critical,kind,...)
  local c=contact
  if not c or c.mass_read or target~=c.target or attacker~=own()or kind~='melee'or not safe('mass wants',function()return engine.cleave_cost_wants()or engine.cleave_bypass_wants()or engine.cleave_unstoppable_wants()or engine.cleave_refund_wants()end)then return func(attacker,target,weak,critical,kind,...)end
  local result=pack(func(attacker,target,weak,critical,kind,...));c.mass_read=true
  safe('mass read',function()
   c.mass_factors=safe('mass factors',engine.cleave_factors)
   if engine.cleave_refund_wants()then
    c.refund_owners=safe('refund ownership',engine.cleave_refund_owners,c.action._buff_extension,(c.action._inventory_component or {}).wielded_slot)
    safe('pre-refund mass',function()
     local settings=c.settings or {};local armor=Armor.armor_type(target,c.breed,c.zone,'melee')
     c.refund_cost=result[1]*((settings.action_armor_hit_mass_mod or {})[armor]or 1)
     local ext=c.action._buff_extension
     local ignore=critical and ext:has_keyword('ignore_armor_aborts_attack_critical_strike')or ext:has_keyword('ignore_armor_aborts_attack')or ext:has_keyword('use_reduced_hit_mass')or settings.ignore_armor_aborts_attack
     local ragdoll=Health.is_ragdolled(target)
     c.refund_stop=c.enemy and not ragdoll and ((not ignore and Armor.aborts_attack(target,c.breed,c.zone))or maths.breed_stop(settings,c.action._weapon_action_component.special_active_at_start,c.breed))or false
    end)
   end
   if engine.cleave_unstoppable_wants()then
    c.unstoppable=safe('unstoppable ownership',engine.cleave_unstoppable_owners,c.action._buff_extension,(c.action._inventory_component or {}).wielded_slot)
    c.unstoppable_ignore=c.action._buff_extension:has_keyword('ignore_armor_aborts_attack')==true
   end
   if engine.cleave_bypass_wants()or engine.cleave_unstoppable_wants()then
    c.bypasses=safe('bypass ownership',engine.cleave_bypasses,c.action._buff_extension,critical,(c.action._inventory_component or {}).wielded_slot)
    local needs_armour=false;for _,owned in pairs(c.unstoppable or {})do if owned==true and c.unstoppable_ignore then needs_armour=true end end
    for _,remove in pairs(c.bypasses or {})do if remove==true then needs_armour=true end end
    if needs_armour then
     if Health.is_ragdolled(target)then c.armor_stop=false
     else c.armor_stop=safe('reference armour',Armor.aborts_attack,target,c.breed,c.zone)end
    end
   end
  end)
  return unpack(result,1,result.n)
 end)
 observer:wrap('ActionSweep','_process_hit',function(func,action,t,target,...)
  local s=states[action]
  if not s or not guarded(action)or not safe('epoch',function()return s.epoch==engine.cleave_epoch()end)then states[action]=nil;return func(action,t,target,...)end
  if s.reference.invalid then return func(action,t,target,...)end
  local zone=select(6,...);local settings=select(3,...)
  local c=safe('contact input',function()
   -- Native spline lanes abort independently. Their unobserved reference contacts
   -- cannot be inferred from one globally stopped contact prefix.
   if type(action._sweep_splines)~='table'or #action._sweep_splines~=1 then s.reference.invalid='multiple_or_missing_sweeps'end
   local refund_active=action._buff_extension:has_keyword(refund_keyword)
   local refund_keys=engine.cleave_refund_wants()and engine.cleave_refund_keys()or nil
   if refund_active and(not refund_keys or not next(refund_keys))then s.reference.invalid='kill_refund_keyword'end
   local ext=target and ScriptUnit.has_extension(target,'unit_data_system');local breed=ext and ext:breed()
   return {refund_active=refund_active,refund_keys=refund_keys,action=action,target=target,breed=breed,zone=zone,settings=settings,before=action._amount_of_mass_hit,killed=action._num_killed_enemies or 0,
    enemy=HEALTH_ALIVE[target]and breed and breed.breed_type=='minion'or false}
  end)
  local previous=contact;contact=c;local result=pack(pcall(func,action,t,target,...));contact=previous
  if not result[1]then states[action]=nil;error(result[2],0)end
  local _,captured=safe('contact output',function()
   if not c then s.reference.invalid='capture';return end
   local after=action._amount_of_mass_hit
   local refund=c.enemy and (action._num_killed_enemies or 0)>c.killed and after==c.before
   local costs
   if next(c.mass_keys or {})then
    costs={};for key in pairs(c.mass_keys)do
     local factor=c.mass_factors and c.mass_factors[key]
     costs[key]=type(factor)=='number'and factor>0 and factor==factor and factor<math.huge and (after-c.before)/factor or false
    end
   end
   local stops
   if engine.cleave_bypass_wants()then
    costs=costs or {};stops={}
    for key,remove in pairs(c.bypasses or {})do
     if remove=='unknown'then costs[key]=false;stops[key]='unknown'
     elseif remove then
      -- Native HitMass reduces living minion mass by 0.25; props/players retain their cost.
      costs[key]=c.enemy and (after-c.before)/0.25 or after-c.before
      stops[key]=c.enemy and not(c.settings or {}).ignore_armor_aborts_attack and c.armor_stop
      if stops[key]==nil then costs[key]=false;stops[key]='unknown'end
     end
    end
    if not c.bypasses then s.reference.invalid='bypass_capture'end
   end
   if engine.cleave_unstoppable_wants()then
    costs=costs or {};stops=stops or {}
    for key,owned in pairs(c.unstoppable or {})do
     if owned=='unknown'then costs[key]=false;stops[key]='unknown'
     elseif owned and c.unstoppable_ignore then
      stops[key]=c.enemy and not(c.settings or {}).ignore_armor_aborts_attack and c.armor_stop
      if stops[key]==nil then costs[key]=false;stops[key]='unknown'end
     end
    end
    if not c.unstoppable then s.reference.invalid='unstoppable_capture'end
   end
   if engine.cleave_refund_wants()then
    costs=costs or {};stops=stops or {}
    if c.refund_active then
     local filtered={};for key in pairs(c.refund_keys)do if c.limits and c.limits[key]then filtered[key]=c.limits[key]end end;c.limits=filtered
    end
    for key in pairs(c.refund_keys)do
     local owner=c.refund_owners and c.refund_owners[key]
     if owner=='unknown'or owner==nil or type(c.refund_cost)~='number'or type(c.refund_stop)~='boolean'then costs[key]=false;stops[key]='unknown'
     else costs[key]=c.refund_cost;stops[key]=c.refund_stop end
    end
   end
   maths.contact(s.reference,target,c.enemy,c.before,after,c.live,c.limits,not not result[2],not not result[3],refund,costs,stops)
  end)
  if not captured then s.reference.invalid='capture'end
  return unpack(result,2,result.n)
 end)
 for _,method in ipairs({'finish','_exit_damage_window'})do
  observer:wrap('ActionSweep',method,function(func,action,...)
   if not states[action]then return func(action,...)end
   local result=pack(func(action,...));safe('close',close,action);return unpack(result,1,result.n)
  end)
 end
 observer:wrap('ActionSweep','server_correction_occurred',function(func,action,...)
  states[action]=nil;return func(action,...)
 end)
end
