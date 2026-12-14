-- Eligibility for observed stat contributions. These are event counts, not damage reconstruction.
local E={}
local armour={unarmored_damage="unarmored",armored_damage="armored",resistant_damage="resistant",berserker_damage="berserker",super_armor_damage="super_armor",disgustingly_resilient_damage="disgustingly_resilient"}
local function has(s,part)return s:find(part,1,true)~=nil end
function E.kind(stat)
 -- Psyker Peril (174): Peril generated, passively quelled and vented are events of their own, weighted by the Peril moved.
 if stat=='warp_charge_amount'or stat=='warp_charge_amount_smite'then return 'peril_gain'end
 if stat=='warp_charge_dissipation_multiplier'then return 'peril_quell'end
 if stat=='vent_warp_charge_speed'then return 'peril_vent'end
 -- Movement speed (182): measured only on the talents that ask for it (the roster drops it from every other), as uptime and a time-weighted average.
 if stat=='movement_speed'then return 'uptime'end
 if has(stat,'movement')or has(stat,'movespeed')or has(stat,'threat')or has(stat,'coherency')or has(stat,'dodge')or has(stat,'immunity')or stat=='perfect_block_timing'or stat=='clip_size_modifier'or stat=='ammo_reserve_capacity'or stat=='ability_extra_charges'or stat=='extra_max_amount_of_grenades'or stat=='extra_max_amount_of_wounds'or stat=='stamina_modifier'or stat=='max_health_modifier'or stat=='toughness'or stat=='toughness_bonus'or stat=='toughness_bonus_flat'or stat=='fov_multiplier'then return 'excluded'end
 if has(stat,'toughness')then if has(stat,'damage_taken')then return 'in'end;return 'excluded'end
 if has(stat,"critical_strike_chance")and not has(stat,"convert")then return "crit"end
 if has(stat,"block")or has(stat,"deflect")then return "block"end
 if stat=='reload_speed'then return 'reload'end
 if stat=='wield_speed'then return 'swap'end
 if stat=='revive_speed_modifier'or stat=='assist_speed_modifier'then return 'support'end
 if has(stat,"damage_taken")or has(stat,"damage_reduction")or has(stat,"resistance")then return "in"end
 if armour[stat]or has(stat,"damage")or has(stat,"power_level")or has(stat,"rending")or has(stat,"hit_mass")or has(stat,"cleave")or has(stat,"finesse")or has(stat,"impact")or has(stat,"attack_speed")then return "out"end
 return "uptime"
end
-- Fixed target restrictions measure relevance, rather than repeating a constant bonus.
function E.relevance(stat)
 if armour[stat]then return 'armour'end
 if stat:find('damage_vs_',1,true)or stat:find('damage_taken_by_',1,true)or stat=='ogryn_damage_taken_multiplier'or stat=='monster_damage_taken_multiplier'then return 'enemy'end
 -- Wait in Line (162): native applies it to every ranged attack (attack_type), so eligible's ranged_ prefix is the predicate.
 if stat=='ranged_damage_taken_multiplier'then return 'enemy'end
