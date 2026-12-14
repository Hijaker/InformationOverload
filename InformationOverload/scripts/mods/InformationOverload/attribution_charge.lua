-- Sample only completed native charge thresholds, never every frame's buffs.
return function(observer,engine,maths,own,active,mod)
 local Class=require('scripts/extension_systems/weapon/actions/modules/charge_action_module')
 local states=setmetatable({},{__mode='k'});local reported=false
 local function pack(...)return {n=select('#',...),...}end
 local function report(err)if not reported then reported=true;mod:error('Attribution charge: %s',tostring(err))end end
 local function eligible(self)
  if not active()or not engine.charge_wants()or self._player_unit~=own()then return false end
  local data=ScriptUnit.has_extension(own(),'unit_data_system')
  return data and not data.is_resimulating and data:read_component('inventory').wielded_slot=='slot_secondary'
 end
 observer:after(Class,'reset',function(self)
  states[self]=nil
  if eligible(self)then local c=self._action_module_charge_component;states[self]={start=c.charge_start_time,epoch=engine.activation_epoch()}end
 end)
 observer:wrap(Class,'fixed_update',function(func,self,dt,t,time_in_action,override,chained,...)
  local s=states[self]
  local ok,go=pcall(function()return s and s.epoch==engine.activation_epoch()and eligible(self)end)
  if not ok then report(go)end
  if not ok or not go then states[self]=nil;return func(self,dt,t,time_in_action,override,chained,...)end
  local c=self._action_module_charge_component
  if s.max==nil then s.max=c.max_charge end
  local result=pack(func(self,dt,t,time_in_action,override,chained,...))
  local done,err=pcall(function()
   if chained or c.charge_start_time~=s.start or c.max_charge~=s.max then s.invalid=true end
   if not s.completed and type(c.charge_level)=='number'and type(c.max_charge)=='number'and c.charge_level>=c.max_charge then
    s.completed=true
    local template=self._weapon_extension:charge_template()
    local total=self._buff_extension:stat_buffs().charge_up_time
    engine.charge_complete(override or template.charge_duration,total,template.min_charge or 0,c.max_charge,maths,s.invalid)
   end
  end)
  if not done then report(err)end
  return unpack(result,1,result.n)
 end)
 observer:after(Class,'finish',function(self)states[self]=nil end)
end
