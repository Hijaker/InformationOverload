return function(mod,modules)
    local R={}
    local function selected(loadout,rule)
        if rule.id then return loadout.talent_ids and loadout.talent_ids[rule.id]~=nil end
        -- The legacy loadout formatter supplies display labels. Keep this fallback
        -- confined to blessing selection until the item trait ID roster is audited.
        for _,slot in ipairs({"melee_blessings","ranged_blessings"}) do
            for label in (loadout[slot] or ""):gmatch("[^,]+") do
                label=label:match("^%s*(.-)%s*$"):gsub(" [IV]+$","")
                if label==rule.blessing then return true end
            end
        end
        return false
    end
    local function enabled(module,scope)
        return mod:get(module.key)==true and mod:get(module.group.."_"..scope)==true
    end
    function R.select(run)
        if not run.loadout or run.rule_routes then return end
        run.rule_routes={}
        for _,module in ipairs(modules) do
            for _,rule in ipairs(module.rules) do
                if selected(run.loadout,rule) then
                    local list=run.rule_routes[rule.event] or {}
                    list[#list+1]={rule=rule,module=module}
                    run.rule_routes[rule.event]=list
                end
            end
        end
    end
    function R.wants(run,event,scope)
        R.select(run)
        for _,route in ipairs(run.rule_routes and run.rule_routes[event] or {}) do
            if enabled(route.module,scope) then return true end
        end
        return false
    end
    function R.sample_needs(run,event,scope)
        R.select(run)
        local needs={}
        local function collect(name)
            for _,route in ipairs(run.rule_routes and run.rule_routes[name]or {})do
                if enabled(route.module,scope)then for _,field in ipairs(route.rule.state_fields or {})do needs[field]=true end end
            end
        end
        if event then collect(event)else collect('impact');collect('ranged_impact');collect('incoming')end
        return needs
    end
    function R.observe(run,event,scope,data)
        R.select(run)
        for _,route in ipairs(run.rule_routes and run.rule_routes[event] or {}) do
            local rule,module=route.rule,route.module
            if enabled(module,scope) then
                local key=module.key.."/"..scope.."/"..rule.name
                local row=run.rule_counts[key]
                if not row then
                    row={name=rule.name,talent_id=rule.id,scope=scope,module=module.key,event=event,unit=rule.unit,total=0,
                        present=0,unreadable=0,value_sum=0,known=0,buckets={}}
                    run.rule_counts[key]=row
                end
                local value,weight,known,bucket=rule.value(data)
                weight=weight or 1
                row.total=row.total+weight
                if rule.contribution then
                    local bonus=rule.contribution(data)
                    if type(bonus)=='number'then row.bonus_sum=(row.bonus_sum or 0)+bonus;row.bonus_known=(row.bonus_known or 0)+weight end
                end
                if value==nil and not known then row.unreadable=row.unreadable+weight
                else
                    row.known=row.known+weight
                    if value==true then row.present=row.present+1
                    elseif type(value)=="number" then
                        row.value_sum=row.value_sum+value
                        if not rule.unit then row.present=row.present+value
                        elseif value>0 then row.present=row.present+1 end
                    end
                    if bucket~=nil then
                        bucket=tostring(bucket)
                        row.buckets[bucket]=(row.buckets[bucket] or 0)+1
                    end
                end
            end
        end
    end
    function R.visible(row)
        for _,module in ipairs(modules) do
            if module.key==row.module then return enabled(module,row.scope) end
        end
        return false
    end
    return R
end
