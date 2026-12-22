-- Pure Lua: no game globals. All game-specific observations go through adapters.
local Records = {}
Records.__index = Records
Records.schema = 1
local mod = get_mod and get_mod("information_overload")
-- each part is run once per mod and kept
local function load(name)
    local path="InformationOverload/scripts/mods/InformationOverload/"..name
    if not (mod and mod.io_dofile) then return dofile(path..".lua") end
    local c=mod.io_records_parts
    if not c then c={};mod.io_records_parts=c end
    local v=c[path]
    if v==nil then v=mod:io_dofile(path);c[path]=v end
    return v
end
local Core=load("records_core")
Records.class_labels=load("class_names")
function Records.class_name(id) return Records.class_labels[id] or "Unknown Class" end
local copy,deep_copy,checkpoint_copy,key,fresh_row,Private=Core.copy,Core.deep_copy,Core.checkpoint_copy,Core.key,Core.fresh_row,Core.Private
-- whether a match may hold a record or best: Imported Matches Count For Records decides for one imported from Power DI
Records.ranked=load("imported_records").ranked
Records.rows_for,Records.best,Records.mission_row,Records.enemy_of=Core.rows_for,Core.best,Core.mission_row,Core.enemy_of
Records.credit,Records.credit_run,Records.source_copy,Records.run_kind,Records.adopt_update_keys=Core.credit,Core.credit_run,Core.source_copy,Core.run_kind,Core.adopt_update_keys

function Records.new(saved)
    assert(not saved or saved.schema == Records.schema, "Unsupported records schema; preserve the saved data.")
    local tracker=setmetatable({ data = saved or {schema = Records.schema, rows = {}}, pending = {}, queue = {}, next_id = 0,
        current = {head_melee = 0, head_ranged = 0, head_combined = 0, dodges = 0, kills = 0, blo = 0}, dirty = false }, Records)
    return tracker
end

function Records:is_class_grenade(c)
    return c.grenade==true or (type(c.weapon)=="string" and c.weapon:find("grenade",1,true)~=nil)
end

local survival_events = {
    knocked_down = {current = "undowned_current", best = "undowned_wins"},
    dog_pounced = {current = "unpounced_current", best = "unpounced_wins"},
    trapper_netted = {current = "unnetted_current", best = "unnetted_wins"},
    mutant_charged = {current = "uncharged_current", best = "uncharged_wins"},
}

load("records_presentation")(Records)
load("records_blo")(Records,copy,deep_copy,key)
load("records_incidents")(Records,deep_copy,key,survival_events)
load("records_bosses")(Records,Private)
load("records_progress")(Records,Private)
load("records_attacks")(Records,copy,key,Private)
load("records_missions")(Records,copy,deep_copy,checkpoint_copy,key,fresh_row,survival_events)

return Records
