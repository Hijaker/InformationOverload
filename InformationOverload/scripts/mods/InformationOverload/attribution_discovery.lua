return function(loadouts,catalogue)
    local D={catalogue=catalogue}
    local function finite(v)
        return type(v)=="number" and v==v and math.abs(v)<math.huge and v or nil
    end
    function D.snapshot(run,buffs,t,own)
        if not buffs then return end
        local entries,keys={},{}
        for _,buff in pairs(buffs) do
            local template=buff._template
            local name=buff._template_name or template and template.name
            if type(name)=="string" then
                local active
                if type(buff.is_proc_active)=="function" then
                    local ok,value=pcall(buff.is_proc_active,buff,t)
                    if ok and type(value)=="boolean" then active=value end
                elseif not template or template.class_name~="proc_buff" then active=true end
                local stacks
                if type(buff.stack_count)=="function" then
                    local ok,value=pcall(buff.stack_count,buff)
                    if ok then stacks=finite(value) end
                end
                local owner=buff._template_context and buff._template_context.owner_unit
                local ownership
                if own and owner then ownership=owner==own and "local" or "other" end
                local key=string.format("%d:%s:%s:%s:%s",#name,name,tostring(active),tostring(stacks),tostring(ownership))
                if not entries[key] then
                    entries[key]={template=name,active=active,stacks=stacks,owner=ownership,instances=0}
                    keys[#keys+1]=key
                end
                entries[key].instances=entries[key].instances+1
            end
        end
        table.sort(keys)
        local rows={}
        for i,key in ipairs(keys) do
            rows[i]=entries[key]
            keys[i]=key..":"..rows[i].instances
        end
        local signature=table.concat(keys,"|")
        local id=run.discovery_index[signature]
        if id then return id end
        if #run.buff_states>=10000 then run.discovery_dropped=run.discovery_dropped+1;return end
        id=#run.buff_states+1
        run.buff_states[id]={id=id,buffs=rows}
        run.discovery_index[signature]=id
        return id
    end
    function D.loadout(run,player)
        if run.loadout or not player or not player.profile then return end
        local profile=player:profile()
        if not profile or not profile.archetype or not profile.loadout then return end
        local row=loadouts.capture(profile)
        row.class=type(profile.archetype)=="table" and profile.archetype.name or profile.archetype
        row.weapon_traits={}
        row.selected_nodes={}
        for id,rank in pairs(profile.selected_nodes or {}) do
            if type(id)=="string" and type(rank)=="number" and rank>0 then row.selected_nodes[id]=rank end
        end
        row.talent_ids={}
        for id,v in pairs(profile.talents or {}) do
            local rank=type(v)=="table" and v.tier or v
            if type(id)=="string" and type(rank)=="number" and rank>0 then row.talent_ids[id]=rank end
        end
        for _,slot in ipairs({"slot_primary","slot_secondary"}) do
            local item=profile.loadout[slot]
            local traits={}
            for _,trait in ipairs(item and item.traits or {}) do
                traits[#traits+1]={id=trait.id,rank=trait.rarity}
            end
            row.weapon_traits[slot]=traits
        end
        local selected={}
        for _,talent in ipairs(row.talents or {}) do selected[talent.name]=true end
        local function equipped(entry)
            if entry.source=="talents" then return selected[entry.name] end
            for _,slot in ipairs({"melee_blessings","ranged_blessings"}) do
                for name in (row[slot] or ""):gmatch("[^,]+") do
                    name=name:match("^%s*(.-)%s*$"):gsub(" [IV]+$","")
                    if name==entry.name then return true end
                end
            end
        end
        row.matched_plan_entries={}
        for i,entry in ipairs(catalogue) do
            if equipped(entry) then row.matched_plan_entries[#row.matched_plan_entries+1]=i end
        end
        run.loadout=row
    end
    return D
end
