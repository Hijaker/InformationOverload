-- One opportunity per actual wind-slash effect, including slashes that miss.
return function(observer,engine,own,active,mod)
 local Buff=require('scripts/extension_systems/buff/buffs/buff')
 local names={forcesword_wind_slash_weapon_special_effect_low=true,forcesword_wind_slash_weapon_special_effect_middle=true,forcesword_wind_slash_weapon_special_effect_high=true}
 local seen=setmetatable({},{__mode='k'});local reported=false
 local function pack(...)return {n=select('#',...),...}end
 local function report(err)if not reported then reported=true;mod:error('Attribution wind slash: %s',tostring(err))end end
 local function eligible(context,template)
  if not template or not names[template.name]or not active()or not engine.wind_wants()or not context or context.unit~=own()then return false end
  local unit_data=ScriptUnit.has_extension(own(),'unit_data_system')
  return not(unit_data and unit_data.is_resimulating)
 end
 -- the slot comes with the game's other arguments, so only the buff's own context holds it
 local function count(buff,guaranteed)
  if (buff._template_context or {}).item_slot_name=='slot_primary'then engine.wind_result(guaranteed,(buff._template_data or {}).is_critical_strike)end
 end
 observer:wrap(Buff,'init',function(func,buff,context,template,...)
  local ok,go=pcall(eligible,context,template);if not ok then report(go)end
  if not ok or not go then return func(buff,context,template,...)end
  local read,guaranteed=pcall(function()return context.buff_extension:has_keyword('guaranteed_wind_slash_critical_strike')end)
  if not read then report(guaranteed);guaranteed=nil end
  local result=pack(func(buff,context,template,...))
  if not seen[buff]then seen[buff]=true;local done,err=pcall(count,buff,guaranteed);if not done then report(err)end end
  return unpack(result,1,result.n)
 end)
end
