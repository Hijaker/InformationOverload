local function distance_bucket(e)
    if not e.state.known then return end
    if e.state.active[4]~=true then return 'Inactive' end
    if not e.distance then return end
    if e.distance<=12.5 then return 'Full bonus' end
    return e.distance<30 and 'Reduced bonus' or 'Out of range'
end
local function distance_bonus(e)
    local bucket=distance_bucket(e)
    if not bucket then return end
    if bucket=='Full bonus'then return 15 end
    if bucket=='Reduced bonus'then return 15*(1-math.sqrt((e.distance-12.5)/17.5))end
    return 0
end
return {
    {name="Quick and Deadly",id="broker_passive_close_range_damage_on_dodge",event="impact",state_fields={'active'},value=function(e)
        local bucket=distance_bucket(e);if bucket then return bucket=='Full bonus'or bucket=='Reduced bonus',nil,true,bucket end
    end,contribution=distance_bonus},
    {name="The Sweet Spot (ranged)",id="broker_passive_increased_weakspot_damage",event="ranged_impact",value=function(e) return e.weakspot end},
    {name="Quick and Deadly (ranged)",id="broker_passive_close_range_damage_on_dodge",event="ranged_impact",state_fields={'active'},value=function(e)
        local bucket=distance_bucket(e);if bucket then return bucket=='Full bonus'or bucket=='Reduced bonus',nil,true,bucket end
    end,contribution=distance_bonus},
    {name="The Sweet Spot", id="broker_passive_increased_weakspot_damage", event="impact", value=function(e) return e.weakspot end},
    {name="A Tertium Welcome", id="broker_passive_first_target_damage", event="cleave", value=function(e) return 1,e.targets end},
}
