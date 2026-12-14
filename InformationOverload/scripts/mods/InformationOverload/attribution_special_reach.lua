-- Powered-sweep uses and unique enemy contacts; no claim of extra reach.
return function(observer,engine,own,active,mod)
 local states=setmetatable({},{__mode='k'});local reported=false
 local function eligible(action)
  if not active()or action._player_unit~=own()then return false end
  local data=action._unit_data_extension or ScriptUnit.has_extension(action._player_unit,'unit_data_system')
  return not(data and data.is_resimulating)
 end
 observer:after('ActionSweep','start',function(action)
  states[action]=nil
  if not eligible(action)then return end
  local component=action._weapon_action_component
  local inventory=action._inventory_component
  if component and component.special_active_at_start and inventory and inventory.wielded_slot=='slot_primary'then
   states[action]=engine.special_begin('melee')
  end
 end)
 observer:wrap('ActionSweep','_process_hit',function(func,action,t,target,...)
  local context=states[action]
  if context then
   local ok,err=pcall(function()
    if not eligible(action)or not HEALTH_ALIVE[target]then return end
    local data=ScriptUnit.has_extension(target,'unit_data_system');local breed=data and data:breed()
    if breed and breed.breed_type=='minion'then engine.special_target(context,target)end
   end)
   if not ok and not reported then reported=true;mod:error('Attribution special reach: %s',tostring(err))end
  end
  return func(action,t,target,...)
 end)
 observer:after('ActionSweep','finish',function(action)states[action]=nil end)
 observer:after('ActionSweep','_exit_damage_window',function(action)states[action]=nil end)
end
