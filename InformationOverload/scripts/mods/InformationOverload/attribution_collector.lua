-- Integrated attribution: rules own reductions; the normal collector owns reports and frames.
return function(mod,api)
 local base="InformationOverload/scripts/mods/InformationOverload/"
 local hooks=mod:io_dofile(base.."attribution_hook_bridge")(mod)
 local disabled={report_diagnostics=true,broad_buff_discovery=true,target_debuff_trace=true,targeted_toxin_trace=true}
 local bridge={}
 local Settings=mod:io_dofile(base.."attribution_settings")
 local function saved(key)return mod:get(key)end
 function bridge:get(key)if disabled[key]then return false end;return Settings.option(saved,key)end
 function bridge.class_on(class)return Settings.class(saved,class)end
 -- off for a class left out under Customise, read from the local player's profile
 local function own_class()
  local players=Managers.player
  local player=players and players.local_player_safe and players:local_player_safe(1)
  local profile=player and player:profile();local a=profile and profile.archetype
  if type(a)=="table" then a=a.name end
  if type(a)=="string"and a~=""then return a end
 end
 function bridge.stage1_enabled()
  if not api.enabled()or not Settings.any(saved)then return false end
  local class=own_class();return class~=nil and Settings.class(saved,class)
 end
 function bridge:error(...)return mod:error(...)end
 function bridge:wrap(class,method,fn)return hooks.add(class,method,fn,false)end
 function bridge:after(class,method,fn)return hooks.add(class,method,fn,true)end
 local function load(name)return mod:io_dofile(base.."attribution_"..name)end
 local modules={}
 for _,group in ipairs({"talents","blessings"})do for _,direction in ipairs({"out","in"})do
  local key=group.."_"..direction;modules[#modules+1]={key=key,group=group,rules=load(key)}
 end end
 local rules=load("rules")(bridge,modules)
 local discovery=load("discovery")(mod:io_dofile(base.."operative_loadout"),{})
 local probe=load("capture")(bridge,api,discovery,load("target_debuffs"),rules)
 local runtime=load("runtime")(mod,bridge,api,bridge,modules)
 probe.generic=runtime
 -- Shared captures owned by the collectors (BLO chance, PBB reserve delta) forward here; attribution adds no second hook.
 mod.io_attribution_lucky=function(action)runtime.lucky_check(action)end
 mod.io_attribution_ammo_returned=function(unit,amount)runtime.ammo_returned(unit,amount)end
 local adapter=load("hooks")(bridge,probe)
 local update=adapter.update
 adapter.update=function(...)runtime.enable(probe.enabled());return update(...)end
 adapter.collector_mod=hooks.proxy()
 adapter.stop=runtime.stop
 adapter.install=hooks.install_remaining
 return adapter
end
