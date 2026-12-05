-- One opportunity per actual wind-slash effect, including slashes that miss.
return function(observer,engine,own,active,mod)
 local Buff=require('scripts/extension_systems/buff/buffs/buff')
 local names={forcesword_wind_slash_weapon_special_effect_low=true,forcesword_wind_slash_weapon_special_effect_middle=true,forcesword_wind_slash_weapon_special_effect_high=true}
 local seen=setmetatable({},{__mode='k'});local reported=false
 local function pack(...)return {n=select('#',...),...}end
 observer:wrap(Buff,'init',function(func,buff,context,template,...)
  if not template or not names[template.name]or not active()or not engine.wind_wants()or not context or context.unit~=own()or context.item_slot_name~='slot_primary'then return func(buff,context,template,...)end
  local unit_data=ScriptUnit.has_extension(own(),'unit_data_system')
  if unit_data and unit_data.is_resimulating then return func(buff,context,template,...)end
  local ok,guaranteed=pcall(function()return context.buff_extension:has_keyword('guaranteed_wind_slash_critical_strike')end)
  if not ok then if not reported then reported=true;mod:error('Attribution wind slash: %s',tostring(guaranteed))end;guaranteed=nil end
  local result=pack(func(buff,context,template,...))
  if not seen[buff]then seen[buff]=true;engine.wind_result(guaranteed,(buff._template_data or {}).is_critical_strike)end
  return unpack(result,1,result.n)
 end)
end
