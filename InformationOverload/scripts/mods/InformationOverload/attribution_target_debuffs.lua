local D={}
local brittleness={
    rending_debuff=true, rending_debuff_medium=true, rending_burn_debuff=true,
    saw_rending_debuff=true, shotgun_special_rending_debuff=true, phosphor_rending_debuff=true,
}
local function count(buff,method)
    if type(buff[method])~="function" then return end
    local ok,n=pcall(buff[method],buff)
    if ok and type(n)=="number" and n==n and n>=0 and n<math.huge then return n end
end
function D.read(target)
    if not target then return {status="unresolved_target"} end
    local ext=ScriptUnit.has_extension(target,"buff_system")
    local buffs=ext and (ext._buffs_by_index or ext._buffs)
    if type(buffs)~="table" then return {status="unreadable_target_buffs"} end
    local result={status="observed",skullcrusher=0,brittleness={}}
    for _,buff in pairs(buffs) do
        local name=buff._template_name or buff._template and buff._template.name
        if name=="increase_damage_received_while_staggered" or brittleness[name] then
            local raw=count(buff,"stack_count")
            local stacks=count(buff,"stat_buff_stacking_count")
            local entry={raw=raw,stacks=stacks}
            if name=="increase_damage_received_while_staggered" then
                if stacks==nil then result.skullcrusher=nil
                elseif result.skullcrusher~=nil then result.skullcrusher=math.max(result.skullcrusher,stacks) end
                if raw then result.skullcrusher_raw=math.max(result.skullcrusher_raw or 0,raw) end
            else
                local old=result.brittleness[name]
                if not old or (stacks or -1)>(old.stacks or -1) then result.brittleness[name]=entry end
            end
        end
    end
    return result
end
return D
