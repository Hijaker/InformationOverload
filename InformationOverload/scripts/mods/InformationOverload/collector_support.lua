-- The scoreboard's Support page: revives, saves, blocks, dodges, time in coherency, blitzes and abilities for every human in the squad.
-- Each is counted from what the server sends every client, the way the game counts its own end-of-mission stat; saves also take in
-- killing an enemy that has a teammate pinned. Kept on the mission as support[character id], with each one's health lost
-- (kill_streaks.lua's health hooks).
return function(mod, api, d)
    local member, local_unit, invoke = d.member, d.local_unit, d.invoke
    local S = {}
    -- tracked: the seconds each player was alive and in the mission, which time in coherency is a share of
    local FIELDS = {"revives", "saves", "blocked", "dodged", "coherency", "tracked", "blitzes", "abilities", "hp_lost"}
    local function live()
        local m = api.tracker().mission
        if not m or not m.context or m.context.difficulty == "psykhanium" or not api.enabled() then return end
        return m
    end
    local function bump(unit, field, n)
        local m = live();if not m or not unit then return end
        local id = member(unit);if not id then return end
        m.support = m.support or {}
        local r = m.support[id]
        if not r then r = {};for _, f in ipairs(FIELDS) do r[f] = 0 end;m.support[id] = r end
        -- a row from before health lost was saved, as a resumed mission's, would give only part of it
        if field == "hp_lost" and not r.hp_lost then return end
        r[field] = (r[field] or 0) + (n or 1)
    end
    S.bump = bump
    function S.health_lost(unit, loss)
        local m = live();if m and not m.context.excluded then bump(unit, "hp_lost", loss) end
    end

    -- Revives and saves: the interaction's kind is taken as it starts, as the downed or pinned state can end before its success arrives
    local pending = setmetatable({}, {__mode = "k"})
    local KIND = {revive = "revives", pull_up = "saves", remove_net = "saves", rescue = "saves"}
    local function kind_of(ext) local ok, k = pcall(ext.interaction_type, ext);return ok and k or nil end
    -- a help up is counted once, whether the interaction or the game's notice of it comes first
    local helped = setmetatable({}, {__mode = "k"})
    local spent, last_clock = setmetatable({}, {__mode = "k"}), 0
    local function data_of(unit) return ScriptUnit.has_extension(unit, "unit_data_system") end
    local function read(data, name) local ok, c = pcall(data.read_component, data, name);return ok and c or nil end
    -- who was revived is kept beside the count for the hover on Revives; a bot has no id of its own
    local function credit(actor, target, field)
        helped[target] = last_clock;bump(actor, field)
        local m, id = live(), member(actor)
        local row = field == "revives" and m and id and m.support and m.support[id]
        if row then local who = member(target) or "bot";row.revived = row.revived or {};row.revived[who] = (row.revived[who] or 0) + 1 end
    end
    mod:hook_safe("PlayerInteracteeExtension", "started", function(self, actor)
        invoke(function() pending[self._unit] = {kind = kind_of(self), actor = actor} end)
    end)
    -- DMF takes one hook a mod per function, and collectors.lua already hooks stopped, so it calls this
    function S.stopped(self, result, actor)
        if result ~= "success" then pending[self._unit] = nil;return end
        local p = pending[self._unit];pending[self._unit] = nil
        local kind = p and p.kind ~= "none" and p.kind or kind_of(self)
        actor = actor or (p and p.actor)
        local field = KIND[kind]
        if field and actor and actor ~= self._unit then credit(actor, self._unit, field) end
    end
    -- An ability that gets someone up (a Syringe, a shout, a prayer) has no interaction: the game says who did it a moment before the one
    -- helped leaves their state. The same notice for an interaction is left to that. Gives the state they were helped from.
    local HELP = {knocked_down = "revives", netted = "saves", ledge_hanging = "saves", hogtied = "saves"}
    function S.raised(target, actor)
        if not target or not actor or target == actor then return end
        local data = data_of(target);local c = data and read(data, "character_state");local state = c and c.state_name;local field = HELP[state]
        local p = pending[target]
        if not field or p and KIND[p.kind] and (p.actor or actor) == actor or helped[target] and last_clock - helped[target] <= 2 then return end
        credit(actor, target, field)
        return state
    end

    -- Dodges: the server plays a successful melee dodge's sound on the dodging player for every client, one for each dodge the game counts
    local DODGE = {["wwise/events/player/play_player_dodge_melee_success"] = true, ["wwise/events/player/play_player_dodge_melee_success_specials"] = true}
    do local ok, aliases = pcall(require, "scripts/settings/sound/player_character_sound_event_aliases")
        local alias = ok and type(aliases) == "table" and rawget(aliases, "dodge_success_melee")
        local function add(v) if type(v) == "string" then DODGE[v] = true elseif type(v) == "table" then for _, x in pairs(v) do add(x) end end end
        if type(alias) == "table" then add(rawget(alias, "events")) end
    end
    -- called from collectors.lua's own hook on the exclusive sound
    function S.sound(fx, event_name) if DODGE[event_name] then bump(fx._unit, "dodged") end end

    -- Your own blitzes and abilities: the call the game itself counts, once each, not again when a frame is played over. Some
    -- abilities (Chorus, Telekine Shield, Stimm Field) spend their charge on the server alone, so your charge dropping with no
    -- such call just before counts them too.
    mod:hook_safe("PlayerUnitAbilityExtension", "consume_ability_usage_cost", function(self, ability_type)
        invoke(function()
            -- when hosting, the game makes the call for teammates too, whose own are counted below
            if self._unit ~= local_unit() then return end
            local field = ability_type == "combat_ability" and "abilities" or ability_type == "grenade_ability" and "blitzes"
            if not field or not (self._equipped_abilities and self._equipped_abilities[ability_type]) then return end
            local data = ScriptUnit.has_extension(self._unit, "unit_data_system")
            local again = data and data.is_resimulating;if type(again) == "function" then again = again(data) end
            if again then return end
            local seen = spent[self._unit];if not seen then seen = {};spent[self._unit] = seen end;seen[ability_type] = last_clock
            bump(self._unit, field)
        end)
    end)

    -- Blocks: every blocked attack on a player, whoever made it; a kill of an enemy that had a teammate pinned is a save for the killer
    local pinned, saved = setmetatable({}, {__mode = "k"}), setmetatable({}, {__mode = "k"})
    -- the server leaves the enemy out of a kill report it sends after setting that enemy dead, so a pinning enemy set dead waits a
    -- moment for its own report, and with none it goes to the one player whose kills named no enemy around then
    local fallen, blind, WAIT, fallen_m = {}, {}, 1, nil
    local function save(enemy, attacker) pinned[enemy] = nil;saved[enemy] = true;bump(attacker, "saves") end
    function S.report(target, attacker, result)
        if result == "blocked" then bump(target, "blocked")
        elseif result == "died" and target then
            local p = pinned[target]
            -- its own report settles it even when it is no save, so no kill naming no enemy is taken for it
            if p and attacker and attacker ~= p.victim then save(target, attacker) elseif p then pinned[target] = nil;saved[target] = true end
        elseif result == "died" and attacker and live() then blind[#blind + 1] = {attacker = attacker, at = last_clock}
        end
    end
    -- called from collector_bosses.lua's hook on set_dead, which every client gets for each enemy that dies
    function S.dead(unit) local p = pinned[unit];if p then fallen[#fallen + 1] = {unit = unit, victim = p.victim, at = last_clock} end end
    local function settle(clock, m)
        if m ~= fallen_m then fallen_m, fallen, blind = m, {}, {};return end
        local n = 0
        for i = 1, #fallen do
            local f = fallen[i];fallen[i] = nil
            if saved[f.unit] then
            elseif clock - f.at <= WAIT then n = n + 1;fallen[n] = f
            else
                local who
                for _, b in ipairs(blind) do if not b.used and math.abs(b.at - f.at) <= WAIT then if who == nil then who = b.attacker elseif who ~= b.attacker then who = false end end end
                if who and who ~= f.victim then
                    for _, b in ipairs(blind) do if not b.used and b.attacker == who and math.abs(b.at - f.at) <= WAIT then b.used = true;break end end
                    save(f.unit, who)
                end
            end
        end
        n = 0
        for i = 1, #blind do local b = blind[i];blind[i] = nil;if clock - b.at <= 2 * WAIT then n = n + 1;blind[n] = b end end
    end

    -- Each frame: who is pinned and by what, and teammates' blitzes and abilities from their charge; once a gameplay second, coherency
    local seen_ability = setmetatable({}, {__mode = "k"})
    local COUNTED = {combat_ability = "abilities", grenade_ability = "blitzes"}
    -- Brain Burst and Smite build peril and never spend a charge: a cast is their damaging action starting, read alike for you and a teammate
    local CAST = {psyker_smite = {action_use_power = true}, psyker_chain_lightning = {action_spread = true, action_spread_charged = true}}
    -- A Sister teammate's Acts of Faith share a pool that drains for other reasons too, so a use is the action that spends it, run for as
    -- long as it takes to spend it. The Syringe spends only when it reaches someone, which the game tells every client (S.syringe).
    local FAITH = {
        dauntless_prayer = {template = "dauntless_prayer", action_pray = 0},
        dauntless_whip = {template = "dauntless_whip", action_whip_left = 0, action_whip_right = 0},
        dauntless_banner = {template = "dauntless_banner", action_place = .2},
        dauntless_buff_drone = {template = "dauntless_area_buff_drone", action_place = .35},
        dauntless_holy_grenade = {template = "holy_grenade", action_throw_grenade = .1, action_underhand_throw_grenade = .1},
        dauntless_syringe = {},
    }
    -- the game tells of one Syringe twice for its target and again for each ally its group heal reaches, all at once
    local injected = setmetatable({}, {__mode = "k"})
    function S.syringe(unit)
        if not unit or unit == local_unit() then return end
        local since = last_clock - (injected[unit] or -1);if since >= 0 and since < .3 then return end;injected[unit] = last_clock
        local ext = ScriptUnit.has_extension(unit, "ability_system");local equipped = ext and ext:equipped_abilities()
        for kind, field in pairs(COUNTED) do local a = equipped and equipped[kind];if a and a.name == "dauntless_syringe" then bump(unit, field) end end
    end
    -- your own uses the game makes no call for, handed to Talents & Blessings too
    local function own_use(name) if mod.io_attribution_ability then mod.io_attribution_ability(name) end end
    local next_sample, last_sample, sample_m
    local function charge_uses(unit, data, now, own)
        local ext = ScriptUnit.has_extension(unit, "ability_system");if not ext then return end
        local last = seen_ability[unit];if not last then last = {};seen_ability[unit] = last end
        for kind, field in pairs(COUNTED) do
            local ok, equipped = pcall(ext.equipped_abilities, ext);local name = ok and equipped and equipped[kind] and equipped[kind].name
            local c = read(data, kind)
            if name and c then
                if name == "broker_missile_launcher" then
                    -- its shots spend grenade charges, which the game does not count as blitzes
                elseif kind == "grenade_ability" and CAST[name] then
                    local w = read(data, "weapon_action")
                    local at = w and w.template_name == name and CAST[name][w.current_action_name] and w.start_t
                    if at and at ~= last.cast then bump(unit, field);last.cast = at;if own then own_use(name) end end
                elseif not own and FAITH[name] then
                    local f, w = FAITH[name], read(data, "weapon_action")
                    local wait = w and w.template_name == f.template and f[w.current_action_name]
                    if wait then
                        local at = w.start_t;if at ~= last.began then last.began = at;last.began_at = now end
                        if at ~= last[field] and now - last.began_at >= wait then last[field] = at;bump(unit, field) end
                    end
                elseif kind == "combat_ability" and name:find("^cryptic") then
                    -- your own is counted by the call; a teammate's each time it turns on
                    if own then last[kind .. "_active"] = c.active == true else
                    local active = c.active == true;if active and not last[kind .. "_active"] then bump(unit, field) end;last[kind .. "_active"] = active end
                else
                    local okr, r = pcall(ext.remaining_ability_resource, ext, kind);local okc, cost = pcall(ext.get_ability_resource_cost_per_charge, ext, kind)
                    if okr and okc and type(r) == "number" and type(cost) == "number" and cost > 0 then
                        local before = last[kind]
                        if before and before - r >= .5 * cost then
                            local called = own and spent[unit] and spent[unit][kind]
                            if not (called and now - called <= 1) then bump(unit, field);if own then own_use(name) end end
                        end
                        last[kind] = r
                    end
                end
            end
        end
    end
    function S.update(clock)
        local m = live();if not m then return end
        local players = Managers.player and Managers.player:players()
        local me = local_unit()
        last_clock = clock
        local now = Managers.time and Managers.time:has_timer("gameplay") and Managers.time:time("gameplay")
        -- the gameplay clock starts again from 0 each mission, so a new mission, or a clock gone back, starts the sampling again
        if m ~= sample_m or now and last_sample and now < last_sample then sample_m, next_sample, last_sample = m, nil, nil end
        local sample = now and (not next_sample or now >= next_sample)
        local dt = sample and last_sample and now - last_sample or 0
        if sample then last_sample, next_sample = now, now + 1 end
        for _, player in pairs(players or {}) do
            local unit = player.player_unit
            local data = unit and ALIVE[unit] and data_of(unit)
            if data then
                local dis = read(data, "disabled_character_state")
                if dis and dis.is_disabled and dis.disabling_unit and dis.disabling_type ~= "netted" then pinned[dis.disabling_unit] = {victim = unit, at = clock} end
                charge_uses(unit, data, clock, unit == me)
                if sample and dt > 0 and dt < 5 then
                    bump(unit, "tracked", dt)
                    local co = ScriptUnit.has_extension(unit, "coherency_system")
                    local ok, n = false, nil;if co then ok, n = pcall(co.num_units_in_coherency, co) end
                    if ok and type(n) == "number" and n > 1 then bump(unit, "coherency", dt) end
                end
            end
        end
        if fallen[1] or blind[1] or m ~= fallen_m then settle(clock, m) end
        -- an enemy stays counted as pinning for a moment after the pin ends, as its death report can arrive just after
        for enemy, p in pairs(pinned) do if clock - p.at > 1.5 then pinned[enemy] = nil end end
    end
    -- a health init means the handle now holds a new enemy
    function S.forget(unit) if unit then pinned[unit] = nil;saved[unit] = nil end end
    function S.leave() pinned, saved = setmetatable({}, {__mode = "k"}), setmetatable({}, {__mode = "k"}) end
    S.FIELDS = FIELDS
    return S
end
