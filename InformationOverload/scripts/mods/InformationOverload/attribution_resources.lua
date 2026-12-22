-- Record native resource outputs under the currently executing selected buff.
return function(observer,reader,engine,own,active,mod)
 local R={};local errors={}
 local function pack(...)return {n=select('#',...),...}end
 local function safe(kind,fn,...)
  local ok,value=pcall(fn,...)
  if ok then return value end
  if not errors[kind]then errors[kind]=true;mod:error('Attribution resource %s: %s',kind,tostring(value))end
 end
 local function notify(buff,kind,requested,actual)if type(actual)=='number'and actual>=0 then engine.resource(buff,kind,requested,actual)end end
 local function health_metric(method,kind,getter)
  observer:wrap('PlayerUnitHealthExtension',method,function(func,ext,amount,...)
   local buff=ext._unit==own()and reader.context();if buff and not active()then buff=nil end
   local before=buff and safe(kind,getter,ext)
   local result=pack(func(ext,amount,...))
   if type(before)=='number'then local after=safe(kind,getter,ext);if type(after)=='number'then safe(kind,notify,buff,kind,amount,kind=='corruption'and before-after or after-before)end end
   return unpack(result,1,result.n)
  end)
 end
 health_metric('add_heal','health',function(ext)return ext:current_health()end)
 health_metric('reduce_permanent_damage','corruption',function(ext)return ext:permanent_damage_taken()end)
 local Ammo=require('scripts/utilities/ammo');local pending={}
 local function own_slot(slot)
  local unit=own();local ext=unit and ScriptUnit.has_extension(unit,'unit_data_system')
  -- callers pass the write component, a different table from read_component
  return ext and (slot==ext:write_component('slot_primary')or slot==ext:write_component('slot_secondary'))
 end
 for _,method in ipairs({'add_to_reserve','add_to_clip','transfer_from_reserve_to_clip','set_current_ammo_in_clips'})do
  observer:wrap(Ammo,method,function(func,slot,amount,...)
   local buff=not pending[slot]and reader.context()
   if buff and not (safe('ammo owner',own_slot,slot)and active())then buff=nil end
   local reserve,clip
   if buff then reserve=slot.current_ammunition_reserve;clip=safe('ammo',Ammo.current_ammo_in_clips,slot);pending[slot]=true end
   local result=pack(func(slot,amount,...))
   if buff then
    pending[slot]=nil
    local after=safe('ammo',Ammo.current_ammo_in_clips,slot)
    if type(clip)=='number'and type(after)=='number'and (after>clip or after==clip and method~='add_to_reserve')then safe('ammo',notify,buff,'magazine_ammo',method~='set_current_ammo_in_clips'and amount or nil,after-clip)end
    local now=type(reserve)=='number'and slot.current_ammunition_reserve
    if type(now)=='number'and now>reserve then safe('ammo',notify,buff,'reserve_ammo',amount,now-reserve)end
   end
   return unpack(result,1,result.n)
  end)
 end
 local Stamina=require('scripts/utilities/attack/stamina')
 local Warp=require('scripts/utilities/warp_charge')
 local function stamina_value(unit)
  local ext=ScriptUnit.has_extension(unit,'unit_data_system');local c=ext and ext:read_component('stamina');return c and c.current_fraction
 end
 for _,method in ipairs({'add_stamina','add_stamina_percent'})do
  observer:wrap(Stamina,method,function(func,unit,amount,...)
   local buff=unit==own()and reader.context();if buff and not active()then buff=nil end;local before=buff and safe('stamina',stamina_value,unit)
   local result=pack(func(unit,amount,...))
   if type(before)=='number'then local after=safe('stamina',stamina_value,unit);if type(after)=='number'then safe('stamina',notify,buff,'stamina',nil,(after-before)*100)end end
   return unpack(result,1,result.n)
  end)
 end
 -- read only as the game passes them today, so a patch that reorders them costs the figure and never the game's call
 local function quelled(buff,amount,component,before)notify(buff,'peril',amount*100,(before-component.current_percentage)*100)end
 observer:wrap(Warp,'decrease_immediate',function(func,amount,component,unit,...)
  local buff=unit==own()and reader.context();if buff and not active()then buff=nil end;local before=buff and type(component)=='table'and component.current_percentage
  local result=pack(func(amount,component,unit,...))
  if type(before)=='number'then safe('peril',quelled,buff,amount,component,before)end
  return unpack(result,1,result.n)
 end)
 -- Psyker Peril (174): the wearer's own Peril gained, passively quelled and vented, as events weighted by the Peril moved, with the wearer's buffs sampled
 -- before the native call. Rollback resimulation repeats predicted calls and is skipped.
 local function peril(kind,unit,component,extra,func,...)
  if unit==nil or unit~=own()or type(component)~='table'or not active()or not safe('peril',engine.peril_wants,kind)then return func(...)end
  local before=component.current_percentage
  -- Peril at 0 cannot be quelled or vented, so no sample is taken
  if type(before)~='number'or kind~='peril_gain'and before<=0 then return func(...)end
  local data=ScriptUnit.has_extension(unit,'unit_data_system')
  if data and data.is_resimulating then return func(...)end
  local snapshot=safe('peril',engine.snapshot,unit)
  local result=pack(func(...))
  local after=component.current_percentage
  if snapshot and type(after)=='number'then
   local moved=(kind=='peril_gain'and after-before or before-after)*100
   if moved>0 then local e={amount=moved};for k,v in pairs(extra or {})do e[k]=v end;safe('peril',engine.observe,kind,'local',e,snapshot)end
  end
  return unpack(result,1,result.n)
 end
 observer:wrap(Warp,'increase_immediate',function(func,t,level,component,template,unit,...)
  return peril('peril_gain',unit,component,{smite=type(template)=='table'and template.psyker_smite==true},func,t,level,component,template,unit,...)
 end)
 observer:wrap(Warp,'increase_over_time',function(func,dt,t,level,component,template,unit,...)
  return peril('peril_gain',unit,component,{smite=type(template)=='table'and template.psyker_smite==true},func,dt,t,level,component,template,unit,...)
 end)
 observer:wrap(Warp,'update',function(func,dt,t,component,player,unit,...)return peril('peril_quell',unit,component,nil,func,dt,t,component,player,unit,...)end)
 observer:wrap(Warp,'update_venting',function(func,dt,t,player,component,...)return peril('peril_vent',type(player)=='table'and player.player_unit or nil,component,nil,func,dt,t,player,component,...)end)
 -- Peril Equilibrium writes its component directly rather than using WarpCharge.
 reader.before_update=function(buff)
  if not active()or (buff._template_context or {}).unit~=own()or buff._template_name~='psyker_weapon_attacks_peril_equilibrium'then return end
  local component=(buff._template_data or {}).warp_charge_component
  return component and component.current_percentage
 end
 reader.after_update=function(buff,before)
  local component=(buff._template_data or {}).warp_charge_component
  local now=type(component)=='table'and component.current_percentage
  if type(before)=='number'and type(now)=='number'and now>before then engine.resource(buff,'peril_generated',nil,(now-before)*100)end
 end
 -- This native proc writes the inventory component directly, bypassing utilities.
 reader.before_proc=function(buff)
  if not active()or (buff._template_context or {}).unit~=own()or buff._template_name~='weapon_trait_bespoke_powersword_p3_refund_charge_on_weapon_special_weakspot_kill'then return end
  local component=(buff._template_data or {}).inventory_slot_component
  local data=ScriptUnit.has_extension(own(),'unit_data_system')
  if not data or data.is_resimulating or component~=data:write_component('slot_primary')then return end
  return component and component.num_special_charges
 end
 reader.after_proc=function(buff,before)
  local component=(buff._template_data or {}).inventory_slot_component
  local after=component and component.num_special_charges
  if type(before)=='number'and type(after)=='number'and after>=before then engine.resource(buff,'weapon_charge',nil,after-before)end
 end
 return R
end
