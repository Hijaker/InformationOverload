-- Direct hitscan/pellet shot scope; no projectile or flame capture.
return function(observer,engine,maths,own,active,mod,native_budgets)
 local Profile=require('scripts/utilities/attack/damage_profile')
 local Mass=require('scripts/utilities/attack/hit_mass')
 local Armor=require('scripts/utilities/attack/armor')
 local shot,contact;local errors={}
 local function pack(...)return {n=select('#',...),...}end
 local function safe(label,fn,...)
  local ok,value=pcall(fn,...)
  if ok then return value end
  if not errors[label]then errors[label]=true;mod:error('Attribution penetration %s: %s',label,tostring(value))end
 end
 local function eligible(action)
  if not active()or not engine.penetration_wants()or action._player_unit~=own()or(action._inventory_component or {}).wielded_slot~='slot_secondary'then return false end
  local name=(action._weapon_template or {}).name
  if type(name)=='string'and (name:find('force_staff',1,true)or name:find('forcestaff',1,true))then return false end
  local data=action._unit_data_extension or ScriptUnit.has_extension(own(),'unit_data_system')
  return not(data and data.is_resimulating)
 end
 local function close_ray(s)
  if s.ray then if s.pending then s.ray.invalid=true end;maths.close_ray(s.model,s.ray)end
  s.ray=nil;s.pending=nil
 end
 local function scope(func,action,...)
  if not eligible(action)then return func(action,...)end
  local previous=shot;local s={action=action,model=maths.new(engine.penetration_keys()),epoch=engine.activation_epoch()};shot=s
  local result=pack(pcall(func,action,...));shot=previous
  if not result[1]then error(result[2],0)end
  if s.epoch==engine.activation_epoch()and eligible(action)then
   safe('shot close',function()close_ray(s);engine.penetration_close(maths.finish(s.model))end)
  end
  return unpack(result,2,result.n)
 end
 observer:wrap('ActionShootHitScan','_shoot',scope)
 observer:wrap('ActionShootPellets','_process_hits',scope)
 observer:wrap(Profile,'max_hit_mass',function(func,profile,power,charge,lerps,critical,unit,kind,...)
  if not shot or unit~=own()or kind~='ranged'then return func(profile,power,charge,lerps,critical,unit,kind,...)end
  local before=native_budgets and native_budgets.sequence()
  local result=pack(func(profile,power,charge,lerps,critical,unit,kind,...))
  if shot and unit==own()and kind=='ranged'then safe('ray start',function()
   close_ray(shot)
   local overrides={}
   if result[1]==math.huge and critical and native_budgets then
    local c=native_budgets.read(before,profile,'ranged')
    local owners=engine.manstopper_owners(ScriptUnit.has_extension(unit,'buff_system'),(shot.action._inventory_component or {}).wielded_slot,critical,'ranged')
    if c then for key,owned in pairs(owners)do if owned==true then overrides[key]={attack=c.attack,impact=c.impact}end end end
   end
   local ext=ScriptUnit.has_extension(unit,'buff_system');local budgets=engine.penetration_budgets and engine.penetration_budgets(ext and ext:stat_buffs())
   if budgets then for key,scale in pairs(budgets)do overrides[key]={attack=scale and result[1]*scale or -1,impact=result[2]}end end
   shot.ray=maths.ray(shot.model,result[1],result[2],overrides);shot.attack=result[1];shot.impact=result[2]
  end)end
  return unpack(result,1,result.n)
 end)
 observer:wrap(Mass,'target_hit_mass',function(func,unit,target,weak,critical,kind,...)
  local result=pack(func(unit,target,weak,critical,kind,...))
  local c=contact
  if c and c.target==target and unit==own()and kind=='ranged'then
   c.cost=result[1];c.factors=safe('native factors',engine.penetration_factors,weak,false,c.enemy)
  end
  return unpack(result,1,result.n)
 end)
 observer:wrap(Mass,'consume_hit_mass',function(func,unit,target,a,i,weak,critical,kind,override,...)
  local s=shot
  if not s or not s.ray or unit~=own()or kind~='ranged'then return func(unit,target,a,i,weak,critical,kind,override,...)end
  local c={target=target,alive=not not HEALTH_ALIVE[target]}
  local captured=safe('contact start',function()
   local data=ScriptUnit.has_extension(target,'unit_data_system');local breed=data and data:breed()
   c.enemy=c.alive and breed and breed.breed_type=='minion'or false
   if c.enemy then s.ray.actual[target]=true end
   if s.pending or a~=s.attack or i~=s.impact then s.ray.invalid=true end
   if override then c.cost=override;c.factors=engine.penetration_factors(weak,true,c.enemy)end
   return true
  end)
  if not captured then s.ray.invalid=true end
  local previous=contact;contact=c;local result=pack(pcall(func,unit,target,a,i,weak,critical,kind,override,...));contact=previous
  if not result[1]then error(result[2],0)end
  c.attack=result[2];c.impact=result[3];s.attack=c.attack;s.impact=c.impact;s.pending=c
  return unpack(result,2,result.n)
 end)
 observer:wrap(Mass,'stopped_attack',function(func,target,zone,a,i,impact,...)
  local result=pack(func(target,zone,a,i,impact,...));local s=shot;local c=s and s.pending
  if s and s.ray and c and c.target==target then
   s.pending=nil
   local captured=safe('contact stop',function()
    if a~=c.attack or i~=c.impact then s.ray.invalid=true end
    local costs={}
    for key in pairs(s.model.cases)do local factor=c.factors and c.factors[key]
     costs[key]=type(c.cost)=='number'and type(factor)=='number'and factor>0 and factor<=1 and c.cost/factor or false
    end
    local armor=false
    if c.alive then local data=ScriptUnit.has_extension(target,'unit_data_system');armor=Armor.aborts_attack(target,data and data:breed(),zone)end
    maths.contact(s.ray,target,c.enemy,c.alive,costs,armor,not not(impact or {}).destroy_on_impact,result[1])
    return true
   end)
   if not captured then s.ray.invalid=true end
  end
  return unpack(result,1,result.n)
 end)
end
