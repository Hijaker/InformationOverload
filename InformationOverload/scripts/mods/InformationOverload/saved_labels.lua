-- Information Overload: the placeholder labels a save holds where the game could not name a thing, read in one place.
local mod=get_mod("information_overload")
local L={}
-- what operative_loadout.lua and weapon_names.lua write, and older captures wrote; read in any case, as older saves spell them otherwise
local PLACEHOLDER={["unavailable"]=true,["unknown blessing"]=true,["unknown perk"]=true,["unknown weapon"]=true}
-- a linear trim, as the lazy pattern backtracks over every character of a long perk line
local function trim(s)return s:match("^%s*(.*%S)")or ""end
-- the longest placeholder, so longer text is never lowered to check
local LONGEST=16
function L.placeholder(s)if type(s)~="string"then return false end;s=trim(s);return #s<=LONGEST and PLACEHOLDER[s:lower()]==true end
-- "None", an empty slot, is a real answer, not a placeholder
function L.none(s)return type(s)=="string"and trim(s):lower()=="none"end
function L.known(s)if type(s)~="string"then return false end;s=trim(s);return s~=""and(#s>LONGEST or not PLACEHOLDER[s:lower()])end
-- a weapon's name, or nil where the game does not know the id
function L.weapon(id)
 local f=mod.io_weapon_name;if id==nil or type(f)~="function"then return nil end
 local ok,name=pcall(f,id);if ok and L.known(name)then return name end
end
return L
