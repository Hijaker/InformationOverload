local P={KEY="squad_proximity"}

function P.enabled(mod)
    return not mod.get or mod:get(P.KEY)~=false
end

local MASTIFF_PREFIX="mastiff:"

function P.mastiff_owner(id)
    return type(id)=="string" and id:match("^"..MASTIFF_PREFIX.."(.+)$") or nil
end

local function distance_position(helpers,unit)
    if not Unit.alive(unit) then return end
    local data=helpers.extension(unit,"unit_data_system")
    local state=data and data:read_component("character_state")
    local name=state and state.state_name
    if name and name~="dead" and name~="hogtied" then return Unit.world_position(unit,1) end
end

local function mastiff(player,helpers)
    if not player.player_unit or not player.owned_units then return end
    local talent=helpers.extension(player.player_unit,"talent_system")
    if not talent or not talent:has_special_rule("adamant_dog_counts_towards_coherency") then return end
    for owned in pairs(player.owned_units) do
        if owned~=player.player_unit and HEALTH_ALIVE[owned] and Unit.alive(owned) then
            local data=helpers.extension(owned,"unit_data_system")
            local breed=data and data.breed and data:breed()
            if breed and breed.name=="companion_dog" then return owned end
        end
    end
end

local function snapshot(helpers,unit)
    local extension=helpers.extension(unit,"coherency_system")
    local coherent=extension and extension.in_coherence_units and extension:in_coherence_units() or nil
    local origin=distance_position(helpers,unit)
    local members,any={},false
    for _,player in pairs(Managers.player:players()) do
        local other=player.player_unit
        local identity
        if other and other~=unit and HEALTH_ALIVE[other] and player:is_human_controlled() then
            local in_coherency=coherent and coherent[other]~=nil
            if in_coherency then any=true end
            identity=helpers.identity(other)
            if identity then
                local position=origin and distance_position(helpers,other)
                members[identity.id]={unit=other,coherent=in_coherency,
                    distance=position and Vector3.distance(origin,position)}
            end
        end
        local dog=mastiff(player,helpers)
        if dog then
            local in_coherency=coherent and coherent[dog]~=nil
            if in_coherency then any=true end
            local owner=identity or helpers.identity(other)
            if owner then
                local position=origin and Unit.world_position(dog,1)
                members[MASTIFF_PREFIX..owner.id]={unit=dog,coherent=in_coherency,
                    distance=position and Vector3.distance(origin,position)}
            end
        end
    end
    return {unit=unit,members=members,any=coherent and any}
end

function P.collector(helpers)
    local previous,clock
    return function(data,t)
        local unit=t and helpers.local_unit()
        if not unit or not HEALTH_ALIVE[unit] then previous,clock=nil,nil;return end
        local dt=clock and t-clock
        if dt and dt>=0 and dt<0.25 then return end
        local current=snapshot(helpers,unit)
        local last=previous
        previous,clock=current,t
        -- Credit the previous coherency state, and average the two distance endpoints.
        if not last or last.unit~=unit or dt<=0 or dt>1 then return end
        local totals=data.squad_proximity
        if not totals then
            totals={members={}}
            data.squad_proximity=totals
        end
        -- Earlier saves included bots in the aggregate. Their individual human rows remain valid.
        if not totals.human_only then
            totals.human_only=true
            totals.observed_seconds,totals.coherent_seconds=0,0
        end
        totals.includes_mastiffs=true
        if last.any~=nil and current.any~=nil then
            totals.observed_seconds=totals.observed_seconds+dt
            if last.any then totals.coherent_seconds=totals.coherent_seconds+dt end
        end
        for id,member in pairs(current.members) do
            local old=last.members[id]
            if old and old.unit==member.unit then
                local row=totals.members[id]
                if not row then
                    row={observed_seconds=0,coherent_seconds=0,distance_seconds=0,metre_seconds=0}
                    totals.members[id]=row
                end
                if old.coherent~=nil and member.coherent~=nil then
                    row.observed_seconds=row.observed_seconds+dt
                    if old.coherent then row.coherent_seconds=row.coherent_seconds+dt end
                end
                if old.distance and member.distance then
                    row.distance_seconds=row.distance_seconds+dt
                    row.metre_seconds=row.metre_seconds+dt*(old.distance+member.distance)/2
                end
            end
        end
    end
end

function P.summary(measurements)
    local total={observed_seconds=0,coherent_seconds=0,members={},
        mastiff={observed_seconds=0,coherent_seconds=0}}
    local function collect(data)
        if data.segments then
            for _,segment in ipairs(data.segments) do collect(segment) end
        end
        local proximity=data.squad_proximity
        if not proximity then return end
        if proximity.includes_mastiffs then total.includes_mastiffs=true end
        if proximity.human_only then
            total.observed_seconds=total.observed_seconds+proximity.observed_seconds
            total.coherent_seconds=total.coherent_seconds+proximity.coherent_seconds
        end
        if proximity.mastiff then
            total.mastiff.observed_seconds=total.mastiff.observed_seconds+proximity.mastiff.observed_seconds
            total.mastiff.coherent_seconds=total.mastiff.coherent_seconds+proximity.mastiff.coherent_seconds
        end
        for id,row in pairs(proximity.members) do
            local member=total.members[id]
            if not member then member={};total.members[id]=member end
            for _,key in ipairs({"observed_seconds","coherent_seconds","distance_seconds","metre_seconds"}) do
                member[key]=(member[key] or 0)+row[key]
            end
        end
    end
    if type(measurements)=="table" then collect(measurements) end
    return total
end

return P
