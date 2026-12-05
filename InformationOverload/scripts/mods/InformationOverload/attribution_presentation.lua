-- Human-readable event attribution; damage shares and observed buff states remain distinct.
local A={}
local events={extra_throws='Throws with an extra grenade',purgator_hits='Observed Purgator flamer hits',ability_hits='Observed ability hits',claw_hits='Matching claw impacts',arc_hits='Observed arc hits',resource_kill='Eligible kills',lucky_crit='Guaranteed crit checks',lucky_checks='Lucky Bullet checks',ammo_returned='Barrage activations',field_absorbed='Observed field blocks',impact='Melee hits',ranged_impact='Ranged hits',incoming='Incoming hits',enemy_target='Hits on debuffed enemies',enemy_attacker='Hits from debuffed enemies',crit_check='Melee crit checks',crit_check_ranged='Ranged crit checks',block='Blocked attacks',uptime='Time active',trigger='Buff triggers',refresh='Buff refreshes',stacks_applied='Stacks added',ability_use='Ability uses',peril_gain='Peril generated',peril_quell='Peril passively quelled',peril_vent='Peril vented',stacks_gained='Empowered stacks gained',stacks_spent='Empowered blitzes used',explosion_hits='Observed Perils explosion hits',explosion_kills='Perils explosion kills on Elites'};local product_events={stacks_gained=true,stacks_spent=true,explosion_hits=true,explosion_kills=true,extra_throws=true,purgator_hits=true,ability_hits=true,claw_hits=true,arc_hits=true,resource_kill=true,lucky_crit=true,lucky_checks=true,ammo_returned=true,field_absorbed=true}
local names={melee_damage='Melee Damage',ranged_damage='Ranged Damage',damage='Damage',melee_power_level_modifier='Melee Strength',ranged_power_level_modifier='Ranged Strength',power_level_modifier='Strength',melee_attack_speed='Melee Attack Speed',attack_speed='Attack Speed',critical_strike_chance='Critical Chance',melee_critical_strike_chance='Melee Critical Chance',ranged_critical_strike_chance='Ranged Critical Chance',damage_taken_multiplier='Damage Reduction',ranged_damage_taken_multiplier='Ranged Damage Reduction',toughness_damage_taken_multiplier=false,max_hit_mass_attack_modifier='Cleave',max_melee_hit_mass_attack_modifier='Melee Cleave',max_hit_mass_impact_modifier='Impact',stamina_regeneration_multiplier='Stamina Regeneration',movement_speed='Movement Speed',reload_speed='Reload Speed',vent_warp_charge_speed='Quelling Speed',companion_damage_modifier='Cyber-Mastiff Damage'}
local extra_names={stagger_duration_multiplier='Stagger duration modifier',toughness_damage_taken_modifier='Toughness damage reduction',toughness_damage_taken_multiplier='Toughness damage reduction',melee_toughness_damage_taken_multiplier='Melee toughness damage reduction',ranged_toughness_damage_taken_modifier='Ranged toughness damage reduction',melee_damage_taken_multiplier='Melee damage reduction',melee_damage_taken_modifier='Melee damage taken',damage_taken_modifier='Damage taken',damage_taken_by_chaos_ogryn_gunner_multiplier='Reaper damage reduction',ranged_weakspot_damage='Ranged weakspot damage',melee_weakspot_damage='Melee weakspot damage',weakspot_damage='Weakspot damage',critical_strike_damage='Critical damage',melee_critical_strike_damage='Melee critical damage',ranged_critical_strike_damage='Ranged critical damage',finesse_modifier_bonus='Finesse',melee_finesse_modifier_bonus='Melee finesse',ranged_finesse_modifier_bonus='Ranged finesse',finesse_close_range_modifier='Close-range finesse',damage_near='Close-range damage',damage_far='Long-range damage',ranged_damage_far='Long-range ranged damage',rending_multiplier='Rending',melee_rending_multiplier='Melee rending',ranged_rending_multiplier='Ranged rending',melee_heavy_rending_multiplier='Heavy-attack rending',close_range_rending_multiplier='Close-range rending',warp_attacks_rending_multiplier='Warp-attack rending',ranged_max_hit_mass_attack_modifier='Ranged cleave',melee_impact_modifier='Melee impact',ranged_impact_modifier='Ranged impact',impact_modifier='Impact',ranged_attack_speed='Ranged attack speed',backstab_damage='Backstab damage',flanking_damage='Flanking damage',damage_vs_elites='Damage against elites',damage_vs_monsters='Damage against monstrosities',damage_vs_specials='Damage against specialists',damage_vs_ogryn='Damage against Ogryns',damage_vs_ogryn_and_monsters='Damage against Ogryns and monstrosities',damage_vs_suppressed='Damage against suppressed enemies',damage_vs_healthy='Damage against healthy enemies',damage_vs_bleeding='Damage against bleeding enemies',damage_vs_burning='Damage against burning enemies',damage_vs_electrocuted='Damage against electrocuted enemies',damage_vs_staggered='Damage against staggered enemies',damage_vs_medium_staggered='Damage against heavily staggered enemies',weakspot_power_level_modifier='Weakspot Strength',melee_power_level_modifier='Melee Strength',power_level_modifier='Strength',ranged_power_level_modifier='Ranged Strength',melee_heavy_damage='Heavy-attack damage',melee_fully_charged_damage='Fully charged heavy damage',first_target_melee_damage_modifier='First-target melee damage',wield_speed='Swap speed',reload_speed='Reload speed',revive_speed_modifier='Revive speed',assist_speed_modifier='Assist speed',block_cost_multiplier='Block cost reduction',stamina_cost_multiplier='Stamina cost reduction',stamina_regeneration_multiplier='Stamina regeneration',combat_ability_resource_regen_modifier='Ability cooldown regeneration',grenade_ability_resource_regen_modifier='Blitz recharge rate',combat_ability_resource_cost_per_use_modifier='Ability cooldown cost reduction',warp_charge_amount='Peril generation reduction',vent_warp_charge_speed='Quelling speed',vent_warp_charge_multiplier='Quelling speed',warp_damage='Warp damage',monster_damage_taken_multiplier='Monstrosity damage reduction',ogryn_damage_taken_multiplier='Ogryn damage reduction'}
for key,value in pairs(extra_names)do names[key]=value end
-- Psyker (176): stat names for the rows of 168-175.
for key,value in pairs({warp_charge_dissipation_multiplier='Passive quelling',force_staff_single_target_damage='Force Staff primary Damage',force_staff_secondary_damage='Force Staff secondary Damage',
 psyker_throwing_knives_damage_multiplier='Assail Damage',smite_damage='Brain Burst Damage',chain_lightning_damage='Smite Damage',warp_charge_block_cost='Block cost paid in Peril'})do names[key]=value end
