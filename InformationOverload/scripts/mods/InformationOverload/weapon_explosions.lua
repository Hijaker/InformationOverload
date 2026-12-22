-- Explosion profiles owned by a hitscan weapon's firing configurations, excluding vent/overload damage.
local E={};local cached=setmetatable({},{__mode="k"})
function E.profiles(template)
    if type(template)~="table" then return nil end
    if cached[template] then return cached[template] end
    local out={}
    local function explosion(t)
        if type(t)~="table" then return end
        for _,key in ipairs({"damage_profile","close_damage_profile"}) do
            local p=t[key]
            if type(p)=="table" and p.name then out[p.name]=true end
        end
    end
    for _,action in pairs(template.actions or {}) do
        if action.kind=="shoot_hit_scan" then
            for _,field in ipairs({"fire_configuration","fire_special_configuration"}) do
                local config=action[field];local scan=config and config.hit_scan_template
                for _,stage in pairs(scan and scan.damage or {}) do
                    if type(stage)=="table" then
                        explosion(stage.explosion_template);explosion(stage.exit_explosion_template)
                        for _,t in pairs(stage.armor_explosion or {}) do explosion(t) end
                    end
                end
            end
        end
    end
    cached[template]=out
    return out
end
function E.matches(template,profile)
    local set=E.profiles(template)
    return type(set)=="table" and set[type(profile)=="table" and profile.name or profile]==true
end
-- the profiles of a weapon's attacks whose hits can come back with no attack to put them to, as two of a staff's orbs in the air at once
-- or two of the Rumbler's grenades cannot be told apart, and those that are no attack's at all, as a weapon's shout or the Force Greatsword's
-- wind slash: each report is then the most that enemy took, by the record it sets. The melee ones are kept with the weapon's swings. What a
-- blitz does from the weapon in hand is not the weapon's.
local direct,melee=setmetatable({},{__mode="k"}),setmetatable({},{__mode="k"})
function E.blitz_action(action)
    return type(action)=="table" and (action.consume_ability_usage_cost or action.ability_type or action.ability_type_func) and true or false
end
function E.reported(template,profile)
    if type(template)~="table" then return end
    local out=direct[template]
    if not out then
        out={};direct[template]=out;local swung={};melee[template]=swung
        for name in pairs(E.profiles(template))do out[name]="explosive_single_hit" end
        local function hit(p,stat)if type(p)=="table" and p.name then out[p.name]=stat end end
        local function explosion(t)if type(t)=="table" then hit(t.damage_profile,"explosive_single_hit");hit(t.close_damage_profile,"explosive_single_hit")end end
        local function blow(p)if type(p)=="table" and p.name then hit(p,"single_hit");swung[p.name]=true end end
        local function slash(t,depth)
            if type(t)~="table" or depth>4 then return end
            blow(t.damage_profile);for key,v in pairs(t)do if key~="damage_profile" then slash(v,depth+1)end end
        end
        local tweaks=template.weapon_special_tweak_data;slash(tweaks and tweaks.slash_settings,1)
        for _,action in pairs(template.actions or {}) do
            local kind=action.kind
            if E.blitz_action(action) then -- a blitz's
            elseif kind=="trigger_explosion" or kind=="melee_explosive" then explosion(action.explosion_template)
            elseif kind=="chain_lightning" then hit(action.damage_profile,"single_hit")
            elseif kind=="weapon_shout" then blow(action.damage_profile);blow(action.damage_profile_special_active)
            elseif kind=="spawn_projectile" or kind=="weapon_throw" or kind=="shoot_projectile" then
                local projectile=action.projectile_template or action.fire_configuration and action.fire_configuration.projectile or template.projectile_template
                for _,stage in pairs(projectile and projectile.damage or {}) do
                    if type(stage)=="table" then hit(stage.damage_profile,"single_hit");explosion(stage.explosion_template) end
                end
            end
        end
    end
    local name=type(profile)=="table" and profile.name or profile
    return out[name],melee[template][name] and "melee" or "ranged"
end
return E
