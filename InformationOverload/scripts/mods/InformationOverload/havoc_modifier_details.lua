-- English effect rows for Havoc Board hovers. Rank effects use the assignment's
-- blueprint tiers, while named circumstances can also be shown on shared orders.
local M = {}
local cards = {
    mutator_havoc_armored_infected = {
        "Armoured Moebian 21st replace ordinary Poxwalkers and Newly Infected.",
    },
    mutator_havoc_enemies_corrupted = {
        "Corrupted enemies leave a slime puddle for 19 seconds when they die.",
        "The slime inflicts Corruption, slows movement by 20%, and reduces dodge speed by 10%.",
        "The dying enemy can spread the infection to enemies within 3 m.",
    },
    mutator_havoc_chaos_rituals = {
        "The mission has 3–5 ritual encounters, depending on the map.",
        "Approaching a ritual triggers a horde. Ritualists cannot be staggered.",
    },
    mutator_encroaching_garden = {
        "Garden hosts have much more Health and are harder to stagger or suppress.",
        "Every 2 seconds, a host applies a healing effect to enemies within 5 m.",
        "It restores 800–1,200 Health per tick, depending on armour type.",
    },
    mutator_havoc_enraged = {
        "Marked enemies enrage below 50% Health.",
        "While enraged, they attack 40% faster in melee, have 50% more hit mass, and stagger for 90% less time.",
    },
    bolstering_minions_01 = {
        "When a marked enemy dies, enemies within 4 m can gain stacking damage resistance.",
        "Damage reduction from first stack to maximum applied:",
        "Common enemies 10% → 40%  ·  Specialists 6% → 24%",
        "Elites 5% → 20%  ·  Monstrosities 3% → 12%  ·  Captains 2% → 8%",
    },
    mutator_stimmed_minions = {
        "Blue · Gains Carapace Armour, takes 55% less damage through that armour, and has double hit mass.",
        "Green · Heals after taking damage and takes 50% less damage from Bleed, Burn, and Electrocution.",
        "Red · Attacks 40% faster in melee and staggers for 90% less time.",
        "Yellow · Attacks 30% faster in melee and at range, fires longer bursts, and takes more damage from weakspot hits.",
    },
    mutator_havoc_rotten_armor = {
        "Affected enemies start by taking 25% of normal melee and ranged damage.",
        "Below 90%, 75%, 50%, and 25% Health, they take 50%, 75%, 100%, and 125% of normal damage, respectively.",
        "On death they release toxic gas for 6 seconds. It inflicts Corruption and blocks Toughness recovery except from abilities.",
        "The mission adds small waves of enemies and uses the Traitor Guard faction.",
    },
}

local skin_chances = {
    "50% · Bulwarks, Reapers, Poxbursters, Dreg Gunners, Scab Gunners, Scab Plasma Gunners",
    "35% · Dreg Flamers, Dreg Tox Bombers, Scab Flamers, Scab Trappers, Scab Snipers",
    "30% · Pox Hounds, Dreg Ragers",
    "25% · Dreg Shotgunners, Scab Shotgunners, Scab Ragers, Maulers, Scab Bombers",
    "20% · Captains",
    "10% · Daemonhosts, Scab Shooters, and some common Dreg and Scab infantry",
    "0% · All other enemy types",
}

local health = {15, 20, 25, 30, 35}
local toughness = {10, 15, 30, 40, 45}
local toughness_regen = {15, 20, 30, 40, 50}
local quell_time = {1.15, 1.35, 1.5, 1.75, 1.85}
local melee_speed = {20, 35, 50, 75, 100}
local corruption = {10, 15, 20, 25, 30}
local ranged_speed = {10, 15, 20, 25, 30}
local burst = {1.25, 1.5, 1.75, 2, 2.25}
local specialist_limit = {3, 4, 5, 6, 8, 10}
local monster_limit = {1, 1, 2, 2, 2}

local function percent(value)
    return math.floor(value * 100 + 0.5)
end

-- The native Havoc generator uses these challenge/resistance bands before
-- Fading Light II applies its resistance increase.
local function generated_difficulty(rank)
    if rank <= 10 then return 3, 3 end
    if rank <= 20 then return 4, 4 end
    if rank <= 30 then return 5, 4 end
    return 5, 5
end

