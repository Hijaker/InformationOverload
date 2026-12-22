local P={}
-- rows are keyed as the records key them, or a launch would split every row
local row_key=(function()local path="InformationOverload/scripts/mods/InformationOverload/records_core";local mod=get_mod and get_mod("information_overload");if mod and mod.io_dofile then return mod:io_dofile(path)end;return dofile(path..".lua")end)().key
-- the patch a match goes under when the one it was played on is not known: shown under All Patches only, never as a patch to pick
P.UNKNOWN="unverified-patch"
function P.display(value)
 return type(value)=="string" and value:match("^(%d+%.%d+)") or "Unknown Patch"
end
-- a patch as a page names it: 1.10, or the whole 1.10.0 while the save holds another group of that patch, as a Yes to a hotfix made up to 1.1.3
function P.name(value)
 local d,mod=P.display(value),get_mod and get_mod("information_overload");local twins=mod and mod.io_patch_twins
 return twins and twins[d]and P.normalize(value)or d
end
-- notes which of the save's patches share their first two numbers
function P.tell_apart(patches)
 local mod=get_mod and get_mod("information_overload");if not mod then return end
 local seen,twins={},{};for _,p in ipairs(patches)do if P.normalize(p)then local d=P.display(p);if seen[d]then twins[d]=true end;seen[d]=true end end
 mod.io_patch_twins=twins
end
-- the same with its word: Patch 1.10, or Unknown Patch
function P.label(value)local d=P.name(value);return d=="Unknown Patch"and d or "Patch "..d end
-- whether patch a came before patch b: numbered patches in order, then any other after them in string order
function P.older(a,b)
 local x,y={tostring(a):match("^(%d+)%.(%d+)%.(%d+)$")},{tostring(b):match("^(%d+)%.(%d+)%.(%d+)$")}
 if #x==3 and #y==3 then for i=1,3 do if tonumber(x[i])~=tonumber(y[i])then return tonumber(x[i])<tonumber(y[i])end end;return false end
 if #x==3 or #y==3 then return #x==3 end;return tostring(a)<tostring(b)
end
function P.normalize(value)
    return type(value)=="string" and value:match("^(%d+%.%d+%.%d+)") or nil
end
-- the game version as it runs, read as loosely as it can be: 1.15 is 1.15.0 and v1.15.0 is 1.15.0, so a new way of writing it still
-- tells a new patch apart
function P.game_version(value)
    local strict=P.normalize(value);if strict or type(value)~="string" then return strict end
    local a,b,c=value:match("(%d+)%.(%d+)%.?(%d*)");if not a then return nil end
    return a.."."..b.."."..(c~=""and c or "0")
end
-- Merge persistent rows, not just their labels. Historical maxima retain
-- the matching weapon/run provenance; counters are summed only when additive.
local function add(a,b)
    for k,v in pairs(b or {}) do
        if type(v)=="table" then a[k]=a[k] or {};add(a[k],v)
        elseif type(v)=="number" then a[k]=k=="best" and math.max(a[k] or 0,v) or (a[k] or 0)+v
        elseif a[k]==nil then a[k]=v end
    end
end
local function maxima(a,b,sources_a,sources_b,runs_a,runs_b)
    for k,v in pairs(b or {}) do
        if v>(a[k] or -math.huge) then
            a[k]=v
            if sources_a then sources_a[k]=sources_b and sources_b[k] or nil end
            if runs_a then runs_a[k]=runs_b and runs_b[k] or nil end
        end
    end
end
local function merge_row(a,b,newer)
    a.best=a.best or {};a.best_weapons=a.best_weapons or {};a.best_runs=a.best_runs or {}
    maxima(a.best,b.best,a.best_weapons,b.best_weapons,a.best_runs,b.best_runs)
    for _,field in ipairs({"blo_histogram","blo_censored","combat_totals"}) do a[field]=a[field] or {};add(a[field],b[field]) end
    a.boss_attacks=(a.boss_attacks or 0)+(b.boss_attacks or 0)
    a.enemy_hits=a.enemy_hits or {}
    for enemy,hit in pairs(b.enemy_hits or {}) do if not a.enemy_hits[enemy] or hit.damage>a.enemy_hits[enemy].damage then a.enemy_hits[enemy]=hit end end
    a.armour_best=a.armour_best or {}
    for armor,bucket in pairs(b.armour_best or {}) do
        local target=a.armour_best[armor]
        if not target then a.armour_best[armor]=bucket
        else target.best=target.best or {};target.sources=target.sources or {};maxima(target.best,bucket.best,target.sources,bucket.sources) end
    end
    for k,v in pairs(b) do
        if type(k)=="string" and k:match("_current$") then
            if newer or a[k]==nil then a[k]=v end
        elseif a[k]==nil then a[k]=v end
    end