local resource_names={weapon_charge_restored={'Weapon-special charges restored',''},peril_generated_restored={'Peril generated','%'},cooldown_restored={'Cooldown restored','s'},stimm_cooldown_restored={'Stimm cooldown restored','s'},blitz_charge_restored={'Blitz charges recovered',''},health_restored={'Health restored',' HP'},corruption_restored={'Corruption healed',''},peril_restored={'Peril quelled','%'},stamina_restored={'Stamina restored','%'},reserve_ammo_restored={'Reserve ammo recovered',' rounds'},magazine_ammo_restored={'Rounds loaded',' rounds'}}
local function n(value,seconds)return string.format(seconds and '%.1f'or '%.0f',value or 0)end
local function summary(row)
 local total,unknown=tonumber(row.total)or 0,tonumber(row.unreadable)or 0
 local present=tonumber(row.present)or 0;local known=tonumber(row.known)or 0
 local event=events[row.event]or 'Hits';local scope=row.scope=='ally'and 'Team'or 'Player'
 local seconds=row.event=='uptime';local count=row.event=='trigger'or row.event=='refresh'or row.event=='stacks_applied'or row.event=='ability_use'or row.event=='stacks_gained'or row.event=='stacks_spent'or row.event=='explosion_hits'
 local detail=scope..' · '..event
 local figure=count and n(present)or n(present,seconds)..' / '..n(total,seconds)..(seconds and ' s'or total>0 and string.format(' (%.1f%%)',present/total*100)or '')
 local line=scope..' — '..event..': '..(count and n(present)or n(present,seconds)..' of '..n(total,seconds)..(seconds and ' seconds'or ''))
 if row.unit=='percentage_points'and known>0 then
  local average=(row.value_sum or 0)/known
  figure=string.format('%.2f%% average',average)
  line=line..string.format('; average %s %.2f%%',row.event=='incoming'and 'estimated reduction'or 'crit-chance bonus',average)
 end
 if unknown>0 and total>0 then line=line..string.format('; %.1f%% uncertainty',unknown/total*100)end
 if row.observation=='linked_state'then line=line..'\nLinked buff state; does not isolate this modifier\'s extra contribution.'end
 if row.observation=='effect_profile'then line=line..'\nObserved effect profile; does not isolate extra targets created by this talent.'end
 local stats={};for stat,v in pairs(row.effects or {})do if names[stat]and (v.known or 0)>0 then
  local average=v.sum/v.known*100;if stat:find('damage_taken',1,true)then average=-average end
  stats[#stats+1]=names[stat]..string.format(': %+.2f%% average observed modifier',average)
 end end;table.sort(stats)
 if #stats>0 then line=line..'\n'..table.concat(stats,'\n')end
 return detail,figure,line
end
local function rows(data,talent_id,blessing)
 local list={}
 for key,row in pairs(type(data)=='table'and data.counts or {})do
  local talent=tostring(row.module):match('^talents_')
  if talent and talent_id and row.talent_id==talent_id or not talent and blessing and row.name==blessing then list[#list+1]={key=key,row=row}end
 end
 table.sort(list,function(a,b)return a.key<b.key end);return list
end
-- Product metrics are selected per effect; raw trigger/stack diagnostics stay in the save.
local function project(list,id,blessing)
 local out={}
 local function add(detail,figure,line)out[#out+1]={detail=detail,figure=figure,line=line or detail..': '..figure}end
 local function uncertainty(r)
  local u,t=tonumber(r.unreadable)or 0,tonumber(r.total)or 0
  return u>0 and t>0 and (u/t*100<.1 and '; <0.1% uncertainty'or string.format('; %.1f%% uncertainty',u/t*100))or ''
 end
 local function stat(r,key,label)
  local v=r.effects and r.effects[key]
  if v and (v.known or 0)>0 then
   add(label,string.format('%+.2f%%',v.sum/v.known*100),label..string.format(': %+.2f%% per hit',v.sum/v.known*100)..uncertainty(r))
  end
 end
 local function stacks(r)
  local sum,count=0,0
  for k,v in pairs(r.buckets or {})do local level=tonumber(k);if level then sum=sum+level*v;count=count+v end end
  if count>0 then add('Average stacks per melee hit',string.format('%.2f',sum/count))end
 end
 local remaining={}
 for _,entry in ipairs(list)do local r=entry.row
  if r.event=='blocked_attacks'then
   for _,kind in ipairs({'melee','ranged'})do
    local label=kind=='melee'and 'Melee attacks blocked'or 'Ranged attacks blocked'
    add(label,n((r.buckets or {})[kind]),label..': '..n((r.buckets or {})[kind])..uncertainty(r))
   end
  elseif r.event=='stack_time'then
   local label='Time at '..tostring(r.stack_level or 5)..' stacks'
   add(label,string.format('%.1f s',r.present or 0),label..': '..string.format('%.1f s',r.present or 0)..uncertainty(r))
  elseif r.event=='charge_time_saved'then
   add('Estimated charge time saved',string.format('%.2f s',r.value_sum or 0))
  elseif r.event=='extra_powered_attacks'then
   add('Extra powered attacks used',n(r.value_sum or 0))
  elseif r.event=='wind_slash'then
   add('Wind slashes with guaranteed crit',string.format('%d / %d',r.present or 0,r.total or 0),'Wind slashes with guaranteed crit: '..string.format('%d of %d',r.present or 0,r.total or 0)..uncertainty(r))
  elseif r.event=='ammo_saved'then
   add('Ammo saved',n(r.value_sum or 0));if r.free_shots then add('Free crit shots',string.format('%d / %d',r.present or 0,r.total or 0))end
  elseif r.event=='special_reach'then
   add('Powered attacks',n(r.total));add('Targets reached',n(r.targets or 0))
  elseif r.event=='penetration_reach'then
   local baseline=r.baseline_targets or 0;local extra=(r.actual_targets or 0)-baseline
   add('Additional targets from penetration',string.format('%d (+%.1f%%)',extra,baseline>0 and extra/baseline*100 or 0))
  elseif r.event=='cleave_reach'then
   local baseline=r.baseline_targets or 0;local extra=(r.actual_targets or 0)-baseline
   local value=(r.total or 0)>0 and string.format('%d (+%.1f%%)',extra,baseline>0 and extra/baseline*100 or 0)or 'Not observed'
   add('Additional targets from cleave',value)
  elseif r.event=='heat_saved'then
   local value=(r.known or 0)>0 and string.format('%.2f%%',r.value_sum or 0)or 'Not observed'
   add('Estimated heat saved (generation)',value,'Estimated heat saved (generation): '..value..uncertainty(r))
  elseif r.constant_guarantee then
   local label='Melee crit checks with this guarantee'
   add(label,string.format('%d / %d',r.present or 0,r.total or 0),label..string.format(': %d of %d',r.present or 0,r.total or 0)..uncertainty(r))
  elseif r.impact_bonus=='coverage'then
   local label=(r.condition_label or 'Qualifying hits')..' ('..(r.attack_type or 'melee')..')'
   add(label,string.format('%d / %d',r.present or 0,r.total or 0),label..string.format(': %d of %d',r.present or 0,r.total or 0)..uncertainty(r))
  elseif r.impact_bonus=='suppressed_damage'or r.impact_bonus=='stagger_damage'then
   local label='Average damage bonus ('..(r.attack_type or 'ranged')..' hits)'
   local average=(r.known or 0)>0 and string.format('%+.2f%%',r.value_sum/r.known*100)or 'Not observed'
   add(label,average,label..': '..average..uncertainty(r))
   local hits,qualified=r.hits or 0,r.qualifying_hits or 0
   local share_label=r.impact_bonus=='stagger_damage'and 'Hits with stagger history'or 'Hits on suppressed enemies'
   local line=string.format('%s: %d of %d',share_label,qualified,hits)
   if (r.classification_unknown or 0)>0 and hits>0 then line=line..string.format('; %.1f%% uncertainty',r.classification_unknown/hits*100)end
   add(share_label,string.format('%d / %d',qualified,hits),line)
  elseif r.impact_bonus=='melee_impact'then
   local label='Average melee Impact bonus per hit'
   local average=(r.known or 0)>0 and string.format('%+.2f%%',r.value_sum/r.known*100)or 'Not observed'
   add(label,average,label..': '..average..uncertainty(r))
  elseif r.impact_bonus=='distance'then
   local label='Average distance-adjusted damage bonus ('..(r.attack_type or 'ranged')..' hits)'
   local average=(r.known or 0)>0 and string.format('%+.2f%%',r.value_sum/r.known*100)or 'Not observed'
   add(label,average,label..': '..average..uncertainty(r))
   add('Hits with bonus',string.format('%d / %d',r.present or 0,r.total or 0))
  elseif r.impact_bonus=='electrocuted'then
   local label='Average damage bonus on '..(r.attack_type or 'melee')..' hits on electrocuted enemies'
   local average=(r.known or 0)>0 and string.format('%+.2f%%',r.value_sum/r.known*100)or 'Not observed'
   add(label,average,label..': '..average..uncertainty(r))
   local hits,qualified=r.hits or 0,r.qualifying_hits or 0
   local line=string.format('Hits on electrocuted enemies: %d of %d',qualified,hits)
   if (r.classification_unknown or 0)>0 and hits>0 then line=line..string.format('; %.1f%% uncertainty',r.classification_unknown/hits*100)end
   add('Hits on electrocuted enemies',string.format('%d / %d',qualified,hits),line)
  elseif r.impact_bonus then
   local weakspot=r.impact_bonus=='weakspot'
   local label=weakspot and 'Average weakspot-damage bonus on '..(r.attack_type or 'melee')..' weakspot hits'or 'Average Finesse bonus on critical or weakspot '..(r.attack_type or 'melee')..' hits'
   local average=(r.known or 0)>0 and string.format('%+.2f%%',r.value_sum/r.known*100)or 'Not observed'
   add(label,average,label..': '..average..uncertainty(r))
   local hits,qualified=r.hits or 0,r.qualifying_hits or 0
   local share_label=weakspot and 'Weakspot hits'or 'Critical or weakspot hits'
   local line=string.format('%s: %d of %d',share_label,qualified,hits)
   if (r.classification_unknown or 0)>0 and hits>0 then line=line..string.format('; %.1f%% uncertainty',r.classification_unknown/hits*100)end
   add(share_label,string.format('%d / %d',qualified,hits),line)
  elseif r.ammo_return then
   local k=r.known or 0
   add('Ammo returned',k>0 and string.format('%.0f',r.value_sum)or 'Not observed',k>0 and string.format('Ammo returned: %.0f over %d activations (%.1f per activation)',r.value_sum,k,r.value_sum/k)..uncertainty(r)or 'Ammo returned: Not observed')
  elseif r.lucky_bonus then
   local label='Average Lucky Bullet chance bonus per check'
   local average=(r.known or 0)>0 and string.format('%+.2f%%',r.value_sum/r.known*100)or 'Not observed'
   add(label,average,label..': '..average..uncertainty(r))
   add('Checks with bonus',string.format('%d / %d',r.present or 0,r.total or 0))
  elseif r.critical_damage then
   local label='Average crit-damage bonus on critical hits'
   local average=(r.known or 0)>0 and string.format('%+.2f%%',r.value_sum/r.known*100)or 'Not observed'
   add(label,average,label..': '..average..uncertainty(r))
   local total=r.hits or 0;local critical=r.critical_hits or 0
   local share_label=r.any_attack and 'Hits that were critical'or 'Ranged hits that were critical'
   local line=string.format('%s: %d of %d',share_label,critical,total)
   if (r.classification_unknown or 0)>0 and total>0 then line=line..string.format('; %.1f%% uncertainty',r.classification_unknown/total*100)end
   add(share_label,string.format('%d / %d',critical,total),line)
  elseif r.crit_bonus then
   local label='Average '..(r.event=='crit_check_ranged'and 'ranged'or 'melee')..' crit-chance bonus'
   local average=(r.known or 0)>0 and string.format('%+.2f%%',r.value_sum/r.known)or 'Not observed'
   add(label,average,label..': '..average..uncertainty(r))
  elseif r.connected_stat then
   local average=(r.known or 0)>0 and string.format('%+.2f%%',r.value_sum/r.known*100)or 'Not observed'
   local label='Average '..(names[r.connected_stat]or r.connected_stat)..' per connected '..(r.attack_type or 'melee')..' attack'
   add(label,average,label..': '..average..uncertainty(r))
   add('Attacks with bonus',string.format('%d / %d',r.present or 0,r.total or 0))
  elseif r.event=='connected_strength'or r.event=='connected_strength_ranged'then
   local average=(r.known or 0)>0 and string.format('%+.2f%%',r.value_sum/r.known*100)or 'Not observed'
   local label=r.event=='connected_strength_ranged'and 'Average Strength per connected ranged attack'or 'Average Strength per connected melee attack'
   add(label,average,label..': '..average..uncertainty(r))
   add('Attacks with Strength bonus',string.format('%d / %d',r.present or 0,r.total or 0))
  elseif r.event=='hit_counts'then
   local total=r.total or 0;local c=r.categories or {}
   add('Heavy melee hits',string.format('%d / %d',c.heavy or 0,total),string.format('Heavy melee hits while talent present (exposure, not damage added): %d of %d',c.heavy or 0,total))
   add('Light melee hits',string.format('%d / %d',c.light or 0,total),string.format('Light melee hits while talent present: %d of %d',c.light or 0,total))
   if (r.category_unreadable or 0)>0 and total>0 then add('Attack-strength breakdown',string.format('%.1f%% uncertainty',r.category_unreadable/total*100))end
  elseif not r.coverage then remaining[#remaining+1]=entry
  else
   local who=r.scope=='ally'and 'Team'or 'Player'
   local incoming=r.event=='debuff_attacker'
   local subject=incoming and 'Incoming hits from affected enemies'or r.attack_type=='melee'and 'Melee hits on affected enemies'or 'Hits on affected enemies'
   local function covered(detail,c)
    local total=c.total or 0
    add(detail,string.format('%d / %d',c.present or 0,total),detail..string.format(': %d of %d',c.present or 0,total)..uncertainty(c))
   end
   covered(who..' — '..subject,r)
   for _,category in ipairs({{'ordinary','Ordinary enemies'},{'monster','Monstrosities'},{'captain','Captains'}})do
    local c=r.categories and r.categories[category[1]]
    if c and (c.total or 0)>0 then covered(who..' — '..category[2]..' (incoming)',c)end
   end
   if (r.category_unreadable or 0)>0 and (r.total or 0)>0 then
    add(who..' — Enemy-type breakdown',string.format('%.1f%% uncertainty',r.category_unreadable/r.total*100))
   end
  end
 end
 list=remaining
 for _,entry in ipairs(list)do if entry.row.event=='perfect_blocks'then add('Perfect blocks',n(entry.row.present))end end
 local handled=id=='broker_ability_punk_rage'or id=='broker_passive_toxin_infected_enemies_take_increased_damage'or id=='broker_passive_dr_damage_tradeoff_on_stamina'or id=='broker_passive_close_range_damage_on_dodge'or blessing=='Shred'
 if not handled then
  for _,entry in ipairs(list)do local r=entry.row;local event=r.event;local label=events[event]or event
   local resource=resource_names[event]
   if r.relevance then
    local scope=r.scope=='ally'and 'Team'or 'Player'
    local direction=r.module:match('_in$')and 'Incoming'or 'Outgoing'
    -- The mastiff's type bonuses (150) count its own hits, not the player's.
    local hits=(id=='adamant_companion_focus_elite'or id=='adamant_companion_focus_ranged')and 'Cyber-Mastiff hits'or direction..' hits'
    local label=scope..' — '..hits..' '..(direction=='Incoming'and 'from'or 'to')..(r.relevance=='armour'and ' matching armour'or ' matching enemies')
    add(label,string.format('%d / %d',r.present or 0,r.total or 0),label..string.format(': %d of %d',r.present or 0,r.total or 0)..uncertainty(r))
    if id=='ogryn_ogryn_killer'and r.relevance=='enemy'and r.enemy_types then
     local classified=0
     for _,category in ipairs({{'chaos_ogryn_bulwark','Bulwarks'},{'chaos_ogryn_executor','Crushers'},{'chaos_ogryn_houndmaster','Pack Masters'},{'chaos_plague_ogryn','Plague Ogryns'},{'chaos_ogryn_gunner','Reapers'},{'other','Other'}})do
      local count=r.enemy_types[category[1]]or 0;classified=classified+count
      add(scope..' — '..direction..' hits '..(direction=='Incoming'and 'from 'or 'to ')..category[2],string.format('%d / %d',count,r.total or 0))
     end
     if classified<(r.known or 0)then add(scope..' — '..direction..' enemy types unreadable',n(r.known-classified))end
    end
    if r.relevance=='enemy'and type(r.enemy_categories)=='table'then
     for _,category in ipairs({{'elite','Elites'},{'special','Specialists'},{'ogryn','Ogryns'},{'monster','Monstrosities'},{'staggered','staggered enemies'},{'medium_staggered','medium or heavy staggered enemies'},{'burning','burning enemies'},{'electrocuted','electrocuted enemies'},{'other','Other'}})do
      local count=r.enemy_categories[category[1]]
      if count then add(scope..' — '..hits..' '..(direction=='Incoming'and 'from 'or 'to ')..category[2],string.format('%d / %d',count,r.total or 0))end
     end
    end
    if r.relevance=='armour'and (r.damage_known or 0)>0 then
     local total,matching=r.damage_total or 0,r.damage_matching or 0
     add(scope..' — Damage to matching armour',string.format('%.0f (%.1f%%)',matching,total>0 and matching/total*100 or 0))
     add(scope..' — Damage to other armour',string.format('%.0f',total-matching))
     if (r.damage_known or 0)<(r.known or 0)then add(scope..' — Damage recorded for classified hits',string.format('%d / %d',r.damage_known,r.known))end
     if type(r.armour_categories)=='table'then
      local damage=r.armour_damage or {}
      for _,category in ipairs({{'disgustingly_resilient_damage','Infested'},{'resistant_damage','Unyielding'},{'unarmored_damage','Unarmoured'},{'armored_damage','Flak'},{'berserker_damage','Maniac'},{'super_armor_damage','Carapace'},{'other','Other'}})do
       local count=r.armour_categories[category[1]]
       if count then add(scope..' — Damage to '..category[2],string.format('%.0f (%d hits)',damage[category[1]]or 0,count))end
      end
     end
    end
   -- Psyker Peril (174, 176): rows weighted by Peril moved, in percentage points; the modifier's native value averaged over the Peril moved while it was active. Peril generation and
   -- passive quelling show the stat's change as is (-10% generation, -80% passive quelling); venting shows quell speed (+30% for a 0.7 vent-time multiplier).
   elseif event=='peril_gain'or event=='peril_quell'or event=='peril_vent'then
    local total,present=r.total or 0,r.present or 0
    add(label..' with this modifier active',string.format('%.1f / %.1f%% Peril',present,total),label..string.format(' with this modifier active: %.1f of %.1f percentage points of Peril',present,total)..(total>0 and string.format(' (%.1f%%)',present/total*100)or '')..uncertainty(r))
    for key,v in pairs(r.effects or {})do if (v.present or 0)>0 then
     local average=v.sum/v.present*100;if key=='vent_warp_charge_speed'then average=-average end
     local subject=key=='vent_warp_charge_speed'and 'Quell speed'or key=='warp_charge_dissipation_multiplier'and 'Passive quelling'or 'Peril generation'
     add('Average '..subject..' modifier while active',string.format('%+.1f%%',average))
    end end
   elseif event=='reload_time_saved'then
    local value=(r.known or 0)>0 and string.format('%.2f s',r.value_sum or 0)or 'Not observed'
    add('Estimated reload time saved',value,'Estimated reload time saved: '..value..uncertainty(r))
   elseif resource then add(resource[1],string.format('%.1f%s',r.value_sum or 0,resource[2]))
   elseif event=='protected_incoming'then
    add('Health-relevant hits with protection',string.format('%d / %d',r.present or 0,r.total or 0),'Health-relevant hits with protection: '..string.format('%d of %d',r.present or 0,r.total or 0)..uncertainty(r))
   -- True Grit (145) and the Cyber-Mastiff damage talents (146).
   elseif event=='capped_incoming'then
    add('Health hits at the damage cap',string.format('%d / %d',r.present or 0,r.total or 0),'Health-damaging hits reported at the damage cap: '..string.format('%d of %d',r.present or 0,r.total or 0)..uncertainty(r))
    if (r.both_capped or 0)>0 then add('Hits with health and corruption both capped',n(r.both_capped))end
   elseif event=='first_target_hits'then
    add('First-target melee hits',string.format('%d / %d',r.present or 0,r.total or 0),'Melee hits on the first target of the attack: '..string.format('%d of %d',r.present or 0,r.total or 0)..uncertainty(r))
   elseif event=='companion_hit'then
    add('Cyber-Mastiff hits with the bonus',string.format('%d / %d',r.present or 0,r.total or 0),'Cyber-Mastiff hits with the bonus active: '..string.format('%d of %d',r.present or 0,r.total or 0)..uncertainty(r))
    local v=r.effects and r.effects.companion_damage_modifier
    if v and (v.known or 0)>0 then add('Average Cyber-Mastiff Damage bonus',string.format('%+.2f%%',v.sum/v.known*100))end
   elseif event=='haymaker_kills'then add('Haymaker executions',n(r.present))
   elseif event=='execution_kills'then add('Hyper-Critical executions',n(r.present))
   elseif event=='guaranteed_crit_checks'then add('Ranged crit checks with guarantee',string.format('%d / %d',r.present or 0,r.total or 0))
   elseif event=='blitz_damage'then add('Reported Blitz damage',n(r.value_sum))
   elseif event=='blitz_hits'or event=='blitz_kills'then add(event=='blitz_hits'and 'Blitz hit events'or 'Blitz kills',n(r.present))
   elseif event=='activation_time'then
    local k=r.known or 0
    if k>0 then
     add('Average time active',string.format('%.1f s',(r.value_sum or 0)/k),string.format('Activations: %d; average time active %.1f s; average past the %.0f s base duration %+.1f s; extended in %d of %d',k,(r.value_sum or 0)/k,r.baseline or 0,(r.extended_sum or 0)/k,r.present or 0,k)..uncertainty(r))
    else add('Average time active','Not observed')end
   elseif event=='extra_duration_hits'then add('Attacks in added duration',string.format('%d / %d',r.present or 0,r.total or 0))
   elseif event=='window_incoming'then add('Hits taken while active',string.format('%d / %d',r.present or 0,r.total or 0),'Hits taken while active: '..string.format('%d of %d',r.present or 0,r.total or 0)..uncertainty(r))
   elseif event=='extra_duration_time'and r.window_uptime then add('Time with buff active',string.format('%.1f s of %.1f s',r.present or 0,r.total or 0),string.format('Time with buff active: %.1f s of %.1f s',r.present or 0,r.total or 0)..uncertainty(r))
   elseif event=='extra_duration_time'then add('Added-duration time used',string.format('%.1f s',r.present or 0))
   elseif not r.observation and r.unit=='percentage_points'and (r.known or 0)>0 then
    add(event=='incoming'and 'Average damage reduction'or ('Average '..(event=='crit_check_ranged'and 'ranged'or 'melee')..' crit-chance bonus'),string.format('%+.2f%s',(r.value_sum or 0)/r.known,'%'))
   elseif not r.observation and next(r.effects or {})then
    for key,v in pairs(r.effects)do if names[key]and (v.known or 0)>0 then
     if event=='uptime'then
      if (v.present or 0)>0 and v.present<v.known then add(key=='damage'and 'Buff uptime'or names[key]..' uptime',string.format('%.1f%%',v.present/v.known*100))end
     elseif not (event=='enemy_attacker'and key=='rending_multiplier')and key~='reload_speed'and not key:find('critical_strike_chance',1,true)then
      local average=v.sum/v.known*100
      if key:find('damage_taken',1,true)or key:find('cost',1,true)or key=='warp_charge_amount'then average=-average end
      local subject=event=='enemy_target'and key=='rending_multiplier'and 'Brittleness'or key=='damage'and 'damage bonus'or names[key]
      local scope=(event=='enemy_target'or event=='enemy_attacker')and (r.scope=='ally'and 'Team — 'or 'Player — ')or ''
      local metric=scope..'Average '..subject..' ('..label:lower()..')'
      add(metric,string.format('%+.2f%%',average),metric..string.format(': %+.2f%%',average)..uncertainty(r))
     end
    end end
   elseif r.observation=='presence_only'then local d,f,line=summary(r);add(d,f,line..'; buff presence only, its value is not read')
   -- Profile metrics are product rows; the engine marks every row experimental (139), so only raw diagnostics stay hidden.
   elseif not r.observation and (event=='ability_use'or product_events[event]or not r.experimental and event~='trigger'and event~='refresh'and event~='stacks_applied')then
    local d,f,line=summary(r);add(d,f,line)
   end
  end
  table.sort(out,function(a,b)return a.detail<b.detail end)
  return out
 end
 for _,entry in ipairs(list)do local r=entry.row;local event=r.event
  if id=='broker_ability_punk_rage'then
   if event=='uptime'and (r.known or 0)>0 then
    add('Rampage uptime',string.format('%.1f%%',(r.present or 0)/r.known*100),string.format('Rampage uptime: %.1f / %.1f seconds (%.1f%%)',r.present or 0,r.known,(r.present or 0)/r.known*100)..uncertainty(r))
   elseif event=='impact'then
    stat(r,'melee_power_level_modifier','Average melee Strength');stat(r,'melee_attack_speed','Average melee attack speed');stat(r,'max_hit_mass_attack_modifier','Average cleave bonus')
   elseif event=='incoming'then
    local v=r.effects and r.effects.damage_taken_multiplier
    if v and (v.known or 0)>0 then add('Average DR on incoming hits',string.format('%.2f%%',-v.sum/v.known*100),'Rampage average damage reduction on incoming hits: '..string.format('%.2f%%',-v.sum/v.known*100)..uncertainty(r))end
   end
  elseif id=='broker_passive_toxin_infected_enemies_take_increased_damage'then
   if event=='enemy_target'then
    local who=r.scope=='ally'and 'Team'or 'Player';local total=r.total or 0
    add(who..' hits on affected enemies',string.format('%d / %d (%.1f%%)',r.present or 0,total,total>0 and (r.present or 0)/total*100 or 0),who..string.format(' hits on affected enemies: %d of %d',r.present or 0,total)..uncertainty(r))
   end
  elseif id=='broker_passive_dr_damage_tradeoff_on_stamina'then
   if event=='impact'then stat(r,'melee_damage','Average bonus melee damage')
   elseif event=='incoming'and (r.known or 0)>0 then
    local v=r.effects and r.effects.damage_taken_multiplier
    local average=r.unit=='percentage_points'and (r.value_sum or 0)/r.known or v and v.known>0 and -v.sum/v.known*100
    if average then add('Average DR on incoming hits',string.format('%.2f%%',average),'Average damage reduction on incoming hits: '..string.format('%.2f%%',average)..uncertainty(r))end
   end
  elseif id=='broker_passive_close_range_damage_on_dodge'then
   if event=='impact'or event=='ranged_impact'then
    local label=event=='impact'and 'Melee'or 'Ranged'
    if (r.bonus_known or 0)>0 then add(label..' average bonus damage',string.format('%+.2f%%',r.bonus_sum/r.bonus_known),label..string.format(' average bonus damage: %+.2f%% per hit',r.bonus_sum/r.bonus_known)..uncertainty(r))end
    if next(r.buckets or {})then
     local full,reduced=r.buckets['Full bonus']or 0,r.buckets['Reduced bonus']or 0
     add(label..' bonus by distance',string.format('%d full / %d reduced',full,reduced),label..string.format(' hits with buff active: %d full bonus (up to 12.5 m); %d reduced bonus (12.5–30 m); %d out of range; %d buff inactive',full,reduced,r.buckets['Out of range']or 0,r.buckets.Inactive or 0)..uncertainty(r))
    end
   end
  else
   if event=='crit_check'and (r.known or 0)>0 then
    add('Average melee crit-chance bonus',string.format('%+.2f percentage points',(r.value_sum or 0)/r.known),string.format('Average crit-chance gain: +%.2f%% across %d melee crit checks',(r.value_sum or 0)/r.known,r.known)..uncertainty(r))
   elseif blessing=='Shred'and event=='impact'then stacks(r)end
  end
 end
 return out
end
function A.lines(data,talent_id,blessing)
 local lines={}
 for _,r in ipairs(project(rows(data,talent_id,blessing),talent_id,blessing))do lines[#lines+1]=r.line end
 if #lines>0 then return table.concat(lines,'\n')end
end
function A.report(data,tree,existing)
 local report={rows={},ignored={}}
 local excluded={}
 for _,entry in ipairs(type(data)=="table"and data.audit or {})do if entry.status=="excluded_scope"or entry.status=="excluded_toughness"or entry.status=="loadout_context"or entry.status=="excluded"then excluded[entry.id]=true end end
 for k,v in pairs(existing or {})do if k~='rows'then report[k]=v end end
 for _,r in ipairs(existing and existing.rows or {})do report.rows[#report.rows+1]=r end
 for _,node in ipairs(tree and tree.nodes or {})do
  if excluded[node.talent]then report.ignored[node.name]=true end
  for _,entry in ipairs(project(rows(data,node.talent),node.talent))do
   report.rows[#report.rows+1]={node=node.name,group='Attribution',detail=entry.detail,figure=entry.figure,extra=entry.line,attribution=true}
  end
 end
 return report
end
return A
