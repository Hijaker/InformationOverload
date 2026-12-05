-- Marginal heat saved at native generation calls. No extra update loop or sampler.
return function(observer,engine,own,active,mod)
 local Overheat=require('scripts/utilities/overheat')
 local Shared=require('scripts/utilities/shared_overheat_and_warp_charge_functions')
 local context;local reported=false
 local function pack(...)return {n=select('#',...),...}end
 observer:wrap(Overheat,'increase_immediate',function(func,t,charge,slot,template,unit,critical,...)
  if not active()or unit~=own()or not engine.heat_wants('immediate')then return func(t,charge,slot,template,unit,critical,...)end
  local ext=ScriptUnit.has_extension(unit,'unit_data_system')
  if ext and ext.is_resimulating then return func(t,charge,slot,template,unit,critical,...)end
  local previous=context;context={unit=unit,slot=slot,critical=critical==true,kind='immediate'}
  local result=pack(pcall(func,t,charge,slot,template,unit,critical,...));context=previous
  if not result[1]then error(result[2],0)end
  return unpack(result,2,result.n)
 end)
 observer:wrap(Overheat,'increase_over_time',function(func,dt,t,charge,slot,template,unit,...)
  if not active()or unit~=own()or not engine.heat_wants('over_time')then return func(dt,t,charge,slot,template,unit,...)end
  local ext=ScriptUnit.has_extension(unit,'unit_data_system')
  if ext and ext.is_resimulating then return func(dt,t,charge,slot,template,unit,...)end
  local previous=context;context={unit=unit,slot=slot,critical=false,kind='over_time'}
  local result=pack(pcall(func,dt,t,charge,slot,template,unit,...));context=previous
  if not result[1]then error(result[2],0)end
  return unpack(result,2,result.n)
 end)
 observer:wrap(Shared,'add_immediate',function(func,charge,use_charge,amount,current,prevent,template,slot,...)
  if not context or context.kind~='immediate'or slot~=context.slot then return func(charge,use_charge,amount,current,prevent,template,slot,...)end
  local result=pack(func(charge,use_charge,amount,current,prevent,template,slot,...))
  local c=context
  if c and slot==c.slot then
   local ok,err=pcall(function()
    local shot=engine.heat_inputs(c.kind,c.critical)and engine.snapshot(c.unit,false,nil,nil,nil,'heat')or nil
    engine.heat_event(c.kind,c.critical,shot,result[1],function(factor)
     -- Pure native cap/charge mapping; remove only this blessing's multiplier.
     return func(charge,use_charge,amount/factor,current,prevent,template,slot)
    end)
   end)
   if not ok and not reported then reported=true;mod:error('Attribution heat: %s',tostring(err))end
  end
  return unpack(result,1,result.n)
 end)
 observer:wrap(Shared,'increase_over_time',function(func,dt,charge,amount,full_amount,duration,current,...)
  if not context or context.kind~='over_time'then return func(dt,charge,amount,full_amount,duration,current,...)end
  local result=pack(func(dt,charge,amount,full_amount,duration,current,...));local c=context
  local ok,err=pcall(function()
   local shot=engine.snapshot(c.unit,false,nil,nil,nil,'heat')
   engine.heat_event(c.kind,false,shot,result[1],function(factor)
    return func(dt,charge,amount/factor,full_amount/factor,duration,current)
   end)
  end)
  if not ok and not reported then reported=true;mod:error('Attribution heat: %s',tostring(err))end
  return unpack(result,1,result.n)
 end)
end
