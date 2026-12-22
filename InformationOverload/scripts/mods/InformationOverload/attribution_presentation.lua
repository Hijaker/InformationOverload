-- Human-readable event attribution; damage shares and observed buff states remain distinct.
local A={}
local events={extra_throws='Throws with an extra grenade',purgator_hits='Observed Purgator flamer hits',ability_hits='Observed ability hits',claw_hits='Matching claw impacts',arc_hits='Observed arc hits',resource_kill='Eligible kills',multi_hit_trigger='Triggering third-enemy hits',lucky_crit='Guaranteed crit checks',lucky_checks='Lucky Bullet checks',ammo_returned='Barrage activations',field_absorbed='Observed field blocks',impact='Melee hits',ranged_impact='Ranged hits',incoming='Incoming hits',enemy_target='Hits on debuffed enemies',enemy_attacker='Hits from debuffed enemies',crit_check='Melee crit checks',crit_check_ranged='Ranged crit checks',block='Blocked attacks',uptime='Time active',trigger='Buff triggers',refresh='Buff refreshes',stacks_applied='Stacks added',ability_use='Ability uses',peril_gain='Peril generated',peril_quell='Peril passively quelled',peril_vent='Peril vented',stacks_gained='Empowered stacks gained',stacks_spent='Empowered blitzes used',explosion_hits='Observed Perils explosion hits',explosion_kills='Perils explosion kills on Elites'};local product_events={stacks_gained=true,stacks_spent=true,explosion_hits=true,explosion_kills=true,extra_throws=true,purgator_hits=true,ability_hits=true,claw_hits=true,arc_hits=true,resource_kill=true,multi_hit_trigger=true,lucky_crit=true,lucky_checks=true,ammo_returned=true,field_absorbed=true}
-- stat names, Title Case, one entry each; the Psyker's (176) name the rows of 168-175
local names={assist_speed_modifier='Assist Speed',attack_speed='Attack Speed',backstab_damage='Backstab Damage',block_cost_multiplier='Block Cost Reduction',chain_lightning_damage='Smite Damage',close_range_rending_multiplier='Close-Range Rending',damage_taken_percentage_absorbed_by_combat_ability_resource='Damage Absorbed By Faith',combat_ability_resource_cost_per_use_modifier='Ability Cooldown Cost Reduction',combat_ability_resource_regen_modifier='Ability Cooldown Regeneration',companion_damage_modifier='Cyber-Mastiff Damage',captain_damage_taken_multiplier='Captain Damage Reduction',close_range_melee_damage_modifier='Close-Range Melee Damage',close_range_ranged_damage_modifier='Close-Range Ranged Damage',critical_strike_chance='Critical Chance',critical_strike_damage='Critical Damage',damage='Damage',damage_far='Long-Range Damage',damage_near='Close-Range Damage',damage_taken_by_chaos_ogryn_gunner_multiplier='Reaper Damage Reduction',damage_taken_modifier='Damage Taken',damage_taken_multiplier='Damage Reduction',damage_taken_vs_taunted='Taunted Enemy Damage Reduction',damage_vs_bleeding='Damage Against Bleeding Enemies',damage_vs_burning='Damage Against Burning Enemies',damage_vs_captains='Damage Against Captains',damage_vs_electrocuted='Damage Against Electrocuted Enemies',damage_vs_elites='Damage Against Elites',damage_vs_healthy='Damage Against Healthy Enemies',damage_vs_medium_staggered='Damage Against Heavily Staggered Enemies',damage_vs_monsters='Damage Against Monstrosities',damage_vs_ogryn='Damage Against Ogryns',damage_vs_ogryn_and_monsters='Damage Against Ogryns And Monstrosities',damage_vs_specials='Damage Against Specialists',damage_vs_staggered='Damage Against Staggered Enemies',damage_vs_suppressed='Damage Against Suppressed Enemies',finesse_close_range_modifier='Close-Range Finesse',finesse_modifier_bonus='Finesse',first_target_heavy_melee_damage_modifier='First-Target Heavy-Attack Damage',first_target_melee_damage_modifier='First-Target Melee Damage',flanking_damage='Flanking Damage',force_staff_secondary_damage='Force Staff Secondary Damage',force_staff_single_target_damage='Force Staff Primary Damage',grenade_ability_resource_regen_modifier='Blitz Recharge Rate',holy_grenade_condemning_damage='Grenade Damage Against Unyielding And Infested',holy_grenade_condemning_impact='Grenade Impact Against Unyielding And Infested',impact_modifier='Impact',max_hit_mass_attack_modifier='Cleave',max_hit_mass_impact_modifier='Impact',max_melee_hit_mass_attack_modifier='Melee Cleave',melee_attack_speed='Melee Attack Speed',melee_critical_strike_chance='Melee Critical Chance',melee_critical_strike_damage='Melee Critical Damage',melee_damage='Melee Damage',melee_damage_taken_modifier='Melee Damage Taken',melee_damage_taken_multiplier='Melee Damage Reduction',melee_finesse_modifier_bonus='Melee Finesse',melee_fully_charged_damage='Fully Charged Heavy Damage',melee_heavy_damage='Heavy-Attack Damage',melee_heavy_power_level_modifier='Heavy-Attack Strength',melee_heavy_rending_multiplier='Heavy-Attack Rending',melee_impact_modifier='Melee Impact',melee_power_level_modifier='Melee Strength',melee_rending_multiplier='Melee Rending',melee_toughness_damage_taken_multiplier='Melee Toughness Damage Reduction',melee_weakspot_damage='Melee Weakspot Damage',monster_damage_taken_multiplier='Monstrosity Damage Reduction',movement_speed='Movement Speed',ogryn_damage_taken_multiplier='Ogryn Damage Reduction',power_level_modifier='Strength',psyker_throwing_knives_damage_multiplier='Assail Damage',ranged_attack_speed='Ranged Attack Speed',ranged_critical_strike_chance='Ranged Critical Chance',ranged_critical_strike_damage='Ranged Critical Damage',ranged_critical_strike_rending_multiplier='Ranged Critical Rending',ranged_damage='Ranged Damage',ranged_damage_far='Long-Range Ranged Damage',ranged_damage_taken_multiplier='Ranged Damage Reduction',ranged_finesse_modifier_bonus='Ranged Finesse',ranged_impact_modifier='Ranged Impact',ranged_max_hit_mass_attack_modifier='Ranged Cleave',ranged_power_level_modifier='Ranged Strength',ranged_rending_multiplier='Ranged Rending',ranged_toughness_damage_taken_modifier='Ranged Toughness Damage Reduction',ranged_weakspot_damage='Ranged Weakspot Damage',reload_speed='Reload Speed',rending_multiplier='Rending',revive_speed_modifier='Revive Speed',smite_damage='Brain Burst Damage',stagger_duration_multiplier='Stagger Duration Modifier',stamina_cost_multiplier='Stamina Cost Reduction',stamina_regeneration_modifier='Stamina Regeneration',stamina_regeneration_multiplier='Stamina Regeneration',toughness_damage_taken_modifier='Toughness Damage Reduction',toughness_damage_taken_multiplier='Toughness Damage Reduction',vent_warp_charge_multiplier='Quelling Speed',vent_warp_charge_speed='Quelling Speed',warp_attacks_rending_multiplier='Warp-Attack Rending',warp_charge_amount='Peril Generation Reduction',warp_charge_block_cost='Blocks Paid In Peril',warp_charge_dissipation_multiplier='Passive Quelling',warp_damage='Warp Damage',weakspot_damage='Weakspot Damage',weakspot_power_level_modifier='Weakspot Strength',wield_speed='Swap Speed'}
-- a Sister's abilities run on Faith and a Skitarius's on Capacitance, not on a cooldown
local resource_stats={dauntless={combat_ability_resource_cost_per_use_modifier='Faith Cost Reduction',combat_ability_resource_regen_modifier='Faith Regeneration'},cryptic={combat_ability_resource_cost_per_use_modifier='Capacitance Cost Reduction',combat_ability_resource_regen_modifier='Capacitance Regeneration'}}
local function name_of(key,id)local own=resource_stats[tostring(id):match('^%a+')];return own and own[key]or names[key]end
-- stats whose name already says when they count, with no event after it
local plain_scope={wield_speed=true,revive_speed_modifier=true,assist_speed_modifier=true,holy_grenade_condemning_damage=true,holy_grenade_condemning_impact=true}
local ability_attacks={cryptic_chordclaw='Chordclaw'}
local claw_ids={cryptic_chordclaw=true,cryptic_chordclaw_consecutive_bonus=true}
local resource_names={weapon_charge_restored={'Weapon-special charges restored',''},peril_generated_restored={'Peril generated','%'},cooldown_restored={'Cooldown restored','s'},faith_restored={'Faith restored',''},stimm_cooldown_restored={'Stimm cooldown restored','s'},blitz_charge_restored={'Blitz charges recovered',''},health_restored={'Health restored',' HP'},corruption_restored={'Corruption healed',''},peril_restored={'Peril quelled','%'},stamina_restored={'Stamina restored','%'},reserve_ammo_restored={'Reserve ammo recovered',' rounds'},magazine_ammo_restored={'Rounds loaded',' rounds'}}
local function n(value,seconds)return string.format(seconds and '%.1f'or '%.0f',value or 0)end
local function unsure(u,t)u,t=tonumber(u)or 0,tonumber(t)or 0;return u>0 and t>0 and (u/t*100<.1 and '; <0.1% uncertainty'or string.format('; %.1f%% uncertainty',u/t*100))or ''end
local function uncertainty(r)return unsure(r.unreadable,r.total)end
local function summary(row)
 local total,unknown=tonumber(row.total)or 0,tonumber(row.unreadable)or 0
 local present=tonumber(row.present)or 0;local known=tonumber(row.known)or 0
 local event=events[row.event]or 'Hits';local scope=row.scope=='ally'and 'Team'or 'Player'
 local seconds=row.event=='uptime';local count=row.event=='trigger'or row.event=='refresh'or row.event=='stacks_applied'or row.event=='ability_use'or row.event=='stacks_gained'or row.event=='stacks_spent'or row.event=='explosion_hits'or row.event=='ability_hits'or row.event=='arc_hits'or row.event=='purgator_hits'
 local detail=scope..' · '..event
 local figure=count and n(present)or n(present,seconds)..' / '..n(total,seconds)..(seconds and ' s'or total>0 and string.format(' (%.1f%%)',present/total*100)or '')
 local line=scope..' · '..event..': '..(count and n(present)or n(present,seconds)..' of '..n(total,seconds)..(seconds and ' seconds'or ''))
 if row.unit=='percentage_points'and known>0 then
  local average=(row.value_sum or 0)/known
  figure=string.format('%.2f%% average',average)
  line=line..string.format('; average %s %.2f%%',row.event=='incoming'and 'estimated reduction'or 'crit-chance bonus',average)
 end
 -- Bio-Lodestone (7): its share of the gains, from its higher kill chance.
 if row.event=='stacks_gained'and row.gain_share then
  if row.gain_share==0 then
   detail=scope..' · Empowered stacks from its higher kill chance';figure='0.0'
   line=scope..string.format(' · Empowered stacks gained with it taken: %d; none from this talent, as the game no longer raises the kill chance',present)
  elseif row.gain_mixed then line=line..'; with the elite-kill talent its share of these is not told apart from elite-kill gains'
  else
   detail=scope..' · Empowered stacks from its higher kill chance';figure=string.format('%.1f',present*row.gain_share)
   line=scope..string.format(' · Empowered stacks gained with it taken: %d; about %.1f from its higher kill chance (%.0f%% of chance gains)',present,present*row.gain_share,row.gain_share*100)
  end
 end
 line=line..unsure(unknown,total)
 if row.observation=='linked_state'then line=line..'\nLinked buff state; does not isolate this modifier\'s extra contribution.'end
 if row.observation=='effect_profile'then line=line..'\nObserved effect profile; does not isolate extra targets created by this talent.'end
 local stats={};for stat,v in pairs(row.effects or {})do if names[stat]and (v.known or 0)>0 then
  local average=v.sum/v.known*100;if stat:find('damage_taken',1,true)then average=0-average end
  stats[#stats+1]=name_of(stat,row.talent_id)..string.format(': %+.2f%% average observed modifier',average)
 end end;table.sort(stats)
 if #stats>0 then line=line..'\n'..table.concat(stats,'\n')end
 return detail,figure,line
end
-- a blessing row is its weapon slot's and its trait's; the label decides only for a row saved without them
local function blessing_row(key,row,blessing,slot,trait)
 local s=tostring(key):match('^effects/blessings/[^/]+/([^/]*)/')
 if slot and s and s~=''and s~=slot then return false end
 if trait and row.trait_id then return row.trait_id==trait end
 return blessing~=nil and row.name==blessing
end
-- Shred by its trait template; a row with no template in its key keeps the English name
local function shred(entry)
 local id=tostring(entry.key):match('^effects/blessings/([^/]+)/')
 if id then return id:find('chained_hits_increases_crit_chance',1,true)~=nil end
 return entry.row.name=='Shred'
end
-- Skullcrusher by its trait template, as Shred is
local function skullcrusher(entry)
 local id=tostring(entry.key):match('^effects/blessings/([^/]+)/')
 if id then return id:find('staggered_targets_receive_increased_damage_debuff',1,true)~=nil end
 return entry.row.name=='Skullcrusher'
end
local function rows(data,talent_id,blessing,slot,trait)
 local list={}
 for key,row in pairs(type(data)=='table'and data.counts or {})do
  local talent=tostring(row.module):match('^talents_')
  if talent and talent_id and row.talent_id==talent_id or not talent and (blessing or trait)and blessing_row(key,row,blessing,slot,trait)then list[#list+1]={key=key,row=row}end
 end
 table.sort(list,function(a,b)return a.key<b.key end);return list
end
-- Product metrics are selected per effect; raw trigger/stack diagnostics stay in the save.
-- each bonus is measured against the same attack without it alone, so two bonuses that only reach an extra enemy together each show that enemy
local SHARED_GAIN='; what taking this bonus alone away would lose, so bonuses that share a gain each show it'
local function project(list,id)
 local out={}
 -- main marks the row Coverage takes as the talent's share
 local function add(detail,figure,line,main)out[#out+1]={detail=detail,figure=figure,line=line or detail..': '..figure,main=main}end
 local function average(label,r,scale)
  local value=(r.known or 0)>0 and string.format('%+.2f%%',r.value_sum/r.known*(scale or 100))or 'Not observed'
  add(label,value,label..': '..value..uncertainty(r))
 end
 local function share(label,qualified,hits,unknown)
  add(label,string.format('%d / %d',qualified,hits),string.format('%s: %d of %d',label,qualified,hits)..unsure(unknown,hits))
 end
 if list[1]and skullcrusher(list[1])then
  local by_scope={}
  for _,entry in ipairs(list)do
   local r=entry.row
   if r.event=='enemy_target'or r.event=='debuff_target'and r.coverage then
    local previous=by_scope[r.scope]
    if not previous or r.coverage and not previous.coverage then by_scope[r.scope]=r end
   end
  end
  local function hits(who,r)
   local label=who..' — Hits on affected enemies'
   add(label,string.format('%d / %d',r.present,r.total),label..string.format(': %d of %d',r.present,r.total)..uncertainty(r))
  end
  local player,allies=by_scope['local'],by_scope.ally
  if player then hits('Player',player)end
  if allies then
   hits('Team',{
    present=allies.present+(player and player.present or 0),
    total=allies.total+(player and player.total or 0),
    unreadable=(allies.unreadable or 0)+(player and player.unreadable or 0),
   })
  end
  return out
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
 local function stacks_time(r)
  local sum,count=0,0
  for k,v in pairs(r.buckets or {})do local level=tonumber(k);if level then sum=sum+level*v;count=count+v end end
  if count>0 then add('Average stacks',string.format('%.2f',sum/count),'Average stacks over the match: '..string.format('%.2f',sum/count)..' of '..r.max_stacks)end
 end
 local remaining={};local shares={}
 for _,entry in ipairs(list)do local r=entry.row
  -- Chordclaw Strike and Slice and Dice draw their own rows below, in their own order.
  if claw_ids[id]then remaining[#remaining+1]=entry
  elseif r.event=='blocked_attacks'then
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
   -- the share is over the shots the bonus could change, the only ones measured: a shot that ran out of nothing adds to neither side
   local value=string.format('%d (+%.1f%% on shots it could change)',extra,baseline>0 and extra/baseline*100 or 0)
   add('Additional targets from penetration',value,'Additional targets from penetration: '..value..SHARED_GAIN)
  elseif r.event=='cleave_reach'then
   local baseline=r.baseline_targets or 0;local extra=(r.actual_targets or 0)-baseline
   local value=(r.total or 0)>0 and string.format('%d (+%.1f%% on swings it could change)',extra,baseline>0 and extra/baseline*100 or 0)or 'Not observed'
   add('Additional targets from cleave',value,'Additional targets from cleave: '..value..((r.total or 0)>0 and SHARED_GAIN or ''))
  elseif r.event=='heat_saved'then
   -- each shot's saving is a share of the heat bar, and the match adds them up: a total in heat bars, never a share of anything
   local value=(r.known or 0)>0 and string.format('%.2f heat bars',(r.value_sum or 0)/100)or 'Not observed'
   add('Estimated heat saved (generation)',value,'Estimated heat saved (generation): '..value..((r.known or 0)>0 and string.format(', %.1f percentage points of heat over the match',r.value_sum or 0)or '')..uncertainty(r))
  elseif r.constant_guarantee and r.event=='guarantee_checks'then
   local label='Melee crit checks with this guarantee'
   add(label,string.format('%d / %d',r.present or 0,r.total or 0),label..string.format(': %d of %d',r.present or 0,r.total or 0)..uncertainty(r))
  elseif r.impact_bonus=='coverage'and r.bonus_stat=='flanking_damage'and r.attack_type=='melee'then -- only a ranged hit can flank; older saves hold this row, always 0
  elseif r.impact_bonus=='coverage'then
   local label=(r.condition_label or 'Qualifying hits')..' ('..(r.attack_type or 'melee')..')'
   add(label,string.format('%d / %d',r.present or 0,r.total or 0),label..string.format(': %d of %d',r.present or 0,r.total or 0)..uncertainty(r))
  elseif r.impact_bonus=='suppressed_damage'or r.impact_bonus=='stagger_damage'then
   average('Average damage bonus ('..(r.attack_type or 'ranged')..' hits)',r)
   share(r.impact_bonus=='stagger_damage'and 'Hits with stagger history ('..(r.attack_type or 'ranged')..')'or 'Hits on suppressed enemies ('..(r.attack_type or 'ranged')..')',r.qualifying_hits or 0,r.hits or 0,r.classification_unknown)
  elseif r.impact_bonus=='melee_impact'then
   average('Average melee Impact bonus per hit',r)
  elseif r.impact_bonus=='distance'then
   average('Average distance-adjusted damage bonus ('..(r.attack_type or 'ranged')..' hits)',r)
   add('Hits with bonus ('..(r.attack_type or 'ranged')..')',string.format('%d / %d',r.present or 0,r.total or 0))
  elseif r.impact_bonus=='electrocuted'then
   average('Average damage bonus on '..(r.attack_type or 'melee')..' hits on electrocuted enemies',r)
   share('Hits on electrocuted enemies ('..(r.attack_type or 'melee')..')',r.qualifying_hits or 0,r.hits or 0,r.classification_unknown)
  elseif r.impact_bonus then
   local weakspot=r.impact_bonus=='weakspot'
   average(weakspot and 'Average weakspot-damage bonus on '..(r.attack_type or 'melee')..' weakspot hits'or 'Average Finesse bonus on critical or weakspot '..(r.attack_type or 'melee')..' hits',r)
   share((weakspot and 'Weakspot hits ('or 'Critical or weakspot hits (')..(r.attack_type or 'melee')..')',r.qualifying_hits or 0,r.hits or 0,r.classification_unknown)
  elseif r.ammo_return then
   local k=r.known or 0
   add('Ammo returned',k>0 and string.format('%.0f',r.value_sum)or 'Not observed',k>0 and string.format('Ammo returned: %.0f over %d activations (%.1f per activation)',r.value_sum,k,r.value_sum/k)..uncertainty(r)or 'Ammo returned: Not observed')
  elseif r.lucky_bonus then
   average('Average Lucky Bullet chance bonus per check',r)
   add('Checks with bonus',string.format('%d / %d',r.present or 0,r.total or 0))
  elseif r.critical_damage and r.event=='critical_damage_bonus'then
   average('Average crit-damage bonus on critical hits',r)
   share(r.any_attack and 'Hits that were critical'or 'Ranged hits that were critical',r.critical_hits or 0,r.hits or 0,r.classification_unknown)
  -- an ability's use row carries its first component's flags, and a presence-only row has no value to average
  elseif r.crit_bonus and r.observation~='presence_only'and (r.event=='crit_check'or r.event=='crit_check_ranged')then
   average('Average '..(r.event=='crit_check_ranged'and 'ranged'or 'melee')..' crit-chance bonus',r,1)
  -- Every row a connected binding writes carries connected_stat (Chordclaw's blitz rows too); only connected_bonus rows are stat averages.
  elseif r.event=='connected_bonus'and r.connected_stat then
   -- An ability's own attacks (Chordclaw Strike) are named; an older save counted every melee attack, so it keeps the general wording.
   average('Average '..(names[r.connected_stat]or r.connected_stat)..' per '..(r.ability_attacks and r.ability_attacks..' attack'or 'connected '..(r.attack_type or 'melee')..' attack'),r)
   -- Components of one modifier count the same attacks: the share shows once.
   local share,figure=(r.ability_attacks and r.ability_attacks..' attacks with bonus ('or 'Attacks with bonus (')..(r.attack_type or 'melee')..')',string.format('%d / %d',r.present or 0,r.total or 0)
   if not shares[share..figure]then shares[share..figure]=true;add(share,figure,nil,r.attack_type=='melee/ranged'and 1 or nil)end
  elseif r.event=='connected_strength'or r.event=='connected_strength_ranged'then
   average(r.event=='connected_strength_ranged'and 'Average Strength per connected ranged attack'or 'Average Strength per connected melee attack',r)
   add('Attacks with Strength bonus ('..(r.event=='connected_strength_ranged'and 'ranged'or 'melee')..')',string.format('%d / %d',r.present or 0,r.total or 0))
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
   covered(who..' · '..subject,r)
   for _,category in ipairs({{'ordinary','Ordinary enemies'},{'monster','Monstrosities'},{'captain','Captains'}})do
    local c=r.categories and r.categories[category[1]]
    if c and (c.total or 0)>0 then covered(who..' · '..category[2]..' (incoming)',c)end
   end
   if (r.category_unreadable or 0)>0 and (r.total or 0)>0 then
    add(who..' · Enemy-type breakdown',string.format('%.1f%% uncertainty',r.category_unreadable/r.total*100))
   end
  end
 end
 list=remaining
 local function activation(r)
  local k=r.known or 0
  if k>0 then
   add('Average time active',string.format('%.1f s',(r.value_sum or 0)/k),(r.base_extend and string.format("Activations: %d; average time active %.1f s; average past base Rampage's own extension %+.1f s; extended in %d of %d",k,(r.value_sum or 0)/k,(r.extended_sum or 0)/k,r.present or 0,k)or string.format('Activations: %d; average time active %.1f s; average past the %.0f s base duration %+.1f s; extended in %d of %d',k,(r.value_sum or 0)/k,r.baseline or 0,(r.extended_sum or 0)/k,r.present or 0,k))..uncertainty(r))
  else add('Average time active','Not observed')end
 end
 local shredded=false;for _,entry in ipairs(list)do if shred(entry)then shredded=true end end
 for _,entry in ipairs(list)do if entry.row.event=='perfect_blocks'then add('Perfect blocks',n(entry.row.present),'Perfect blocks: '..n(entry.row.present)..uncertainty(entry.row))end end
 local handled=claw_ids[id]or id=='broker_ability_punk_rage'or id=='broker_passive_toxin_infected_enemies_take_increased_damage'or id=='broker_passive_dr_damage_tradeoff_on_stamina'or shredded
 if not handled then
  -- Saves from before the blitz fix hold Chordclaw's blitz rows once per component, as identical copies: each shows once.
  local blitz_seen={}
  for _,entry in ipairs(list)do local r=entry.row;local event=r.event;local label=events[event]or event
   -- older versions saved a Sister's Faith as cooldown
   local resource=event=='cooldown_restored'and tostring(r.talent_id):find('^dauntless_')and resource_names.faith_restored or resource_names[event]
   -- Matches saved before the rule layer was retired hold Quick and Deadly as rule rows, which the engine did not record then.
   if id=='broker_passive_close_range_damage_on_dodge'and not r.experimental then
    if event=='impact'or event=='ranged_impact'then
     local side=event=='impact'and 'Melee'or 'Ranged'
     if (r.bonus_known or 0)>0 then add(side..' average bonus damage',string.format('%+.2f%%',r.bonus_sum/r.bonus_known),side..string.format(' average bonus damage: %+.2f%% per hit',r.bonus_sum/r.bonus_known)..uncertainty(r))end
     if next(r.buckets or {})then
      local full,reduced=r.buckets['Full bonus']or 0,r.buckets['Reduced bonus']or 0
      add(side..' bonus by distance',string.format('%d full / %d reduced',full,reduced),side..string.format(' hits with buff active: %d full bonus (up to 12.5 m); %d reduced bonus (12.5 to 30 m); %d out of range; %d buff inactive',full,reduced,r.buckets['Out of range']or 0,r.buckets.Inactive or 0)..uncertainty(r))
     end
    end
   elseif r.relevance then
    local scope=r.scope=='ally'and 'Team'or 'Player'
    local direction=r.module:match('_in$')and 'Incoming'or 'Outgoing'
    -- The mastiff's type bonuses (150) count its own hits, not the player's.
    local hits=(id=='adamant_companion_focus_elite'or id=='adamant_companion_focus_ranged')and 'Cyber-Mastiff hits'or direction..' hits'
    local label=scope..' · '..hits..' '..(direction=='Incoming'and 'from'or 'to')..(r.relevance=='armour'and ' matching armour'or ' matching enemies')
    -- every hit the talent applied to; hits dealt come before hits taken
    add(label,string.format('%d / %d',r.present or 0,r.total or 0),label..string.format(': %d of %d',r.present or 0,r.total or 0)..uncertainty(r),direction=='Outgoing'and 2 or 1)
    if id=='ogryn_ogryn_killer'and r.relevance=='enemy'and r.enemy_types then
     local classified=0
     for _,category in ipairs({{'chaos_ogryn_bulwark','Bulwarks'},{'chaos_ogryn_executor','Crushers'},{'chaos_ogryn_houndmaster','Pack Masters'},{'chaos_plague_ogryn','Plague Ogryns'},{'chaos_ogryn_gunner','Reapers'},{'other','Other'}})do
      local count=r.enemy_types[category[1]]or 0;classified=classified+count
      add(scope..' · '..direction..' hits '..(direction=='Incoming'and 'from 'or 'to ')..category[2],string.format('%d / %d',count,r.total or 0))
     end
     if classified<(r.known or 0)then add(scope..' · '..direction..' enemy types unreadable',n(r.known-classified))end
    end
    if r.relevance=='enemy'and type(r.enemy_categories)=='table'then
     for _,category in ipairs({{'elite','Elites'},{'special','Specialists'},{'ogryn','Ogryns'},{'monster','Monstrosities'},{'staggered','staggered enemies'},{'medium_staggered','medium or heavy staggered enemies'},{'burning','burning enemies'},{'electrocuted','electrocuted enemies'},{'other','Other'}})do
      local count=r.enemy_categories[category[1]]
      if count then add(scope..' · '..hits..' '..(direction=='Incoming'and 'from 'or 'to ')..category[2],string.format('%d / %d',count,r.total or 0))end
     end
    end
    if r.relevance=='armour'and (r.damage_known or 0)>0 then
     local total,matching=r.damage_total or 0,r.damage_matching or 0
     add(scope..' · Damage to matching armour',string.format('%.0f (%.1f%%)',matching,total>0 and matching/total*100 or 0))
     add(scope..' · Damage to other armour',string.format('%.0f',total-matching))
     if (r.damage_known or 0)<(r.known or 0)then add(scope..' · Damage recorded for classified hits',string.format('%d / %d',r.damage_known,r.known))end
     if type(r.armour_categories)=='table'then
      local damage=r.armour_damage or {}
      for _,category in ipairs({{'disgustingly_resilient_damage','Infested'},{'resistant_damage','Unyielding'},{'unarmored_damage','Unarmoured'},{'armored_damage','Flak'},{'berserker_damage','Maniac'},{'super_armor_damage','Carapace'},{'other','Other'}})do
       local count=r.armour_categories[category[1]]
       if count then add(scope..' · Damage to '..category[2],string.format('%.0f (%d hits)',damage[category[1]]or 0,count))end
      end
     end
    end
   -- Psyker Peril (174, 176): rows weighted by Peril moved, in percentage points; the modifier's native value averaged over the Peril moved while it was active. Peril generation and
   -- passive quelling show the stat's change as is (-10% generation, -80% passive quelling); venting shows quell speed (+30% for a 0.7 vent-time multiplier).
   elseif event=='peril_gain'or event=='peril_quell'or event=='peril_vent'then
    local total,present=r.total or 0,r.present or 0
    add(label..' with this modifier active',string.format('%.1f%%',total>0 and present/total*100 or 0),label..string.format(' with this modifier active: %.1f of %.1f percentage points of Peril',present,total)..(total>0 and string.format(' (%.1f%%)',present/total*100)or '')..uncertainty(r))
    for key,v in pairs(r.effects or {})do if (v.present or 0)>0 then
     local average=v.sum/v.present*100;if key=='vent_warp_charge_speed'then average=0-average end
     local subject=key=='vent_warp_charge_speed'and 'Quell speed'or key=='warp_charge_dissipation_multiplier'and 'Passive quelling'or 'Peril generation'
     add('Average '..subject..' modifier while active',string.format('%+.1f%%',average))
    end end
   elseif event=='reload_time_saved'then
    local value=(r.known or 0)>0 and string.format('%.2f s',r.value_sum or 0)or 'Not observed'
    add('Estimated reload time saved',value,'Estimated reload time saved: '..value..uncertainty(r))
   elseif resource and r.host_only and (r.known or 0)==0 then add(resource[1],'Host Only Data',resource[1]..': recorded only when you host; in an online match the server applies it out of sight')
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
   elseif blitz_seen[event]then
   -- A combat ability's own counters (Chordclaw Strike) carry its name, never Blitz; older saves are named from the talent.
   elseif event=='blitz_damage'then blitz_seen[event]=true;local own=r.ability_attacks or ability_attacks[id];add(own and 'Reported '..own..' damage'or 'Reported Blitz damage',n(r.value_sum))
   elseif event=='blitz_hits'or event=='blitz_kills'then blitz_seen[event]=true;local own=r.ability_attacks or ability_attacks[id];add(own and own..(event=='blitz_hits'and ' hits'or ' kills')or (event=='blitz_hits'and 'Blitz hit events'or 'Blitz kills'),n(r.present))
   elseif event=='activation_time'then activation(r)
   elseif event=='extra_duration_hits'then add('Attacks in added duration',string.format('%d / %d',r.present or 0,r.total or 0))
   elseif event=='window_incoming'then add('Hits taken while active',string.format('%d / %d',r.present or 0,r.total or 0),'Hits taken while active: '..string.format('%d of %d',r.present or 0,r.total or 0)..uncertainty(r))
   elseif event=='extra_duration_time'and r.window_uptime then add('Time with buff active',string.format('%.1f%%',(r.total or 0)>0 and (r.present or 0)/r.total*100 or 0),string.format('Time with buff active: %.1f s of %.1f s',r.present or 0,r.total or 0)..uncertainty(r))
   elseif event=='extra_duration_time'then add('Added-duration time used',string.format('%.1f s',r.present or 0))
   elseif not r.observation and r.unit=='percentage_points'and (r.known or 0)>0 then
    add(event=='incoming'and 'Average damage reduction'or ('Average '..(event=='crit_check_ranged'and 'ranged'or 'melee')..' crit-chance bonus'),string.format('%+.2f%s',(r.value_sum or 0)/r.known,'%'))
   elseif not r.observation and next(r.effects or {})then
    for key,v in pairs(r.effects)do if names[key]and (v.known or 0)>0 then
     if event=='uptime'then
      -- a buff that never came up reads 0%, apart from one not measured; one up the whole time is left out, as a fixed buff always is
      -- a long-range bonus's seconds from before its uptime was read right say 0% whatever was up, so a match with any has no line
      local misread=(key=='damage_far'or key=='ranged_damage_far')and (r.far_known or 0)<v.known-1e-3
      if (v.present or 0)<v.known and not misread then add(key=='damage'and 'Buff uptime'or name_of(key,id)..' uptime',string.format('%.1f%%',v.present/v.known*100))end
      -- Movement speed (182): the average over the whole match, moving or not, then the stack figures for a buff that stacks.
      if key=='movement_speed'then
       local average=v.sum/v.known*100
       add('Average Movement Speed',string.format('%+.2f%%',average),'Average Movement Speed over the match, whether moving or not: '..string.format('%+.2f%%',average)..uncertainty(r))
       if (r.max_stacks or 0)>1 then
        stacks_time(r)
        if r.longest_zero then add('Longest at 0 stacks',string.format('%.1f s',r.longest_zero),'Longest unbroken time with no stacks: '..string.format('%.1f s',r.longest_zero))end
        if r.longest_max then add('Longest at max stacks',string.format('%.1f s',r.longest_max),'Longest unbroken time at the buff\'s maximum of '..r.max_stacks..' stacks: '..string.format('%.1f s',r.longest_max))end
       end
      end
     elseif key=='warp_charge_block_cost'then
      local paid=v.present or r.present or 0;add(names[key],string.format('%d / %d',paid,v.known),names[key]..string.format(': %d of %d',paid,v.known)..uncertainty(r))
     elseif not (event=='enemy_attacker'and key=='rending_multiplier')and key~='reload_speed'and not key:find('critical_strike_chance',1,true)then
      local average=v.sum/v.known*100
      if key:find('damage_taken',1,true)and not key:find('absorbed',1,true)or key:find('cost',1,true)or key=='warp_charge_amount'then average=0-average end
      local subject=event=='enemy_target'and key=='rending_multiplier'and 'Brittleness'or key=='damage'and 'damage bonus'or name_of(key,id)
      local scope=(event=='enemy_target'or event=='enemy_attacker')and (r.scope=='ally'and 'Team · 'or 'Player · ')or ''
      local metric=scope..'Average '..subject..(plain_scope[key]and ''or ' ('..label:lower()..')')
      add(metric,string.format('%+.2f%%',average),metric..string.format(': %+.2f%%',average)..uncertainty(r))
     end
    end end
   -- a presence-only buff's raw trigger, refresh and stack events are diagnostics, as every other buff's are, and a client never sees the triggers
   elseif r.observation=='presence_only'then if event~='trigger'and event~='refresh'and event~='stacks_applied'then local d,f,line=summary(r);add(d,f,line..'; buff presence only, its value is not read')end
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
   if event=='ability_use'then local d,f,line=summary(r);add(d,f,line)
   elseif event=='activation_time'then activation(r)
   elseif event=='uptime'and (r.known or 0)>0 then
    add('Rampage uptime',string.format('%.1f%%',(r.present or 0)/r.known*100),string.format('Rampage uptime: %.1f / %.1f seconds (%.1f%%)',r.present or 0,r.known,(r.present or 0)/r.known*100)..uncertainty(r))
   elseif event=='impact'then
    stat(r,'melee_power_level_modifier','Average melee Strength');stat(r,'melee_attack_speed','Average melee attack speed');stat(r,'max_hit_mass_attack_modifier','Average cleave bonus')
   elseif event=='incoming'then
    local v=r.effects and r.effects.damage_taken_multiplier
    if v and (v.known or 0)>0 then add('Average damage reduction on incoming hits',string.format('%.2f%%',0-v.sum/v.known*100),'Rampage average damage reduction on incoming hits: '..string.format('%.2f%%',0-v.sum/v.known*100)..uncertainty(r))end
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
    -- percentage_points rows are rule rows in matches saved before the rule layer was retired
    local average=r.unit=='percentage_points'and (r.value_sum or 0)/r.known or v and v.known>0 and 0-v.sum/v.known*100
    if average then add('Average damage reduction on incoming hits',string.format('%.2f%%',average),'Average damage reduction on incoming hits: '..string.format('%.2f%%',average)..uncertainty(r))end
   end
  elseif id=='cryptic_chordclaw'then
  elseif id=='cryptic_chordclaw_consecutive_bonus'then
   if event=='claw_stacks'then
    local b=r.buckets or {}
    for level=1,3 do add(string.format('Chordclaw hits at %d stack%s',level,level>1 and 's'or ''),n(b[tostring(level)]))end
    if (b['0']or 0)>0 then add('Chordclaw hits without stacks',n(b['0']))end
    if (r.unreadable or 0)>0 and (r.total or 0)>0 then add('Stack count unreadable',string.format('%d of %d hits',r.unreadable,r.total))end
   end
  else
   if event=='crit_check'and (r.known or 0)>0 then
    add('Average melee crit-chance bonus',string.format('%+.2f percentage points',(r.value_sum or 0)/r.known),string.format('Average crit-chance gain: +%.2f%% across %d melee crit checks',(r.value_sum or 0)/r.known,r.known)..uncertainty(r))
   elseif event=='impact'and shred(entry)then stacks(r)end
  end
 end
 -- Chordclaw Strike: its own counters, then each attack type's reported damage per hit. The bonus rows are left out: its buff lasts the whole claw window, so every claw attack has it.
 -- An attack type a loadout cannot make (Axial Slash's swipe, Probing Strikes' stabs) has no hits and no line.
 if id=='cryptic_chordclaw'then
  local by={};for _,entry in ipairs(list)do if not by[entry.row.event]then by[entry.row.event]=entry.row end end
  if by.ability_use then local d,f,line=summary(by.ability_use);add(d,f,line)end
  if by.blitz_damage then add('Reported Chordclaw damage',n(by.blitz_damage.value_sum))end
  if by.blitz_hits then add('Chordclaw hits',n(by.blitz_hits.present))end
  if by.blitz_kills then add('Chordclaw kills',n(by.blitz_kills.present))end
  local function kind(label,...)
   local hits,known,damage,kills=0,0,0,0
   for _,event in ipairs({...})do local c=by[event];if c then hits=hits+(c.total or 0);known=known+(c.known or 0);damage=damage+(c.value_sum or 0);kills=kills+(c.present or 0)end end
   if hits==0 then return end
   local average=known>0 and n(damage/known)or 'Not observed'
   add(label..' · average damage per hit',average..string.format(' (%d hits)',hits),string.format('%s · average damage per hit: %s; %d hits, %s damage, %d kills',label,average,hits,n(damage),kills))
  end
  kind('Heavy','claw_latch','claw_rip');kind('Heavy latch','claw_latch');kind('Heavy rip','claw_rip')
  kind('Axial Slash swipe','claw_swipe');kind('Probing Strikes stabs','claw_stab')
 end
 return out
end
-- slot ('melee' or 'ranged') and trait (the saved item id) keep two weapons' blessings of one name apart
function A.lines(data,talent_id,blessing,slot,trait)
 local lines={}
 for _,r in ipairs(project(rows(data,talent_id,blessing,slot,trait),talent_id))do lines[#lines+1]=r.line end
 if #lines>0 then return table.concat(lines,'\n')end
end
-- tree is one tree or a list of them, a Hive Scum's Stimm Lab beside the talents
function A.report(data,tree)
 local report={rows={},ignored={}}
 local excluded={}
 for _,entry in ipairs(type(data)=="table"and data.audit or {})do if entry.status=="excluded_scope"or entry.status=="excluded_toughness"or entry.status=="loadout_context"or entry.status=="excluded"then excluded[entry.id]=true end end
 for _,t in ipairs(tree and tree.nodes and {tree}or tree or {})do for _,node in ipairs(t.nodes or {})do
  if excluded[node.talent]then report.ignored[node.name]=true end
  for _,entry in ipairs(project(rows(data,node.talent),node.talent))do
   report.rows[#report.rows+1]={node=node.name,detail=entry.detail,figure=entry.figure,extra=entry.line,main=entry.main}
  end
 end end
 return report
end
local function min(a,b)if a<b then return a end;return b end
local function max(a,b)if a>b then return a end;return b end
local function abs(a)if a<0 then return -a end;return a end
-- What Your Talents Did's Spreadsheet and Coverage read each row apart: its figure, its measure, its uncertainty, a count out of a total, a percent, a bare count
local function trim(s)return (tostring(s or ""):gsub("^%s+",""):gsub("%s+$",""))end
local function out_of(s)
 local a,b,rest=s:match("^(%d+%.?%d*) / (%d+%.?%d*)(.*)$");if not a then a,b,rest=s:match("^(%d+%.?%d*) of (%d+%.?%d*)(.*)$")end
 return tonumber(a),tonumber(b),rest
end
function A.parse(x)
 local fig,detail,extra=tostring(x.figure or ""),tostring(x.detail or ""),tostring(x.extra or x.detail or "")
 -- Quick and Deadly by distance: the hits that got any bonus out of every hit, the split in the row's text
 local full,reduced=fig:match("^(%d+) full / (%d+) reduced$");local far,off=extra:match("(%d+) out of range; (%d+) buff inactive")
 if full and far then local got=full+reduced;fig=got.." of "..(got+far+off);detail=detail:gsub(" bonus by distance$"," hits with the bonus")end
 local p={fig=fig,detail=detail,extra=extra,unc=extra:match(";%s*([<>]?%d+[%.%d]*%%) uncertainty")}
 local a,b,rest=out_of(fig);if a then p.share={a=a,b=b,f=b>0 and min(1,a/b)or 0,secs=rest:sub(1,2)==" s"}end
 p.pct=tonumber(fig:match("^([+-]?%d+%.?%d*)%%"))
 if fig:match("^%d+%.?%d*$")then p.count=tonumber(fig)end
 return p
end
-- a count out of a total as its percent, "12 / 40" reading 30.0%; anything else as it is
local function fraction(f)
 local s=trim(f);local a,b,rest=s:match("^(%d[%d,]*)%s*/%s*(%d[%d,]*)(.*)$");if not a then a,b,rest=s:match("^(%d[%d,]*)%s*of%s*(%d[%d,]*)(.*)$")end
 if not a then return end;return tonumber((a:gsub(",",""))),tonumber((b:gsub(",",""))),rest
end
function A.fig_pct(f)
 local a,b,rest=fraction(f);local given=rest and rest:match("^%s*%(([%d.]+)%%%)$")
 if not a or not (rest==""or given)or not b or b==0 then return tostring(f or "")end
 return (given or string.format("%.1f",100*a/b)).."%"
end
local function frac_pct(f)local a,b=fraction(f);if a and b and b>0 then return 100*a/b end end
-- the counts out of a total in the opened row's text carry their percent, as the Result column shows it
function A.with_pct(v)
 v=tostring(v)
 for _,sep in ipairs({" / "," of "})do
  local out,at="",1
  while true do
   local s,e,a,b=v:find("(%d[%d,]*)"..sep:gsub("/","%%/").."(%d[%d,]*)",at)
   if not s then break end
   local after=v:sub(e+1,e+2);local x,y=tonumber((a:gsub(",",""))),tonumber((b:gsub(",","")))
   out=out..v:sub(at,e)
   local decimal=v:sub(s-1,s-1):match("[%d.]")or v:sub(e+1,e+2):match("^%.%d")
   if not decimal and after~=" s"and after~=" ("and y and y>0 then out=out..string.format(" (%.1f%%)",100*x/y)end
   at=e+1
  end
  v=out..v:sub(at)
 end
 return v
end
-- Quick and Deadly's split reads first as its hits with the bonus
function A.qd_line(v)
 local out={}
 for l in (tostring(v).."\n"):gmatch("([^\n]*)\n")do
  local who,full,reduced,far,off=l:match("^(%w+) hits with buff active: (%d+) full bonus[^;]*; (%d+) reduced bonus[^;]*; (%d+) out of range; (%d+) buff inactive")
  if who then out[#out+1]=who.." hits with the bonus: "..(full+reduced).." of "..(full+reduced+far+off)end
  out[#out+1]=l
 end
 return table.concat(out,"\n")
end
-- the Stimm Lab is on or off as one, so its picked nodes' lines add up into one block: percents summed, an uptime and a count the largest; nil with nothing measured on it
function A.stimm_sum(rows,ids)
 local sum,order={},{}
 for _,x in ipairs(rows or {})do if ids[x.node]then
  local line=tostring(x.extra or x.detail or "");local at=line:find(": ",1,true)
  if at then local label=line:sub(1,at-1);local v=trim((line:sub(at+2):match("^[^;]*")))
   if not sum[label]then sum[label]={raw=v};order[#order+1]=label end
   local e=sum[label];local pm=v:match("^([+-]?%d+%.?%d*)%%$");local a,sep,b=v:match("^(%d+) (%S+) (%d+)$")
   if pm and label:find(" uptime$")then e.up=max(e.up or 0,tonumber(pm))
   elseif pm then e.pct=(e.pct or 0)+tonumber(pm)
   elseif a and (sep=="/"or sep=="of")then a,b=tonumber(a),tonumber(b)
    if not e.a or a>e.a or a==e.a and b>e.b then e.a,e.b,e.sep=a,b,sep end
   end
  end
 end end
 if #order==0 then return end
 local lines={}
 for _,label in ipairs(order)do local e=sum[label]
  local v=e.pct and (e.pct>=0 and "+"or "")..string.format("%.2f%%",e.pct)or e.up and string.format("%.1f%%",e.up)or e.a and e.a.." "..e.sep.." "..e.b or e.raw
  lines[#lines+1]={label=label,pct=e.pct,a=e.a,b=e.b,value=v,line=label..": "..v}
 end
 return lines
end
-- the Spreadsheet's rows: items={{name=,kind=,node=,stimm=,rs={rows}}}, then each blessing line its own row, blessings={{slot=,name=,lines=}}
local function result(p)
 local f=frac_pct(p.fig);if f then return f end;if p.pct then return p.pct end
 -- a count with its percent after it sorts by the percent: "5234 (61.2%)", "12 (+4.0% on swings it could change)"
 local after=p.fig:match("^%s*[%d.,]+%s*%(([+-]?%d+%.?%d*)%%");if after then return tonumber(after)end
 return tonumber(p.fig:gsub(",",""):match("^%s*([+-]?%d+%.?%d*)")or p.fig:gsub(",",""):match("^%s*([+-]?%.%d+)"))
end
local function group(p)
 if frac_pct(p.fig)or p.fig:find("%",1,true)or p.pct then return 0 end
 return p.fig:match("%d%s*s$")and 1 or 2
end
function A.table_rows(items,blessings)
 local all={}
 local function add(o,x)local p=A.parse(x)
  o.i=#all+1;o.measure=p.detail:gsub("^Player · ","");o.fig=p.fig;o.num=result(p);o.grp=group(p);o.unc=p.unc;o.extra=p.extra
  all[#all+1]=o
 end
 for _,it in ipairs(items or {})do for _,x in ipairs(it.rs or {})do add({node=it.node,name=it.name,kind=it.kind,sum=it.stimm},x)end end
 for _,b in ipairs(blessings or {})do
  for l in (tostring(b.lines or "").."\n"):gmatch("([^\n]*)\n")do local at=l:find(": ",1,true)
   -- a percent followed by words keeps just the percent, to fit the Result column
   if at then local fig=trim((l:sub(at+2):match("^[^;]*")));fig=fig:match("^([+-]?%d+%.?%d*%%) %a")or fig
    add({bless=b,name=b.name,kind="Blessing"},{detail=l:sub(1,at-1),figure=fig,extra=l})end
  end
 end
 return all
end
-- text columns run A to Z, numbers largest first; a blank sorts last either way, and Result keeps percents, then seconds, then plain counts apart
function A.sort_rows(list,k,dir)
 table.sort(list,function(a,b)
  local x,y=a[k],b[k];local ex,ey=x==nil or x=="",y==nil or y==""
  if ex or ey then if ex and ey then return a.i<b.i end;return ey end
  if k=="num"and a.grp~=b.grp then return a.grp<b.grp end
  local c
  if type(x)=="string"or type(y)=="string"then x,y=tostring(x),tostring(y);local lx,ly=x:lower(),y:lower()
   c=lx<ly and -1 or lx>ly and 1 or x>y and -1 or x<y and 1 or 0
  else c=x<y and -1 or x>y and 1 or 0 end
  if c~=0 then return dir*c<0 end
  return a.i<b.i
 end)
 return list
end
-- a Stimm line's stat: "Average Strength per connected melee attack" is Strength
local function stimm_stat(l)
 local s=tostring(l):gsub("^[Aa][Vv][Ee][Rr][Aa][Gg][Ee]%s+","")
 local cut=#s+1;for _,sep in ipairs({" per "," bonus "," ("})do local at=s:find(sep,1,true);if at and at<cut then cut=at end end
 return (trim(s:sub(1,cut-1)):gsub("%f[%w]%w",string.upper))
end
local function bonus_text(v)return (v>0 and "+"or "")..string.format("%.2f%%",v)end
-- Coverage: a talent's main count out of a total, or with none marked its first (not seconds), and its first signed or average percent, the Stimm Lab's from its summed block
function A.coverage(items,stimm)
 local share,bonus={},{}
 for _,it in ipairs(items or {})do if not it.stimm then
  local a,b;local rank=0
  for _,x in ipairs(it.rs or {})do local fig=tostring(x.figure or "")
   local n,d,rest=out_of(fig)
   if n and (not a or (x.main or 0)>rank)and (rest==""or rest:match("^ %(([%d.]+)%%%)$"))then a={n,d};rank=x.main or 0 end
   local p=fig:match("^([+-]?%d+%.?%d*)%%$");local avg=fig:match("^([+-]?%d+%.?%d*)%% average$")
   if not b and (p and p:match("^[+-]")or avg)then b=tonumber(p or avg)end
  end
  if a then share[#share+1]={key=it.node,node=it.node,name=it.name,v=a[2]>0 and a[1]/a[2]or 0,text=A.fig_pct(a[1].." / "..a[2]),count=a[1].." / "..a[2]}end
  if b then bonus[#bonus+1]={key=it.node,node=it.node,name=it.name,v=b,text=bonus_text(b)}end
 end end
 if stimm then
  local sh;for _,l in ipairs(stimm.lines)do if l.a and l.label:lower():find("^attacks with bonus")then sh=sh or l end end
  if not sh then for _,l in ipairs(stimm.lines)do if l.a then sh=sh or l end end end
  if sh then share[#share+1]={key="stimm",node=stimm.node,name="Stimm Lab",v=(sh.b or 0)>0 and sh.a/sh.b or 0,text=A.fig_pct(sh.a.." / "..sh.b),count=sh.a.." / "..sh.b,extra=sh.line}end
  local pcts={};for _,l in ipairs(stimm.lines)do if l.pct then pcts[#pcts+1]=l end end
  for _,l in ipairs(pcts)do bonus[#bonus+1]={key="stimm",node=stimm.node,name=#pcts>1 and "Stimm Lab · "..stimm_stat(l.label)or "Stimm Lab",v=l.pct,text=bonus_text(l.pct),extra=l.line}end
 end
 for i,x in ipairs(share)do x.i=i end;for i,x in ipairs(bonus)do x.i=i end
 table.sort(share,function(x,y)if x.v~=y.v then return x.v>y.v end;return x.i<y.i end)
 table.sort(bonus,function(x,y)local ax,ay=abs(x.v),abs(y.v);if ax~=ay then return ax>ay end;return x.i<y.i end)
 return share,bonus
end
return A