end
function P.normalize_saved(data)
    if type(data)~="table" then return false end
    local changed=false
    local origins={};for _,run in ipairs(data.run_history or {}) do origins[run]=run.context.patch end
    local function walk(t)
        if type(t)~="table" then return end
        if t.patch then local p=P.normalize(t.patch);if p and p~=t.patch then t.patch=p;changed=true end end
        for _,v in pairs(t) do if type(v)=="table" then walk(v) end end
    end
    walk(data)
    local groups={}
    -- a row with no context, as the history replay once wrote, is dropped: nothing can read it
    for old_id,row in pairs(data.rows or {}) do if type(row)~="table"or type(row.context)~="table"then changed=true else
        local id=row_key(row.context,row.aggregate)
        local original=old_id:match("^[^|]*|%d+:([^|]*)|") or row.context.patch
        groups[id]=groups[id] or {};groups[id][#groups[id]+1]={row=row,original=original,old_id=old_id,win_current=row.win_current,loss_current=row.loss_current}
        if old_id~=id then changed=true end
    end end
    local rows={}
    -- the matches each split row's streaks are read from, keyed once each and only when a row is split
    local by_key
    local function counted(c)
        if not by_key then by_key={}
            for _,run in ipairs(data.run_history or {}) do
                if not run.data_only and not run.context.training_history_test and type(run.victory)=="boolean" then
                    local k=row_key(run.context,true);local list=by_key[k] or {};by_key[k]=list;list[#list+1]=run
                end
            end
        end
        return by_key[row_key(c,true)] or {}
    end
    for id,entries in pairs(groups) do
        local history,latest={},{}
        if #entries>1 then history=counted(entries[1].row.context);for i,run in ipairs(history) do latest[origins[run]]=run.id or i end end
        table.sort(entries,function(a,b)
            local aa,bb=latest[a.original] or 0,latest[b.original] or 0
            if aa~=bb then return aa<bb end
            return a.original<b.original
        end)
        local merged=entries[1].row
        for i=2,#entries do merge_row(merged,entries[i].row,true);changed=true end
        if #entries>1 and merged.aggregate and #history>0 then
            -- Recover win/loss ordering across the split. Seed only a uniform
            -- oldest segment; retain older recorded maxima when history is short.
            local first=origins[history[1]];local seed
            for _,entry in ipairs(entries) do if entry.original==first then seed=entry;break end end
            local wins,losses,all_wins,all_losses=0,0,true,true
            for _,run in ipairs(history) do if origins[run]==first then
                if run.victory then wins=wins+1;all_losses=false else losses=losses+1;all_wins=false end
            end end
            local win=all_wins and math.max(0,(seed and seed.win_current or 0)-wins) or 0
            local loss=all_losses and math.max(0,(seed and seed.loss_current or 0)-losses) or 0
            for _,run in ipairs(history) do
                win=run.victory and win+1 or 0;loss=not run.victory and loss+1 or 0
                merged.best.win_streak=math.max(merged.best.win_streak or 0,win)
                merged.best.loss_streak=math.max(merged.best.loss_streak or 0,loss)
            end
            merged.win_current,merged.loss_current=win,loss
        end
        rows[id]=merged
    end
    if changed then data.rows=rows end
    local function maps(t)
        if type(t)~="table" then return end
        local keys={};for k in pairs(t) do keys[#keys+1]=k end
        for _,k in ipairs(keys) do local n=P.normalize(k);if n and n~=k then
            if t[n] then add(t[n],t[k]) else t[n]=t[k] end
            t[k]=nil;changed=true
        end end
    end
    maps(data.blo_global)
    if data.blo_weapons then
        local keys={};for k in pairs(data.blo_weapons) do keys[#keys+1]=k end
        for _,k in ipairs(keys) do
            local stores=data.blo_weapons[k]
            for _,child in pairs(stores) do if P.normalize_saved(child) then changed=true end end
            local n=P.normalize(k)
            if n and n~=k then
                local target=data.blo_weapons[n]
                if not target then data.blo_weapons[n]=stores
                else
                    for weapon,child in pairs(stores) do
                        if not target[weapon] then target[weapon]=child
                        else
                            local existing=target[weapon]
                            existing.blo_global=existing.blo_global or {};add(existing.blo_global,child.blo_global or {})
                            existing.rows=existing.rows or {}
                            for id,row in pairs(child.rows or {}) do
                                if existing.rows[id] then merge_row(existing.rows[id],row,true) else existing.rows[id]=row end
                            end
                        end
                    end
                end
                data.blo_weapons[k]=nil;changed=true
            end
        end
    end
    return changed
end
local function clone(v) if type(v)~="table" then return v end;local t={};for k,x in pairs(v) do t[k]=clone(x) end;return t end
local DAMAGE={damage=true,single_hit=true,melee_cleave=true,explosive_hit=true,explosive_single_hit=true}
local CLASS_METRICS={blo=true,pbb_ammo_mission=true}
local function category(id)return DAMAGE[id] and "damage" or CLASS_METRICS[id] and "class" or (id:find("mission") or id:find("downs")) and "non_damage" or "streaks" end
-- each patch-keyed map and the category that carries it
local MAPS={{"mode_streaks","streaks"},{"running_tallies","tallies"},{"boss_tallies","tallies"},{"class_win_streaks","streaks"},{"class_mode_streaks","streaks"},
 {"class_boss_tallies","tallies"},{"maelstrom_streaks","streaks"},{"class_overview","class"},{"blo_global","class"},{"class_events","class"}}
-- a weapon's BLO records carry only their class metrics
local CLASS_ONLY={categories={class=true,damage=false,streaks=false,non_damage=false,tallies=false}}
-- a new patch's records start as a copy of the old one's: every row, keyed by row_key, and every patch-keyed map the new patch has none of yet;
-- a category set false in the policy is left behind, its streaks' current runs at 0
function P.carry(data,old,new,policy)
 local cats=policy and policy.categories or {}
 local copies={}
 for _,row in pairs(data.rows or {}) do if type(row)=="table"and type(row.context)=="table"and row.context.patch==old then
  local r=clone(row);r.context.patch=new;r.best={};r.best_weapons={};r.best_runs={};r.armour_best={};r.enemy_hits={};r.combat_totals={};r.blo_histogram={};r.blo_censored={}
  for id,value in pairs(row.best or {}) do if cats[category(id)]~=false then
   r.best[id]=value;r.best_weapons[id]=clone(row.best_weapons and row.best_weapons[id] or row.context);r.best_weapons[id].patch=new;r.best_runs[id]=row.best_runs and row.best_runs[id]
  end end
  for id,value in pairs(row) do if type(id)=="string" and id:match("_current$") then r[id]=cats.streaks~=false and value or 0 end end
  if cats.damage~=false then
   for armor,bucket in pairs(row.armour_best or {}) do local a={best={},sources={}};for id,value in pairs(bucket.best or {}) do a.best[id]=value;a.sources[id]=clone(bucket.sources and bucket.sources[id] or row.context);a.sources[id].patch=new end;r.armour_best[armor]=a end
   r.enemy_hits=clone(row.enemy_hits or {})
  end
  copies[row_key(r.context,r.aggregate)]=r
 end end
 for id,row in pairs(copies) do if not data.rows[id] then data.rows[id]=row end end
 for _,m in ipairs(MAPS) do local map=data[m[1]];if cats[m[2]]~=false and map and map[old] and not map[new] then map[new]=clone(map[old]) end end
 if cats.class~=false and data.blo_weapons and data.blo_weapons[old] and not data.blo_weapons[new] then
  data.blo_weapons[new]={};for weapon,child in pairs(data.blo_weapons[old]) do local c=clone(child);P.carry(c,old,new,CLASS_ONLY);c.blo_global=c.blo_global or {};c.blo_global[new]=clone(c.blo_global[old]);data.blo_weapons[new][weapon]=c end
 end
 return true
end
-- what a Yes gives the new patch: a copy of every kind of record
function P.policy(old,new)return {old=old,new=new,categories={damage=true,streaks=true,class=true,non_damage=true,tallies=true},classes={},weapons={}}end
function P.bind(mod,previous)
    local state=mod.io_data_get("stats_patch_group_v1")or {}
    state.group=P.normalize(state.group);state.seen=P.normalize(state.seen)
    local pending,shown
    local function version() return P.game_version(APPLICATION_SETTINGS and APPLICATION_SETTINGS.game_version) end
    local function persist()
        mod.io_data_set("stats_patch_group_v1",state);if mod.io_storage then mod.io_storage:flush()end
    end
    local function current()
        local actual=version()
        if not actual then return state.group or P.UNKNOWN end
        if not state.group then
            state.group=P.normalize(previous) or actual
            state.seen=state.group
            persist()
        end
        -- a hotfix, the same patch with a new last number, goes in with its patch without asking
        if actual~=state.seen and state.seen and P.display(actual)==P.display(state.seen)then
            if not state.split_from and state.group and P.display(state.seen)~=P.display(state.group)and P.display(state.settled)~=P.display(state.seen) then state.split_from=state.seen end
            state.seen=actual;persist()
        end
        -- going back to an older version than the newest seen, as from a beta branch, is never a new patch: nothing is asked, matches go
        -- where they went, and the newest stays the one a return to it is measured from
        if state.seen and actual~=state.seen and P.older(actual,state.seen)then pending=nil;return state.group end
        if actual~=state.seen then pending=actual
            -- the moment a new patch was first seen, so a No can be changed later from the right match
            if not state.split_from and not (type(state.seen_at)=="table"and state.seen_at.version==actual)and os and os.date then state.seen_at={version=actual,at=os.date("%Y-%m-%d %H:%M:%S")};persist()end
        end
        return state.group
    end
    local function update(allowed)
        current()
        if not pending or shown or not allowed or not Managers.event then return end
        local actual=pending;shown=true
        -- an answer given another way first, by Split Patch Records in Settings, leaves this popup's answers doing nothing
        local function open()return get_mod("information_overload")==mod and pending==actual end
        local function choose(new_group)
            -- a No leaves the first version answered No as the one a later split starts its patch from; a Yes clears it
            if new_group then state.group=actual;state.split_from=nil
            else state.split_from=state.split_from or (state.seen and state.group and P.display(state.seen)~=P.display(state.group)and P.display(state.settled)~=P.display(state.seen) and state.seen)or actual end
            state.seen=actual;pending=nil;shown=false;persist()
        end
        -- after a mods reload the answers of a popup still up belong to the old load, so they do nothing
        Managers.event:trigger("event_show_ui_popup",{
            title_text_unlocalized="Information Overload: New Game Patch",
            description_text_unlocalized="Game version "..actual.." detected. Should this patch get its own records? They start from your current ones, and the old patch keeps its records as they are.",
            options={
                {text="No, Keep My Current Records",no_localization=true,close_on_pressed=true,callback=function() if not open()then return end;choose(false) end},
                {text="Yes, Give This Patch Its Own Records",no_localization=true,close_on_pressed=true,callback=function()
                    if not open()then return end
                    -- a copy that fails leaves the patch matches go under as it was and asks again next launch, and never reaches the game's popup
                    local policy=P.policy(state.group,actual)
                    local ok,err=true,nil;if mod.io_apply_patch then ok,err=pcall(mod.io_apply_patch,state.group,actual,policy)end
                    if not ok then
                        if mod.error then mod:error("I/O could not give the new patch its own records: %s",tostring(err))end
                        if mod.echo then mod:echo("Information Overload could not give this patch its own records. Matches stay under the current patch, and it asks again next launch.")end
                        return
                    end
                    choose(true)
                end},
            },
        })
    end
    -- the patch matches go under, the first newer one answered No (from before that was kept, the newest the game has run) and when it
    -- was first seen, if it was; take makes it the patch matches go under from now on, for a No changed later
    -- a newer patch not yet answered is offered too, so Split Patch Records in Settings answers it when the popup never came up
    local control={state=function()current();local new=state.split_from or (state.seen~=state.group and P.display(state.seen)~=P.display(state.group)and P.display(state.settled)~=P.display(state.seen) and P.older(state.group,state.seen)and state.seen)
        or (pending and state.group and P.display(pending)~=P.display(state.group)and P.older(state.group,pending)and pending)or nil
        local at=new and type(state.seen_at)=="table"and state.seen_at.version==new and state.seen_at.at or nil;return state.group,new,at end,
        take=function(new)state.group=new;state.split_from=nil;state.settled=state.seen;if pending==new then state.seen=new;pending=nil end;persist()end}
    return current,update,control
end
return P
