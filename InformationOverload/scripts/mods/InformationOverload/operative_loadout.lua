-- Store display-only profile snapshots; never retain live item/profile objects.
local L={}
local CAPTURE_SLOTS={{'melee','slot_primary'},{'ranged','slot_secondary'},
 {'curio_1','slot_attachment_1'},{'curio_2','slot_attachment_2'},{'curio_3','slot_attachment_3'}}
-- without one of these files names go unknown, and the rest of I/O loads
local function game(path)local ok,v=pcall(require,path);return ok and type(v)=="table"and v or {}end
local Items=game("scripts/utilities/items")
local Master=game("scripts/backend/master_items")
local told
-- a name the game's own functions fail to give is no name, told once: it costs no hit its damage
local function named(fn,...)
 local ok,v=pcall(fn,...);if ok then return v end
 if not told then told=true;local mod=get_mod and get_mod("information_overload");if mod and mod.error then mod:error("I/O loadouts: %s",tostring(v))end end
end
local function master_items()
 local backend=Managers and Managers.backend
 if not backend or not backend.interfaces or not backend.interfaces.master_data then return end
 return named(Master.get_cached)
end
local Parser=game("scripts/ui/views/talent_builder_view/utilities/talent_layout_parser")
local function valid(s) return type(s)=="string" and s~="" and not s:find("<unlocalized",1,true) end
-- a description keeps the game's colour codes for the Build page; one that is only codes is no text
local function shown(s) return valid(s) and valid((s:gsub("{#[^}]*}",""))) and s or nil end
local function item_name(item)
    if type(item)~="table" then return end
    local label=named(Items.display_name,item);return valid(label)and label or nil
