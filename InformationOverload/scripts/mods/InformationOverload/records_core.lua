local Records = {}
local Private
do
    local path="InformationOverload/scripts/mods/InformationOverload/private_games"
    local mod=get_mod and get_mod("information_overload")
    if mod and mod.io_dofile then Private=mod:io_dofile(path) else Private=dofile(path..".lua") end
end

local function copy(t)
    local result = {}
    for k, v in pairs(t or {}) do result[k] = v end
    return result
end

local function deep_copy(value)
    if type(value)~="table" then return value end;local mt=getmetatable(value);if mt and mt.io_materialize then value=mt.io_materialize(value)end;
    local result={};for k,v in pairs(value) do result[k]=deep_copy(v) end;return result
end

local function checkpoint_copy(data)
 local out={};for k,v in pairs(data)do
  if k=="run_history"then local history={};for i,run in ipairs(v)do history[i]=run end;out[k]=history
  else out[k]=deep_copy(v)end
 end;return out
end

-- rows go by the mode a match counts in; real keeps the game's own mode, as a session does
local function key(c, aggregate, real)
    local mode = real and c.mode or Private.mode(c)
    local parts = {mode, c.patch, c.difficulty, c.class, c.character}
    if mode == Private.MODE then parts[#parts + 1] = c.mode end
    if not aggregate then
        parts[#parts + 1] = c.category
        parts[#parts + 1] = c.explosive and "explosive" or "non-explosive"
        parts[#parts + 1] = c.weapon
    end
    -- Length-prefix values to prevent delimiter collisions in names/IDs.
    for i, part in ipairs(parts) do part = tostring(part); parts[i] = #part .. ":" .. part end
    return table.concat(parts, "|")
end

-- a copy of a context for a row or record source: of the squad's builds it keeps your own, as the rest are the match's, in its file
local function source_copy(c)
    local s=copy(c);local L=s.operative_loadouts
    if type(L)=="table" then
        local me,name=s.character~=nil and tostring(s.character) or nil,s.character_name
        local mine,cut={},false;for k,v in pairs(L) do if k==me or k==name then mine[k]=v else cut=true end end
        if cut then s.operative_loadouts=next(mine) and mine or nil end
    end
    return s
end

-- how a match was played, as its saved run keeps it
local function run_kind(run)
    if run.run_kind then return run.run_kind end
    if run.interrupted then return "early_leave" end;if run.resumed then return "rejoined" end
    if run.full==false then return run.context and run.context.mode=="havoc" and "partial_unknown" or "late_join" end;return "full"
end

local function fresh_row(c, aggregate)
    return { context = source_copy(c), aggregate = aggregate, best = {}, blo_histogram = {}, blo_censored = {}, boss_attacks = 0 }
end

-- the aggregate row, then the weapon row, and their keys
function Records:rows_for(c)
    local rows,keys = {},{}
    for _, aggregate in ipairs({true, false}) do
        local k = key(c, aggregate)
        if not self.data.rows[k] then self.data.rows[k] = fresh_row(c, aggregate) end
        rows[#rows + 1] = self.data.rows[k];keys[#rows]=k;if self.mission then self.mission.recovery_rows=self.mission.recovery_rows or {};self.mission.recovery_rows[k]=true end
    end
    return rows,keys
end

-- a record a mission set, kept by its row's key so a checkpoint holds it as it is; the latest value per row and name
local credit_index=setmetatable({},{__mode="k"})
local function credit(m,list_name,k,field,id,value)
    local list=m[list_name] or {};m[list_name]=list
    local index=credit_index[list]
    if not index then index={};for i,u in ipairs(list)do index[tostring(u.key).."|"..tostring(u[field])]=i end;credit_index[list]=index end
    local at=index[k.."|"..tostring(id)]
    if at then list[at].value=value else list[#list+1]={key=k,[field]=id,value=value};index[k.."|"..tostring(id)]=#list end
end
Records.credit=credit
-- a checkpoint the released 1.1 and 1.2 builds wrote keeps those records as record_update_keys and enemy_update_keys
function Records.adopt_update_keys(m)
    if type(m)~="table"then return end
    for _,pair in ipairs({{"record_update_keys","record_updates","name"},{"enemy_update_keys","enemy_updates","enemy"}})do
        local kept=m[pair[1]];m[pair[1]]=nil
        for _,u in ipairs(type(kept)=="table"and kept or {})do if type(u)=="table"and type(u.key)=="string"and u[pair[3]]~=nil then credit(m,pair[2],u.key,pair[3],u[pair[3]],u.value)end end
    end
end
-- the run a mission saved as, on every record it set that still holds
function Records:credit_run(m,run_id)
    local rows=self.data.rows or {}
    for _,u in ipairs(m.enemy_updates or {})do local row=rows[u.key];local hit=row and row.enemy_hits and row.enemy_hits[u.enemy];if hit and hit.damage==u.value then hit.run_id=run_id end end
    for _,u in ipairs(m.record_updates or {})do local row=rows[u.key];if row and row.best and row.best[u.name]==u.value then row.best_runs=row.best_runs or {};row.best_runs[u.name]=run_id end end
end

-- the breed a record's enemy name belongs to, as the name changes with the game's language; a replay takes only what the match kept
local function enemy_of(self,c)
    if c.enemy_id~=nil or c.enemy==nil or not self.enemy_id or self.mission and self.mission.recalculating then return c.enemy_id end
    return self.enemy_id(c.enemy)
end

-- rows and keys are the context's own from rows_for, for a caller with several records of one context to set
function Records:best(c, name, value, rows, keys)
 if not rows then rows,keys=self:rows_for(c) end
 if self.mission then local m=self.mission;m.replay_best=m.replay_best or {};local id=keys[2].."|"..name.."|"..tostring(c.enemy);local old=m.replay_best[id];if not old or value>old.value then local source={};for _,field in ipairs({"mode","private_game","solo","patch","difficulty","class","character","character_name","category","weapon","explosive","enemy","grenade"})do source[field]=c[field]end;source.enemy_id=enemy_of(self,c);m.replay_best[id]={context=source,name=name,value=value}end end
    if self.mission then
        self.mission.record_values=self.mission.record_values or {}
        self.mission.record_values[name]=math.max(self.mission.record_values[name] or 0,value)
    end
    if name=="single_hit" and c.enemy then
        for i,row in ipairs(rows) do
            row.enemy_hits=row.enemy_hits or {}
            local old=row.enemy_hits[c.enemy]
            if not old or value>old.damage then row.enemy_hits[c.enemy]={damage=value,weapon=c.weapon,class=c.class,enemy_id=enemy_of(self,c)};if self.mission then credit(self.mission,"enemy_updates",keys[i],"enemy",c.enemy,value) end;self.dirty=true end
        end
    end
    local improved = false
    for i, row in ipairs(rows) do
        if value > (row.best[name] or 0) then
            row.best[name] = value
            row.best_runs=row.best_runs or {};row.best_runs[name]=nil
            if self.mission then credit(self.mission,"record_updates",keys[i],"name",name,value) end
            row.best_weapons = row.best_weapons or {}
            local s=source_copy(c);s.enemy_id=enemy_of(self,c);row.best_weapons[name] = s
            improved = true; self.dirty = true
        end
    end
    return improved
end

function Records:mission_row(c)
    local k = key(c, true)
    if not self.data.rows[k] then self.data.rows[k] = fresh_row(c, true) end
    if self.mission then self.mission.recovery_rows=self.mission.recovery_rows or {};self.mission.recovery_rows[k]=true end;return self.data.rows[k]
end

Records.copy=copy
Records.deep_copy=deep_copy
Records.checkpoint_copy=checkpoint_copy
Records.key=key
Records.fresh_row=fresh_row
Records.source_copy=source_copy
Records.enemy_of=enemy_of
Records.run_kind=run_kind
Records.Private=Private
return Records