end
local fixed_unconditional={damage=true,melee_damage=true,ranged_damage=true,power_level_modifier=true,melee_power_level_modifier=true,ranged_power_level_modifier=true,attack_speed=true,melee_attack_speed=true,ranged_attack_speed=true,critical_strike_chance=true,melee_critical_strike_chance=true,ranged_critical_strike_chance=true,block_cost_multiplier=true,stamina_cost_multiplier=true,damage_taken_multiplier=true,damage_taken_modifier=true,toughness_damage_taken_multiplier=true,toughness_damage_taken_modifier=true}
function E.fixed_unconditional(stat)return fixed_unconditional[stat]==true end
function E.eligible(stat,e)
 local attack=e.attack_type
 if stat=='revive_speed_modifier'then return e.support_kind=='revive'end
 if stat=='assist_speed_modifier'then return e.support_kind=='pull_up'or e.support_kind=='remove_net'or e.support_kind=='rescue'end
 if stat:find('^companion_')and e.companion~=true then if e.companion==nil then return nil end;return false end
 if stat:find("^melee_")and attack~="melee"then return false end
 if stat:find("^ranged_")and attack~="ranged"then return false end
 if has(stat,'melee_heavy_')then if not e.profile then return nil end;if e.profile.melee_attack_strength~='heavy'then return false end end
 if armour[stat]then return e.armour and e.armour==armour[stat]end
 if has(stat,'first_target_melee')and attack~='melee'then return false end
 if has(stat,'finesse')then if e.crit==nil or e.weakspot==nil then return nil end;if not e.crit and not e.weakspot then return false end end
 if stat=='finesse_close_range_modifier'then return e.attack_type=='ranged'and e.distance and e.distance<(e.close or 12.5)end
 if stat=='close_range_rending_multiplier'then return e.distance and e.distance<(e.close or 12.5)end
 if has(stat,"weakspot")then if e.weakspot==nil then return nil end;if not e.weakspot then return false end end
 if has(stat,"critical")and not has(stat,"chance")then if e.crit==nil then return nil end;if not e.crit then return false end end
 if has(stat,"backstab")then return e.backstab end
 if has(stat,"flanking")then return e.flanking end
 if stat=='melee_fully_charged_damage'then return e.auto_completed and e.profile and e.profile.melee_attack_strength=='heavy'end
 if has(stat,"fully_charged")then return e.charge and e.charge==1 end
 if has(stat,'weapon_special_damage')then if not e.profile then return nil end;return e.profile.weapon_special==true end
 if has(stat,"first_target")then if e.target_index==nil then return nil end;return e.target_index==1 end
 if stat=='damage_vs_chaos_plague_ogryn'then return e.source_breed and e.source_breed=='chaos_plague_ogryn'end
 if stat=='ogryn_damage_taken_multiplier'then return e.tags and e.tags.ogryn==true end
 if stat=='monster_damage_taken_multiplier'then return e.tags and e.tags.monster==true end
 if has(stat,"damage_vs_elites")then return e.tags and e.tags.elite==true end
 if has(stat,"damage_vs_monsters")then return e.tags and e.tags.monster==true end
 if has(stat,"damage_vs_ogryn_and_monsters")then return e.tags and (e.tags.ogryn==true or e.tags.monster==true)end
 if has(stat,"damage_vs_ogryn")then return e.tags and e.tags.ogryn==true end
 if has(stat,"damage_vs_special")then return e.tags and e.tags.special==true end
 if has(stat,"damage_vs_horde")then return e.tags and e.tags.horde==true end
 if has(stat,"damage_vs_captain")then return e.tags and (e.tags.captain==true or e.tags.cultist_captain==true)end
 if has(stat,"damage_vs_nonthreat")then return e.targeting_other end
 if has(stat,"damage_vs_unaggroed")then return e.unaggroed end
 if has(stat,'vs_bleeding')then return e.bleeding end
 if has(stat,'vs_burning')then return e.burning end
 if has(stat,'vs_electrocuted')then return e.electrocuted end
 if has(stat,'vs_toxin_status')then return e.toxin end
 if has(stat,'vs_suppressed')then return e.suppressed end
 -- Go Get 'Em! (150, 158): the native ranged-target test, tags.far or breed.ranged, carried on the mastiff's report.
 if has(stat,'vs_ranged')then return e.ranged_target end
 if has(stat,'vs_healthy')then if e.target_health==nil then return nil end;return e.target_health>.75 end
 if has(stat,'vs_heavy_staggered')then return e.heavy_staggered end
 if has(stat,'vs_medium_staggered')then return e.medium_staggered end
 if has(stat,'vs_staggered')then return e.staggered end
 if has(stat,'vs_taunted')then return e.taunted end
 if has(stat,'vs_aggroed_elites')then if e.unaggroed==nil or e.targeting_other==nil then return nil end;return not e.unaggroed and not e.targeting_other and e.tags and e.tags.elite==true end
 if has(stat,'vs_aggroed_monsters')then if e.unaggroed==nil or e.targeting_other==nil then return nil end;return not e.unaggroed and not e.targeting_other and e.tags and e.tags.monster==true end
 if has(stat,"damage_near")then return e.distance and e.distance<(e.far or 30)end
 if has(stat,"damage_far")then return e.distance and e.distance>(e.close or 12.5)end
 if has(stat,"damage_taken_by_")then
  local name=stat:match("damage_taken_by_(.-)_multiplier$");return e.source_breed and name==e.source_breed
 end
 if has(stat,"damage_taken_from_explosions")then return attack=="explosion"end
 if has(stat,"damage_taken_from_burning")then return e.damage_type and has(e.damage_type,"burn")end
 if has(stat,'damage_taken_from_toxin')then return e.damage_type and e.damage_type=='toxin'end
 if has(stat,'damage_taken_from_bleeding')then return e.damage_type and e.damage_type=='bleeding'end
 if has(stat,'damage_taken_from_electrocution')then return e.damage_type and e.damage_type=='electrocution'end
  -- Channeled Force (168): native primary test, damage_profile.force_staff_primary or the single-target damage type (damage_calculation.lua:487).
 if stat=='force_staff_single_target_damage'then if not e.profile then return nil end;return e.profile.force_staff_primary==true or e.damage_type=='force_staff_single_target'end
 local profiles={force_weapon_damage='force_weapon_damage',force_staff_secondary_damage='force_staff_secondary',force_staff_melee_damage='force_staff_melee',chain_lightning_damage='chain_lightning',finesse_ability_multiplier='finesse_ability_damage_multiplier'}
 if profiles[stat]then if not e.profile then return nil end;return e.profile[profiles[stat]]==true end
 if stat=='cryptic_chordclaw_damage'then if not e.profile then return nil end;for _,s in pairs(e.profile.stat_buffs or {})do if s==stat then return true end end;return false end
 if stat=='smite_damage'or stat=='smite_damage_multiplier'then return e.damage_type and e.damage_type=='smite'end
 -- Penetration of the Soul (168): native warp rending is gated by is_warp_attack, as warp damage (damage_calculation.lua:641).
 if stat=='warp_damage'or stat=='warp_attacks_rending_multiplier'then return e.warp end
 -- Psykinetic Grip (172, 174): native gates the Assail bonus on the throwing_knife damage type (damage_calculation.lua:482-483).
 if stat=='psyker_throwing_knives_damage_multiplier'then if e.damage_type==nil then return nil end;return e.damage_type=='throwing_knife'end
 -- Smite charge templates only (warp_charge.lua:65).
 if stat=='warp_charge_amount_smite'then if e.smite==nil then return nil end;return e.smite end
 if stat=='shout_damage'then return attack=='shout'end
 if has(stat,'_vs_')then return nil end
 return true
end
return E