end
local function blessings(item,curio)
    if type(item)~="table" or type(item.traits)~="table" then return end
    local definitions=master_items()
    local names={}
    for _,trait in ipairs(item.traits) do
        local definition=definitions and definitions[trait.id]
        local label=item_name(definition) or "Unknown Blessing"
        if curio and definition and type(trait.rarity)=="number" then
            local description=shown(named(Items.trait_description,definition,trait.rarity,trait.value or 0))
            if description then label=description end
        end
        local tier=not curio and tonumber(trait.rarity)
        names[#names+1]=label..(tier and " "..(({"I","II","III","IV"})[tier] or tostring(tier)) or "")
    end
    return #names>0 and table.concat(names,", ") or "None"
end
local function perks(item,shorten)
    if type(item)~="table" or type(item.perks)~="table" then return end
    local result={};local definitions=master_items()
    for _,perk in ipairs(item.perks) do
        local definition=definitions and definitions[perk.id]
        -- a perk is known by its rarity alone; the game gives it no value of its own
        if definition and type(perk.rarity)=="number"then
            local label=shown(named(Items.trait_description,definition,perk.rarity,perk.value))
            if label then
                if shorten then
                    local lower=label:lower()
                    for _,armor in ipairs({"Flak","Carapace","Unyielding","Maniac","Infested","Unarmoured"}) do
                        if lower:find(armor:lower(),1,true) then label=armor;break end
                    end
                end
                result[#result+1]=label
            elseif not shorten then
                result[#result+1]="Unknown Perk"
            end
        elseif not shorten then
            result[#result+1]="Unknown Perk"
        end
    end
    return #result>0 and table.concat(result," / ") or "None"
end
function L.weapon_names(profile)
 local slots=profile.loadout or {};return {melee=item_name(slots.slot_primary),ranged=item_name(slots.slot_secondary)}
end
-- Cheap detached input key; title/description formatting remains in capture().
-- Metadata still loading deliberately produces no key, so the caller retries.
function L.input_key(profile)
 if not master_items()then return end
 local fields={}
 local function add(v)
  local kind=type(v);local text=(kind=='string'or kind=='number'or kind=='boolean')and tostring(v)or ''
  fields[#fields+1]=kind..':'..#text..':'..text
 end
 local arch=profile.archetype
 add(type(arch)=='table'and arch.name or arch)
 if type(arch)=='table'then add(arch.talent_layout_file_path);add(arch.specialization_talent_layout_file_path)end
 local slots=profile.loadout or {}
 for _,slot in ipairs(CAPTURE_SLOTS)do
  local item=slots[slot[2]];add(type(item))
  if type(item)=='table'then
   for _,field in ipairs({'id','inventory_id','gear_id','name','display_name','item_type','weapon_template'})do add(item[field])end
   for _,field in ipairs({'weapon_family_display_name','weapon_pattern_display_name','weapon_mark_display_name'})do
    local part=item[field];add(type(part)=='table'and part.loc_id or part)
   end
   for _,group in ipairs({'traits','perks'})do
    local list=item[group]or {};add(#list)
    for _,entry in ipairs(list)do add(entry.id);add(entry.rarity);add(entry.value)end
   end
  end
 end
 for _,group in ipairs({'selected_nodes','talents'})do
  local values=profile[group]or {};local keys={};for key in pairs(values)do keys[#keys+1]=key end
  table.sort(keys,function(a,b)return tostring(a)<tostring(b)end);add(#keys)
  for _,key in ipairs(keys)do
   add(key);local v=values[key]
   if type(v)=='table'then add(v.tier);add(v.node_name);add(v.choice);add(v.target_slot)else add(v)end
  end
 end
 return table.concat(fields,'|')
end
-- what tells one melee weapon from another: its mark, its stats, its blessings and its perks
function L.melee_key(item)
 if type(item)~="table"then return end
 local out={tostring(item.name)}
 for _,group in ipairs({{"base_stats","name"},{"traits","id"},{"perks","id"}})do
  local list=type(item[group[1]])=="table"and item[group[1]]or {};local rows={}
  for _,e in ipairs(list)do rows[#rows+1]=tostring(e[group[2]])..":"..tostring(e.rarity)..":"..tostring(e.value)end
  table.sort(rows);out[#out+1]=group[1].."="..table.concat(rows,",")
 end
 return table.concat(out,"|")
end
-- each node kind's saved field, as the talent screen groups them: a small keystone is drawn and named as a keystone
local FIELD={tactical="blitz",ability="ability",aura="aura",keystone="keystone",keystone_small="keystone"}
-- an Act of Faith (ability_choice) fills the loadout slot the player set, as CharacterSheet reads target_slot: the talent's own, else the node's chosen choice's, else the node's
local SLOT_FIELD={slot_combat_ability="ability",slot_grenade_ability="blitz"}
local function choice_field(node,selection,value)
    local slot=type(value)=="table" and value.target_slot
    if not slot then
        local pick=type(selection)=="table" and type(node.choices)=="table" and node.choices[selection.choice]
        slot=type(pick)=="table" and pick.target_slot or node.target_slot
    end
    return SLOT_FIELD[slot] or "ability"
end
function L.capture(profile)
    local result={}
    local loadout=profile.loadout or {}
    for _,slot in ipairs(CAPTURE_SLOTS) do
        local key,item=slot[1],loadout[slot[2]]
        result[key]=item_name(item)
        local weapon=key=="melee" or key=="ranged"
        result[key.."_blessings"]=blessings(item,not weapon)
        result[key.."_perks"]=perks(item,weapon)
        if weapon then
            result[key.."_perk_details"]=perks(item)
            result[key.."_template"]=type(item)=="table"and item.weapon_template or nil
            -- each blessing as the game keeps it, so the Build page can give its text in the game's current words
            if type(item)=="table" and type(item.traits)=="table" then
                local traits={}
                for _,trait in ipairs(item.traits) do if type(trait.id)=="string" then traits[#traits+1]={id=trait.id,rarity=trait.rarity,value=trait.value} end end
                if #traits>0 then result[key.."_traits"]=traits end
            end
        end
    end
    local archetype=profile.archetype
    if type(archetype)~="table" then return result end
    if type(archetype.name)=="string" then result.archetype=archetype.name end
    if not Parser.archetype_layouts then return result end
    local definitions=archetype.talents or {};local selected=profile.selected_nodes or {};local choices, talents, captured={},{},{}
    do
        local layouts=Parser.archetype_layouts(archetype)
        for _,layout in ipairs(layouts or {}) do for _,node in ipairs(layout.nodes or {}) do
            -- since 7 December 2026 the game keeps a node as {tier=,choice=}, before that its points alone
            local selection=selected[node.widget_name]
            local points=type(selection)=="table" and selection.tier or selection
            local value=profile.talents and profile.talents[node.talent]
            local tier=type(value)=="table" and value.tier or value
            local chosen=type(points)=="number" and points>0 or type(value)=="table" and value.node_name==node.widget_name and type(tier)=="number" and tier>0
            local definition=definitions[node.talent]
            if chosen and definition then
                local field=node.type=="ability_choice" and choice_field(node,selection,value) or FIELD[node.type]
                local rank=type(points)=="number" and points>0 and points or tier
                local label=Parser.talent_title(definition,rank)
                if valid(label) then
                    talents[#talents+1]={name=label,id=node.talent,node=node.widget_name,rank=rank}
                    captured[node.talent]=true
                    if field then choices[field]=choices[field] or {};choices[field][label]=true end
                end
            end
        end end
    end
    -- Older profiles can still expose ability/aura definitions without tree nodes.
    for id,value in pairs(profile.talents or {}) do
        local tier=type(value)=="table" and value.tier or value;local definition=definitions[id]
        if type(tier)=="number" and tier>0 and definition then
            if not captured[id] then
                local label=Parser.talent_title(definition,tier)
                if valid(label) then talents[#talents+1]={name=label,id=id,rank=tier} end
            end
            local ability=definition.player_ability
            local field=type(value)=="table" and SLOT_FIELD[value.target_slot] or ability and (ability.ability_type=="grenade_ability" and "blitz" or ability.ability_type=="combat_ability" and "ability") or definition.coherency and "aura"
            if field and not choices[field] and definition.display_name then
                local label=type(definition.display_name)=="string"and Localize(definition.display_name)
                if valid(label) and label~=definition.display_name then result[field]=label end
            end
        end
    end
    for field,names in pairs(choices) do local list={};for name in pairs(names) do list[#list+1]=name end;table.sort(list);result[field]=table.concat(list,", ") end
    table.sort(talents,function(a,b)
        if a.name~=b.name then return a.name<b.name end
        if a.id~=b.id then return a.id<b.id end
        return (a.node or "")<(b.node or "")
    end)
    if #talents>0 then result.talents=talents end
    return result
end
-- a saved blessing's text as the game words it now, or nil while the game can't say
function L.trait_text(trait)
    if type(trait)~="table" or type(trait.rarity)~="number" then return end
    local definitions=master_items();local definition=definitions and definitions[trait.id]
    if not definition then return end
    local ok,text=pcall(Items.trait_description,definition,trait.rarity,trait.value or 0)
    return ok and shown(text) or nil
end
-- a match saved before blessing ids were kept has only "Wrath IV": the weapon's name gives its family, and that family's blessing of that name is the one
local NUMERAL={I=1,II=2,III=3,IV=4}
local weapon_templates,family_traits,Names=nil,{},nil
local function template_of(name)
    if not weapon_templates then
        local definitions=master_items();if not definitions then return end
        weapon_templates={}
        -- a player's weapon wins its name over any other item called the same
        for id,item in pairs(definitions) do
            if type(item)=="table" and type(item.weapon_template)=="string" and (item.item_type=="WEAPON_MELEE" or item.item_type=="WEAPON_RANGED") then
                local main=tostring(id):find("^content/items/weapons/player/")~=nil
                local label=item_name(item);if label and (main or not weapon_templates[label]) then weapon_templates[label]=item.weapon_template end
            end
        end
    end
    return weapon_templates[name]
end
L.template_of=template_of
local function traits_of(family)
    local found=family_traits[family];if found then return found end
    local definitions=master_items();if not definitions then return end
    found={};local prefix="content/items/traits/bespoke_"..family.."/"
    for id,item in pairs(definitions) do
        if type(id)=="string" and id:sub(1,#prefix)==prefix then local label=item_name(item);if label then found[label]=found[label] or id end end
    end
    family_traits[family]=found;return found
end
-- each saved blessing of a weapon slot as {id, rarity, value}, in the order its names are listed; one the game can't be matched to is left out
function L.blessing_refs(snapshot,slot)
    local saved=snapshot[slot.."_traits"]
    if type(saved)=="table" and #saved>0 then return saved end
    local refs,names={},{}
    Names=Names or get_mod("information_overload"):io_dofile("InformationOverload/scripts/mods/InformationOverload/attribution_blessing_names")
    for _,part in ipairs(Names(snapshot[slot.."_blessings"])) do if part~="None" then names[#names+1]=part end end
    if #names==0 or type(snapshot[slot])~="string" then return refs end
    local template=snapshot[slot.."_template"] or template_of(snapshot[slot])
    local family=type(template)=="string" and template:gsub("_m%d+$","") or nil
    local traits=family and traits_of(family)
    if not traits then return refs end
    for i,name in ipairs(names) do
        local label,numeral=name:match("^(.-)%s+([IV]+)$")
        local id=traits[label or name]
        if id then refs[i]={id=id,rarity=NUMERAL[numeral] or 4,value=1} end
    end
    return refs
end
return L