local function rank_groups(a, templates, schedule, highest)
    local tiers = a.modifier_tiers
    local challenge, resistance = a.challenge, a.resistance
    local rank = a.rank
    if type(rank) == "number" and rank >= 1 and rank <= 40 and rank == math.floor(rank) then
        local generated_challenge, generated_resistance = generated_difficulty(rank)
        challenge = challenge or generated_challenge
        resistance = resistance or generated_resistance
        if not tiers or not next(tiers) then tiers = schedule and schedule[rank] end
    end
    if not tiers or not next(tiers) or not templates then return end
    local function tier(name, values)
        return values[tiers[name]]
    end
    local function value(name, field)
        local levels = templates[name]
        local level = levels and levels[tiers[name]]
        return level and level[field]
    end
    local groups = {}
    local rows
    local function group(title)
        rows = {}
        groups[#groups + 1] = {title, rows}
    end
    local function add(v, fmt, ...)
        if v then rows[#rows + 1] = string.format(fmt, v, ...) end
    end
    local function pct(name, field, fmt)
        local v = value(name, field)
        if v then add(percent(v), fmt) end
    end
    group("Players")
    add(tier("reduce_health_and_wounds", health), "Max Health reduced by %d%%.")
    add(tier("reduce_toughness", toughness), "Base Toughness reduced by %d.")
    add(tier("reduce_toughness_regen", toughness_regen), "Toughness regenerates %d%% more slowly.")
    local ammo = value("ammo_pickup_modifier", "ammo_pickup_modifier")
    if ammo then add(percent(1 - ammo), "Ammo pickups give %d%% less ammo.") end
    local quell = tier("havoc_vent_speed_reduction", quell_time)
    if quell then add(percent(1 - 1 / quell), "Peril quell speed reduced by %d%%.") end

    group("Hordes, roaming enemies, and objectives")
    local horde_hp = value("buff_horde", "modify_horde_health")
    local horde_mass = value("buff_horde", "modify_horde_hit_mass")
    if horde_hp and horde_mass then
        add(percent(horde_hp), "Horde enemies have %d%% increased Health and %d%% increased hit mass.", percent(horde_mass))
    end
    pct("horde_spawn_rate_increase", "horde_spawn_rate_modifier", "Horde frequency increased by %d%%.")
    pct("terror_event_point_increase", "terror_event_point_modifier", "Objective encounters have %d%% increased enemy budget.")
    local elites = value("more_elites", "add_more_elites")
    local ogryns = value("more_ogryns", "add_more_ogryns")
    elites = elites or ogryns
    if elites == 1 then
        rows[#rows + 1] = "Roaming Elites doubled per zone (examples: 6–8 → 12–16 or 20 → 40)."
    elseif elites then
        add(percent(elites), "Roaming Elite limit increased by %d%% (example: 20 → %d).", math.ceil(20 * (1 + elites)))
    end
    if ogryns then
        add(percent(ogryns), "Roaming Ogryn limit increased by %d%% (example: 5 → %d).", math.ceil(5 * (1 + ogryns)))
    end

    group("Enemy attacks")
    add(tier("melee_minion_attack_speed", melee_speed), "Melee attack speed increased by %d%%.")
    pct("melee_minion_power_level_buff", "melee_minion_power_level_modifier", "Melee damage increased by %d%%.")
    local cor = tier("melee_minion_permanent_damage", corruption)
    add(cor, "Corruption from melee hits increased by %d%% (Poxwalkers: 25%% → %d%%).", 25 + (cor or 0))
    add(tier("ranged_minion_attack_speed", ranged_speed),
        "Ranged enemies attack %d%% faster and fire %g× as many shots per burst.", tier("ranged_minion_attack_speed", burst))

    group("Elites, Specialists, and Monstrosities")
    local elite_hp = value("buff_elites", "modify_elite_health")
    local special_hp = value("buff_specials", "modify_special_health")
    if elite_hp and elite_hp == special_hp then
        add(percent(elite_hp), "Elite and Specialist Health increased by %d%%.")
    else
        if elite_hp then add(percent(elite_hp), "Elite Health increased by %d%%.") end
        if special_hp then add(percent(special_hp), "Specialist Health increased by %d%%.") end
    end
    pct("buff_monsters", "modify_monster_health", "Monstrosity Health increased by %d%%.")
    local specials = value("more_alive_specials", "add_max_alive_specials")
    local effective_resistance = resistance and resistance + (highest and 1 or 0)
    local base_specials = effective_resistance and specialist_limit[math.min(effective_resistance, #specialist_limit)]
    if specials then
        if base_specials then add(base_specials, "Specialists alive at once: %d → %d.", base_specials + specials)
        else add(specials, "Up to %d more Specialists alive at once.") end
    end
    local monsters = value("buff_monsters", "add_num_monsters")
    local base_monsters = challenge and monster_limit[math.min(challenge, #monster_limit)]
    if monsters then
        if base_monsters then add(base_monsters, "Maximum Monstrosity encounters: %d → %d.", base_monsters + monsters)
        else add(monsters, "Up to %d additional Monstrosity encounters.") end
    end
    for _, section in ipairs(groups) do
        if #section[2] > 0 then return groups end
    end
end

function M.groups(modifier, assignment, templates, schedule)
    local id = modifier.id
    if id == "mutator_increased_difficulty" or id == "mutator_highest_difficulty" then
        return rank_groups(assignment, templates, schedule, id == "mutator_highest_difficulty")
            or {{nil, {modifier.desc or "", "Assignment-wide modifier values are unavailable."}}}
    end
    if id == "mutator_havoc_tougher_skin" then
        local rank = assignment.rank
        local rows = {rank and string.format("Affected enemies take %d%% less ranged damage at Havoc %d.", 90 - rank, rank)
            or "Affected enemies take less ranged damage."}
        return {{nil, rows}, {"Spawn chances", skin_chances}}
    end
    if cards[id] then return {{nil, cards[id]}} end
    -- a modifier with no card still shows the game's own description, or its title alone where it has none
    if type(modifier.desc) == "string" and modifier.desc ~= "" then return {{nil, {modifier.desc}}} end
    if type(modifier.title) == "string" and modifier.title ~= "" then return {{nil, {}}} end
end

return M
