local E={}
local aliases={['Rinda Karnak']='Melee-Twin',['Rodin Karnak']='Ranged-Twin'}
local function display(label,id)
 if id=='renegade_wizard' then return 'Rodin Karnak, Prophet of Decay' end
 if id=='renegade_twin_captain' then return 'Ranged-Twin' end
 if id=='renegade_twin_captain_two' then return 'Melee-Twin' end
 if id and id:find('daemonhost',1,true) or label:find('Daemonhost',1,true) then return 'Daemonhost' end
 if label:find('Prophet of Decay',1,true) then return 'Rodin Karnak, Prophet of Decay' end
 return aliases[label] or label
end
local NO_TAGS={}
-- the one grouping of a breed every page shares
function E.is_boss(b)local tags=b.tags or NO_TAGS;return (b.is_boss or tags.monster or tags.captain)and true or false end
function E.group(b)local tags=b.tags or NO_TAGS;return E.is_boss(b)and "boss"or tags.special and "special"or tags.elite and "elite"or "normal"end
local cache,groups,own,ids
local function localize(key)
    if type(key)~="string" then return end
    local label=Localize(key)
    if type(label)=="string" and label~=key and label~="" and not label:find("<unlocalized",1,true) then return label end
end
function E.catalog()
    if cache then return cache end
    local ok,breeds=pcall(require,"scripts/settings/breed/breeds")
    local result={};local named,keys={},{};own,ids={},{};for id,b in pairs(ok and breeds or {}) do if b.breed_type=="minion" then
        local label=localize(b.display_name)
        if label and named[label]~="boss" then named[label]=E.group(b) end
        if label then own[id]=label;if keys[label]and keys[label]~=b.display_name then ids[label]=false elseif ids[label]==nil or ids[label]and id<ids[label]then ids[label]=id end;keys[label]=keys[label]or b.display_name end
        if label then result[id]={id=id,label=display(label,id),horde_type=b.ranged and "ranged" or "melee",group=E.group(b)} end
    end end
    result.renegade_captain=nil;result.cultist_captain=nil
    result.hammer_captain={id="hammer_captain",label="Hammer-captain",group="boss"}
    result.sword_captain={id="sword_captain",label="Sword-captain",group="boss"}
    result.captain={id="captain",label="Captain",group="boss"}
    for _,id in ipairs({"hammer_captain","sword_captain","captain"}) do own[id]=result[id].label;ids[own[id]]=id end
    for _,e in pairs(result) do named[e.label]=e.group end
    cache=result;groups=named;return result
end
-- a saved name's group, whether saved as the catalogue calls the enemy or as the game does
function E.groups()E.catalog();return groups end
-- saved labels as shown: a few were saved before labels took Title Case
local SHOWN={["Hammer-captain"]="Hammer-Captain",["Sword-captain"]="Sword-Captain",["Unknown enemy"]="Unknown Enemy",["Unknown cause"]="Unknown Cause",["Trapper net"]="Trapper Net"}
function E.label(label)return SHOWN[label]or label end
-- a saved enemy's name as it stands now, in the game's language; the saved one for an id the catalogue lacks, as hazards are
function E.current(id,label)local entry=id~=nil and E.catalog()[id];return E.label(entry and entry.label or label)end
-- records keep an enemy by the game's own name for it: that name now, in the game's language, or the saved one where no id was kept
function E.now(id,name)if id==nil then return name end;E.catalog();return own[id]or name end
-- the id behind a name the game has just given, or nil for several enemies' names joined and for a name this language gives two enemies
function E.id(name)E.catalog();return ids[name]or nil end
function E.name(value)
    local entry=E.catalog()[value];if entry then return entry.label end
    if type(value)=="string" and value:find("loc_",1,true)==1 then return localize(value) or "Unknown enemy" end
    return type(value)=="string" and not value:find("_",1,true) and display(value) or "Unknown enemy"
end
return E
