-- Power Cycler owns a consumed-use counter, not a remaining-charge pool.
return function(observer,engine,maths,own,active,mod)
 local Class=require('scripts/extension_systems/weapon/special_classes/weapon_special_deactivate_after_num_activations')
 local Utility=require('scripts/utilities/weapon_special')
 local reading
 local states=setmetatable({},{__mode='k'});local reported=false
 local function pack(...)return {n=select('#',...),...}end
 local function eligible(self)
  if not active()or not engine.activation_wants()or self._player_unit~=own()then return false end
  local data=ScriptUnit.has_extension(own(),'unit_data_system')
  return data and not data.is_resimulating and data:write_component('slot_primary')==self._inventory_slot_component
 end
 local function report(err)if not reported then reported=true;mod:error('Attribution activation: %s',tostring(err))end end
 local function close(self)
  local s=states[self];states[self]=nil
  if s and s.epoch==engine.activation_epoch()and eligible(self)then engine.activation_result(s)end
 end
 observer:after(Class,'on_special_activation',function(self)
  close(self)
  if eligible(self)then local s=maths.new();s.epoch=engine.activation_epoch();states[self]=s end
 end)
 observer:after(Class,'on_special_deactivation',function(self)
  local s=states[self]
  if s and s.inside then s.close=true else close(self)end
 end)
 observer:wrap(Utility,'update_active',function(func,t,tweak,slot,buffs,...)
  local c=reading
  if c and c.slot==slot then
   c.after=slot.num_special_charges
   local ok,total,delta=pcall(function()return buffs:stat_buffs().weapon_special_max_activations,engine.activation_delta()end)
   if ok then c.total=total;c.delta=delta else
    c.s.invalid=true
    report(total)
   end
  end
  return func(t,tweak,slot,buffs,...)
 end)
 observer:wrap(Class,'on_exit_damage_window',function(func,self,...)
  local s=states[self]
  local ok,go=pcall(function()return s and s.epoch==engine.activation_epoch()and eligible(self)end)
  if not ok then report(go)end
  if not ok or not go then states[self]=nil;return func(self,...)end
  local slot=self._inventory_slot_component;local before=slot.num_special_charges
  local previous=reading;local c={s=s,slot=slot};reading=c;s.inside=true
  local result=pack(pcall(func,self,...));reading=previous;s.inside=nil
  if not result[1]then states[self]=nil;error(result[2],0)end
  local done,err=pcall(function()
   maths.consume(s,before,c.after or slot.num_special_charges,self._tweak_data.num_activations,c.total,c.delta)
   if s.close then close(self)end
  end)
  if not done then states[self]=nil;report(err)end
  return unpack(result,2,result.n)
 end)
 return {finish=function()for self in pairs(states)do close(self)end end}
end
