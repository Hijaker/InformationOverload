-- Talents & Blessings on Settings: the one reader of what talent and blessing attribution records.
-- Track is All (the default), Nothing or Customise; Customise picks Talents, Melee Blessings and Ranged Blessings,
-- and the classes recorded when you play them. Only the player's own build is ever read.
local A={TRACK="attribution_track"}
A.CLASSES={"veteran","zealot","psyker","ogryn","adamant","broker","cryptic","dauntless"}
A.PARTS={{"talents","Talents"},{"melee","Melee Blessings"},{"ranged","Ranged Blessings"}}
A.TRACKS={{"all","All"},{"nothing","Nothing"},{"custom","Customise"}}
function A.part_key(part)return "attribution_"..part end
function A.class_key(class)return "attribution_class_"..tostring(class)end
-- get(key) reads a saved option; a choice never saved reads as on
function A.track(get)local t=get(A.TRACK);return (t=="nothing"or t=="custom")and t or "all"end
local function pick(get,key)local t=A.track(get);if t=="all"then return true elseif t=="nothing"then return false end;return get(key)~=false end
function A.part(get,part)return pick(get,A.part_key(part))end
function A.class(get,class)return pick(get,A.class_key(class))end
function A.any(get)
 if A.track(get)=="nothing"then return false end
 local part=false;for _,p in ipairs(A.PARTS)do part=part or A.part(get,p[1])end
 local class=false;for _,c in ipairs(A.CLASSES)do class=class or A.class(get,c)end
 return part and class
end
return A
