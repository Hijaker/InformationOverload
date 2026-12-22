-- damage the game sends with no one behind it, live and imported alike: fire and gas an enemy left, gone or not, and the Spillway
-- Prophet's own attacks and a Trapper's net, named for the enemy they come from
local H={}
H.unowned={grenadier_liquid_fire_burning="fire",renegade_flamer_liquid_fire_burning="fire",cultist_flamer_liquid_fire_burning="fire",liquid_area_fire_burning="fire",
 burning="fire",horde_flame_impact="fire",flamer_implosion="fire",cultist_grenadier_gas="gas",toxic_gas="gas",toxic_gas_mutator="gas",
 toxin_variant_3="renegade_wizard",renegade_wizard_z_catapult="renegade_wizard",netted_tick="renegade_netgunner",
 spillway_wizard_dance_floor_burn="renegade_wizard",spillway_wizard_shockwave_wall_slam="renegade_wizard",
 expeditions_lightning_strike_explosion="lightning",expeditions_lightning_strike_explosion_close="lightning"}
-- a hazard a patch adds is told by its name, so a new fire or gas pool is Fire or Toxic Gas and not Unknown Cause; a barrel's or a
-- Poxburster's blast and a Psyker's warpfire are never one
local function has(name,word)return name:find(word,1,true)~=nil end
function H.source(name)
 if type(name)~="string"then return nil end
 local listed=H.unowned[name];if listed then return listed end
 if has(name,"barrel")or has(name,"explosion")or has(name,"warpfire")then return nil end
 if has(name,"fire")or has(name,"burning")or has(name,"flame")or has(name,"promethium")then return "fire"end
 if has(name,"gas")or has(name,"toxic")then return "gas"end
end
return H
