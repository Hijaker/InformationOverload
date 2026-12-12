-- Mortis Trials: the island, the boon family and each boon a Trial gave, by the wave it came on
local T={WAVES=12}
local IGNORE={hordes_buff_damage_immunity_after_game_end=true}
local function localized(key)
 if type(key)~="string"or type(Localize)~="function"then return nil end
 local ok,s=pcall(Localize,key)
 if ok and type(s)=="string"and s~=""and s~=key and not s:find("<unlocalized",1,true)then s=s:gsub("{#[^}]*}",""):gsub("%s+"," "):gsub("^ ",""):gsub(" $","");if s~=""then return s end end
end
local function words(s)return (s:gsub("_"," "):gsub("(%a)([%w']*)",function(a,b)return a:upper()..b end))end
function T.boon_name(name)
 if type(name)~="string"or name==""then return "Unknown Boon"end
 return localized("loc_"..name.."_title")or words((name:gsub("^hordes_buff_","")))
end
function T.family_name(family)
 if type(family)~="string"or family==""then return nil end
 return localized("loc_hordes_family_"..family.."_title")or words(family)
end
function T.island_name(island)
 if type(island)~="string"or island==""then return nil end
 return words((island:gsub("^island_","")))
end
function T.wave_label(wave)wave=tonumber(wave);return wave and wave>0 and "Wave "..string.format("%d",wave)or "Before Wave 1"end
-- the match page's rows: how far the Trial went, where, and with which family
function T.info(trial,victory)
 if type(trial)~="table"then return {}end
 local rows={};local waves=tonumber(trial.waves)
 if victory then waves=math.max(waves or 0,T.WAVES)end
 if waves then rows[#rows+1]={"Waves Survived",string.format("%d",math.min(waves,T.WAVES)).." Of "..T.WAVES}end
 local island=T.island_name(trial.island);if island then rows[#rows+1]={"Island",island}end
 local family=T.family_name(trial.family);if family then rows[#rows+1]={"Boon Family",family}end
 return rows
end
function T.boons(trial)
 local out={};if type(trial)~="table"or type(trial.boons)~="table"then return out end
 for _,b in ipairs(trial.boons)do if type(b)=="table"then out[#out+1]={T.wave_label(b.wave),T.boon_name(b.name)}end end
 return out
end
-- a Trial picked up again keeps what it had, and gains what came since without doubling a boon the server sent again
function T.merge(into,from)
 if type(from)~="table"then return into end
 into.boons=type(into.boons)=="table"and into.boons or {}
 if into.family==nil then into.family=from.family end;if into.island==nil then into.island=from.island end
 if type(from.waves)=="number"and from.waves>(tonumber(into.waves)or 0)then into.waves=from.waves end
 local seen={};for _,b in ipairs(into.boons)do local k=tostring(b.wave).."|"..tostring(b.name);seen[k]=(seen[k]or 0)+1 end
 for _,b in ipairs(type(from.boons)=="table"and from.boons or {})do local k=tostring(b.wave).."|"..tostring(b.name)
  if (seen[k]or 0)>0 then seen[k]=seen[k]-1 else into.boons[#into.boons+1]={wave=b.wave,name=b.name}end end
 return into
end
function T.install(mod,api,invoke)
 local live={}
 local function surviving()
  local gm=Managers.state and Managers.state.game_mode;if not gm then return false end
  local ok,name=pcall(gm.game_mode_name,gm);return ok and name=="survival"
 end
 local function number(g,f)if g and type(g[f])=="function"then local ok,v=pcall(g[f],g);if ok and type(v)=="number"then return v end end end
 local function trial()
  local manager=Managers.state and Managers.state.mission;if not manager then return nil end
  if live.manager~=manager then live={manager=manager,trial={boons={}}}end
  local m=api.tracker().mission
  if m and type(m.context)=="table"and m.context.mode=="mortis"and m.trial~=live.trial then
   if type(m.trial)=="table"then live.trial=T.merge(m.trial,live.trial)else m.trial=live.trial end
  end
  return live.trial
 end
 local function progress(t)
  local gm=Managers.state and Managers.state.game_mode;local g=gm and gm._game_mode
  local current,done,total=number(g,"get_current_wave"),number(g,"get_waves_completed"),number(g,"get_total_waves_completed")
  local most=math.max(done or 0,total or 0);if most>(tonumber(t.waves)or 0)then t.waves=most end
  return current,done
 end
 local function lookup(list,id)local names=NetworkLookup and NetworkLookup[list];local name=names and names[id];return type(name)=="string"and name or nil end
-- the server sends the last wave completed with each boon, so one taken mid-wave keeps the wave it was earned on
 function T.boon(id,wave)
  local name=surviving()and lookup("buff_templates",id);if not name or IGNORE[name]then return end
  local t=trial();if not t then return end
  local current,done=progress(t);t.boons[#t.boons+1]={wave=tonumber(wave)or current and current>0 and current or done or 0,name=name}
 end
 function T.family(id)local name=surviving()and lookup("hordes_build_families",id);local t=name and trial();if t then t.family=name end end
 function T.island(id)local name=surviving()and lookup("hordes_island_names",id);local t=name and trial();if t then t.island=name end end
 function T.update()
  local m=api.tracker().mission;if not m or type(m.context)~="table"or m.context.mode~="mortis"or not surviving()then return end
  local t=trial();if t then progress(t)end
 end
 function T.ended(outcome)
  local m=api.tracker().mission;if not m or type(m.context)~="table"or m.context.mode~="mortis"then return end
  local t=surviving()and trial()or m.trial;if type(t)~="table"then return end
  if surviving()then progress(t)end
  if outcome=="won"then t.waves=math.max(tonumber(t.waves)or 0,T.WAVES)end
 end
 if not mod.hook_require then return end
 mod:hook_require("scripts/managers/mission_buffs/horde_mission_buffs_manager",function(M)
  if type(M)~="table"or M.io_trials==T then return end;M.io_trials=T
  if type(M.rpc_client_mission_buffs_buff_received)=="function"then mod:hook_safe(M,"rpc_client_mission_buffs_buff_received",function(_,_,id,wave)invoke(T.boon,id,wave)end)end
  if type(M.rpc_client_mission_buffs_family_received)=="function"then mod:hook_safe(M,"rpc_client_mission_buffs_family_received",function(_,_,id)invoke(T.family,id)end)end
 end)
 mod:hook_require("scripts/managers/game_mode/game_modes/game_mode_survival",function(G)
  if type(G)~="table"or G.io_trials==T then return end;G.io_trials=T
  if type(G.rpc_client_hordes_set_selected_island)=="function"then mod:hook_safe(G,"rpc_client_hordes_set_selected_island",function(_,_,id)invoke(T.island,id)end)end
 end)
end
return T
