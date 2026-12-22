-- Explicit source-only profiles. Shared DoT and default_grenade are deliberately absent.
local M={}
M.profiles={
    default_companion_servo_skull_lasgun_killshot="servo_skull",
    improved_companion_servo_skull_lasgun_killshot="servo_skull",
    companion_servo_skull_flamer="servo_skull",
    adamant_companion_pounce="companion",
    adamant_companion_human_pounce="companion",
    adamant_companion_ogryn_pounce="companion",
    adamant_companion_monster_pounce="companion",
    adamant_companion_initial_pounce="companion",
    adamant_companion_no_damage_pounce="companion",
    close_frag_grenade="frag",
    frag_grenade="frag",
    frag_grenade_impact="frag",
    close_krak_grenade="krak",
    krak_grenade="krak",
    krak_grenade_impact="krak",
    smoke_grenade="smoke",
    shock_grenade="stun",
    fire_grenade_impact="fire",
    flame_grenade_liquid_area_fire_burning="fire",
    zealot_throwing_knives="knives",
    psyker_smite_kill="brain_burst",
    psyker_smite_stagger="brain_burst",
    psyker_protectorate_channel_chain_lightning_activated="smite",
    psyker_protectorate_spread_chain_lightning_interval="smite",
    psyker_throwing_knives="assail",
    psyker_throwing_knives_pierce="assail",
    psyker_throwing_knives_aimed="assail",
    psyker_throwing_knives_aimed_pierce="assail",
    close_ogryn_grenade="ogryn_frag",
    ogryn_grenade="ogryn_frag",
    ogryn_grenade_impact="ogryn_frag",
    ogryn_grenade_box_impact="ogryn_box",
    ogryn_grenade_box_cluster_impact="ogryn_box",
    ogryn_box_cluster_close_frag_grenade="ogryn_box",
    ogryn_box_cluster_frag_grenade="ogryn_box",
    ogryn_friendly_rock_impact="rock",
    adamant_grenade="adamant_grenade",
    close_adamant_grenade="adamant_grenade",
    adamant_grenade_impact="adamant_grenade",
    close_whistle_explosion="whistle",
    whistle_explosion="whistle",
    shock_mine_self_destruct="shock_mine",
    broker_flash_grenade="flash",
    broker_flash_grenade_close="flash",
    broker_flash_grenade_impact="flash",
    broker_tox_grenade="tox_grenade",
    broker_missile_launcher_explosion="missile",
    broker_missile_launcher_explosion_close="missile",
    broker_missile_launcher_impact="missile",
    missile_launcher_knockback="missile",
    arc_grenade="arc",
    cryptic_arc_grenade_shock_damage="arc",
    arc_grenade_chain_jump_damage="arc",
    chordclaw_sticky="chordclaw",
    chordclaw_sticky_dodge="chordclaw",
    chordclaw_main="chordclaw",
    chordclaw_horizontal="chordclaw",
    chordclaw_stab_bleed="chordclaw",
    dauntless_whip="whip",
    dauntless_whip_flay="whip",
    dauntless_whip_electrocution="whip",
    holy_grenade_explosion="holy_grenade",
    holy_grenade_explosion_close="holy_grenade",
    holy_grenade_condemning_damage="holy_grenade",
    holy_grenade_condemning_impact="holy_grenade",
}
-- held lightning ticks several times a second: its damage and kills count, its ticks are no hits
M.ticks={psyker_protectorate_spread_chain_lightning_interval=true,default_chain_lighting_interval=true}
M.templates={
    frag_grenade=true,
    krak_grenade=true,
    smoke_grenade=true,
    fire_grenade=true,
    shock_grenade=true,
    psyker_smite=true,
    psyker_chain_lightning=true,
    psyker_throwing_knives=true,
    ogryn_grenade_frag=true,
    ogryn_grenade_box=true,
    ogryn_grenade_box_cluster=true,
    ogryn_grenade_friend_rock=true,
    adamant_grenade=true,
    shock_mine=true,
    tox_grenade=true,
    missile_launcher=true,
    arc_grenade=true,
    holy_grenade=true,
    cryptic_servo_skull_order_point=true,
    cryptic_transonic_claw=true,
    dauntless_whip=true,
}
function M.context(c,templates)
    if not c then return false end
    local t=templates and templates[c.weapon]
    return c.grenade==true or M.templates[c.weapon]==true or t and t.is_grenade_ability_weapon==true or false
end
-- A grenade's fire pool ticks under its own profile, with no attack type, for whoever made the pool. A fire trap's pool shares the
-- profile, so it is the blitz only of an operative holding the grenade's talent.
M.pools={flame_grenade_liquid_area_fire_burning={blitz="fire",talent="zealot_flame_grenade"}}
function M.pool(profile,player)
    local p=M.pools[profile];if not p then return end
    local held=player and type(player.profile)=="function"and player:profile()
    held=held and held.talents
    return type(held)=="table"and held[p.talent]~=nil and p.blitz or nil
end
-- Existing dedicated Psyker buckets are selected by the caller before exclusion.
function M.excluded(profile,context)
    return M.profiles[profile]~=nil or M.context(context)
end
return M
