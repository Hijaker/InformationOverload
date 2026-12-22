-- Integrated attribution: the engine owns reductions; the normal collector owns reports and frames.
return function(mod,api)
 local base="InformationOverload/scripts/mods/InformationOverload/"
 local bridge={}
 local hooks=mod:io_dofile(base.."attribution_hook_bridge")(mod,function()return bridge.stage1_enabled()end)
 local Settings=mod:io_dofile(base.."attribution_settings")
 local function saved(key)return mod:get(key)end
 -- the engine asks by part: talents, melee or ranged
 function bridge:get(part)return Settings.part(saved,part)end
 -- off for a class left out under Customise, read from the local player's profile
 local function own_class()
  local players=Managers.player
  local player=players and players.local_player_safe and players:local_player_safe(1)
  local profile=player and player:profile();local a=profile and profile.archetype
  if type(a)=="table" then a=a.name end
  if type(a)=="string"and a~=""then return a end
 end
 local function enabled()
  if not api.enabled()or not Settings.any(saved)then return false end
  local class=own_class();return class~=nil and Settings.class(saved,class)
 end
 -- every wrapped game call asks this, so the answer is worked out once a frame
 local cached,cached_at
 local function frame()
  local time=Managers.time
  if time and time.has_timer and time:has_timer("main")then return time:time("main")end
 end
 -- a fault here is told once and reads as off, so the game's own function still runs
 local told
 local function off(err)
  if not told then told=true;mod:error("Attribution on/off check: %s",tostring(err))end
  return false
 end
 function bridge.stage1_enabled()
  local timed,t=pcall(frame)
  if not timed then return off(t)end
  if t~=nil and t==cached_at then return cached end
  local ok,on=pcall(enabled)
  cached,cached_at=ok and on or not ok and off(on),t
  return cached
 end
 function bridge:error(...)return mod:error(...)end
 function bridge:wrap(class,method,fn)return hooks.add(class,method,fn,false)end
 function bridge:after(class,method,fn)return hooks.add(class,method,fn,true)end
 local function load(name)return mod:io_dofile(base.."attribution_"..name)end
 local discovery=load("discovery")(mod:io_dofile(base.."operative_loadout"))
 local probe=load("capture")(bridge,api,discovery)
 local runtime=load("runtime")(mod,bridge,api,bridge)
 probe.generic=runtime
 -- Shared captures owned by the collectors (BLO chance, PBB reserve delta) forward here; attribution adds no second hook.
 mod.io_attribution_lucky=function(action)runtime.lucky_check(action)end
 mod.io_attribution_ammo_returned=function(unit,amount)runtime.ammo_returned(unit,amount)end
 mod.io_attribution_ability=function(name)runtime.ability_used(name)end
 local adapter=load("hooks")(bridge,probe)
 local update=adapter.update
 adapter.update=function(...)runtime.enable(probe.enabled());return update(...)end
 adapter.collector_mod=hooks.proxy()
 adapter.stop=runtime.stop
 adapter.flush=runtime.flush
 adapter.install=hooks.install_remaining
 return adapter
end
