local B={}
B.captains={renegade_captain=true,cultist_captain=true}
B.monsters={chaos_spawn=true,chaos_beast_of_nurgle=true,chaos_plague_ogryn=true}
-- a breed the mod counts as a boss: flagged by the game, a monster or a captain
function B.is_boss(breed)local tags=breed and breed.tags;return breed~=nil and (breed.is_boss or tags~=nil and (tags.monster or tags.captain))and true or false end
-- the Hexbound daemonhost is split by how it ended: a "default" killing profile is the ritual stopped
B.hexbound_labels={hexbound_ritual="Hexbound Daemonhost - Ritual stopped",hexbound_daemonhost="Hexbound Daemonhost - Defeated"}
function B.hexbound(breed_name,profile_name)
 if breed_name~="chaos_mutator_daemonhost"then return end
 local id=profile_name=="default"and "hexbound_ritual"or "hexbound_daemonhost";return id,B.hexbound_labels[id]
end
local function weakened_monster(unit,breed,extension)
 if breed.ignore_weakened_boss_name then return false end
 local boss=extension(unit,"boss_system")
 if boss and type(boss.is_weakened)=="function" and boss:is_weakened()==true then return true end

 local state=Managers and Managers.state
 local game_mode_manager=state and state.game_mode
 local game_mode=game_mode_manager and game_mode_manager:game_mode()
 local havoc=game_mode and game_mode:extension("havoc")
 local difficulty=state and state.difficulty
 if not havoc or not difficulty then return false end

 local modifier=havoc:get_modifier_value("modify_monster_health")
 local health=extension(unit,"health_system")
 local max_health=health and health:max_health()
 if type(modifier)~="number" or type(max_health)~="number" or max_health<=0 then return false end

 -- The base boss flag omits the Havoc HP bonus. Use the HUD's Havoc baseline.
 local base_health=difficulty:get_minion_max_health(breed.name)
 if type(base_health)~="number" or base_health<=0 then return false end
 return math.floor(max_health)<math.floor(base_health*(1+modifier)+0.000001)
end
function B.captain_weapon(slots,wielded)
 local hammer=slots and slots.slot_powermaul~=nil
 local sword=slots and slots.slot_power_sword~=nil
 if hammer and not sword then return "hammer_captain","Hammer-captain" end
 if sword and not hammer then return "sword_captain","Sword-captain" end
 if wielded=="slot_powermaul" then return "hammer_captain","Hammer-captain" end
 if wielded=="slot_power_sword" then return "sword_captain","Sword-captain" end
end
-- a captain can carry both melee weapons or none, and holds a gun or nothing when it dies: the last weapon read stays with it, and one never read is a plain Captain
local CAPTAIN_LABELS={hammer_captain="Hammer-captain",sword_captain="Sword-captain"}
local captain_seen,captain_loadout=setmetatable({},{__mode="k"}),setmetatable({},{__mode="kv"})
function B.identify(unit,breed,extension,profile_name)
 if not breed then return end
 local id=breed.name
 if B.captains[id] then
  local loadout=extension(unit,"visual_loadout_system")
  local slots=loadout and type(loadout.inventory_slots)=="function" and loadout:inventory_slots()
  local wielded=loadout and type(loadout.wielded_slot_name)=="function" and loadout:wielded_slot_name()
  local weapon=B.captain_weapon(slots,wielded)
  local seen=unit and captain_seen[unit]
  -- a handle is reused: what was read counts only for the same loadout, or once the loadout is gone
  if weapon then if unit and loadout then captain_seen[unit]=weapon;captain_loadout[unit]=loadout end elseif seen and (not loadout or captain_loadout[unit]==loadout)then weapon=seen end
  if weapon then return weapon,CAPTAIN_LABELS[weapon]end
  return "captain","Captain"
 end
 -- boss records pass the killing profile (false for none) to split the daemonhost; nil keeps the breed id
 if profile_name~=nil then local hex,hex_label=B.hexbound(id,profile_name);if hex then return hex,hex_label,false end end
 -- every monster the game spawns weakened, the Ogryn Houndmaster among them, as the boss bar names it
 local weakened=(B.monsters[id] or breed.tags and breed.tags.monster) and weakened_monster(unit,breed,extension) or false
 return id,nil,weakened
end
return B
