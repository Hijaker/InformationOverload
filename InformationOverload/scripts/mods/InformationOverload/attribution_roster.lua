-- Compile only selectable, equipped talents and actual equipped item traits.
return function(Buffs,Traits,Sources,Effects,Overrides,StimmSettings,Scope,Names)
 local R={};local by_rule,by_talent={},{}
 for buff,source in pairs(Sources)do
  for _,rule in ipairs(source.rules or {})do by_rule[rule]=by_rule[rule]or {};by_rule[rule][buff]=true end
  for _,id in ipairs(source.talents or {})do by_talent[id]=by_talent[id]or {};by_talent[id][buff]=true end
 end
 -- Referenced children can be temporarily applied even when their own stat map is constant.
 local applied={}
 for _,source in pairs(Sources)do for _,child in ipairs(source.links or {})do applied[child]=true end end
 local function constant(template,name,stat)
  if applied[name]or template.conditional_func or template.duration or template.max_stacks and template.max_stacks>1 or template.stack_offset then return false end
  if type(template.stat_buffs)~='table'or type(template.stat_buffs[stat])~='number'then return false end
  local function contains(t)
   if t[stat]~=nil then return true end
   for key,v in pairs(t)do if type(key)=='number'and type(v)=='table'and contains(v)then return true end end
   return false
  end
  if template.stat_buff_multiplier or type(template.stat_buff_multipliers)=='table'and template.stat_buff_multipliers[stat]~=nil then return false end
  for field,value in pairs(template)do
   if field~='stat_buffs'and type(field)=='string'and field:match('stat_buffs$')and type(value)=='table'and contains(value)then return false end
  end
  return true
 end
 local blitz_ids={psyker_brain_burst_improved='brain_burst',psyker_smite_on_hit='brain_burst',psyker_grenade_chain_lightning='smite',psyker_grenade_throwing_knives='assail',zealot_shock_grenade='stun',zealot_improved_stun_grenade='stun',zealot_flame_grenade='fire',zealot_throwing_knives='knives',veteran_frag_grenade='frag',veteran_grenade_apply_bleed='frag',veteran_krak_grenade='krak',veteran_smoke_grenade='smoke',ogryn_grenade_frag='ogryn_frag',ogryn_box_explodes='ogryn_box',ogryn_grenade_friend_rock='rock',adamant_grenade_improved='adamant_grenade',adamant_shock_mine='shock_mine',adamant_whistle='whistle',cryptic_grenade_ability_arc_grenade='arc',cryptic_chordclaw='chordclaw',broker_blitz_missile_launcher='missile',broker_blitz_tox_grenade='tox_grenade',broker_blitz_flash_grenade_improved='flash',dauntless_ability_whip='whip',dauntless_ability_holy_grenade='holy_grenade',dauntless_ability_holy_grenade_condemning='holy_grenade'}
 local function strings(value,out,seen)
  if type(value)=="string"then if Buffs[value]then out[value]=true end;return end
  if type(value)~="table"or seen[value]then return end;seen[value]=true
  for k,v in pairs(value)do if type(k)=="string"and Buffs[k]then out[k]=true end;strings(v,out,seen)end
 end
 local function add_roots(value,out)strings(value,out,{})end
 local function stat_fields(template,out)
  local function visit(t)
   for key,value in pairs(t)do if type(key)=='number'and type(value)=='table'then visit(value)elseif type(key)=='string'then out[key]=true end end
  end
  for field,value in pairs(template)do if type(field)=='string'and field:match('stat_buffs$')and type(value)=='table'then visit(value)end end
 end
 -- a blessing's rank gives its own conditional, proc or lerped stats in place of the template's, as Buff.update_stat_buffs reads them;
 -- its plain stat_buffs only sets the value of a stat the template already has, so it names none
 local function buff_stats(name,ranks)
  local template=Buffs[name];local out,given,replaced={},{},{}
  for _,rank in pairs(type(ranks)=='table'and type(ranks[name])=='table'and ranks[name]or {})do if type(rank)=='table'then
   for field,value in pairs(rank)do if field~='stat_buffs'and type(value)=='table'then given[field]=true;stat_fields({[field]=value},out)end end
  end end
  for field,value in pairs(template)do stat_fields({[field]=value},given[field]and replaced or out)end
  for _,stat in ipairs((Sources[name]or {}).stats or {})do if not replaced[stat]then out[stat]=true end end
  return out
 end
 local function expand(roots,allowed,ranks)
  local result,stats,enemy={},{},{}
  local function visit(name)
   if result[name]or not Buffs[name]or allowed and not allowed[name]then return end;result[name]=true
   local source=Sources[name]or {};local template=Buffs[name]
   if source.enemy or name:find('debuff',1,true)or name=='increase_damage_received_while_staggered'then enemy[name]=true end
   for stat in pairs(buff_stats(name,ranks))do stats[stat]=true end
   local links={};add_roots(template,links)
   for _,n in ipairs(source.links or {})do links[n]=true end
   for n in pairs(links)do visit(n)end
  end
  for name in pairs(roots)do visit(name)end
  return result,stats,enemy
 end
 function R.compile(snapshot,definitions,selectable,items)
  local bindings,audit={},{}
  local function bind(id,name,group,definition,slot,trait)
   local override=Overrides and Overrides[id]or {}
   local function Kind(stat)if stat=='movement_speed'and not override.movement then return 'excluded'end;return Effects.kind(stat)end
   local stimm=StimmSettings and StimmSettings[id]and StimmSettings[id].buff_data
   local roots={};add_roots(definition,roots)
   for _,buff in ipairs(override.roots or {})do if Buffs[buff]then roots[buff]=true end end
   if stimm then roots.syringe_broker_buff=true;if Buffs.syringe_broker_buff_stimm_field then roots.syringe_broker_buff_stimm_field=true end;if stimm.buff_target then roots[stimm.buff_target]=true end end
   if Buffs[id]then roots[id]=true end
   -- Native equipped definitions take precedence over advisory related_talents metadata.
   -- Shared source generators can stamp the same related talent onto unrelated buffs.
   if not next(roots)then for buff in pairs(by_talent[id]or {})do roots[buff]=true end end
   local direct=next(roots)~=nil
   local function special(value)
    if type(value)=='string'then for buff in pairs(by_rule[value]or {})do roots[buff]=true end
    elseif type(value)=='table'then for _,v in pairs(value)do special(v)end end
   end
   if not direct then special(definition.special_rule)end
   local ranks=trait and definition.buffs;local templates,stats,enemy=expand(roots,override.only_templates,ranks);local kinds={};local non_toughness=false;local only_toughness=true
   for name in pairs(override.enemy_templates or {})do if templates[name]then enemy[name]=true end end
   -- a buff only another talent gives: without that talent, a live one is an ally's
   for buff,talent in pairs(override.needs_talent or {})do
    local taken=false;for _,t in ipairs(snapshot.talents or {})do if t.id==talent then taken=true end end
    if not taken then templates[buff]=nil end
   end
   for stat in pairs(stats)do if not stat:find('toughness',1,true)then only_toughness=false end;local kind=Kind(stat);if kind~="excluded"then non_toughness=true;kinds[kind]=true end end
   if stimm then
    stats={};for stat in pairs(stimm.stat_buffs or {})do stats[stat]=true end
    local target=stimm.buff_target and Buffs[stimm.buff_target]
    if stimm.buff_target then local _,target_stats=expand({[stimm.buff_target]=true});for stat in pairs(target_stats)do stats[stat]=true end end
    if target then for stat in pairs(target.stat_buffs or {})do stats[stat]=true end end
    non_toughness=false;for stat in pairs(stats)do if Kind(stat)~='excluded'then non_toughness=true end end
   end
   local ability=definition.player_ability and definition.player_ability.ability
   local ability_name=override.ability or ability and ability.name or definition.ability_name
   local constant_guarantee_ok=true
   if override.constant_guarantee then
    constant_guarantee_ok=false
    for n in pairs(templates)do for _,keyword in ipairs(Buffs[n].keywords or {})do if keyword=='guaranteed_melee_critical_strike'then constant_guarantee_ok=true end end end
   end
   local status=not constant_guarantee_ok and 'unmapped'or override.status or not next(templates)and not ability_name and not override.metric and not blitz_ids[id]and "unmapped"or not non_toughness and next(stats)and (only_toughness and "excluded_toughness"or "excluded_scope")or "experimental"
   -- an entry with no rule of its own whose stats all ask for the enemy's stagger state can't be read on a client (177), whatever weapon it comes on
   local reason=override.reason
   if status=='experimental'and non_toughness and not next(enemy)and not(Overrides and Overrides[id])then
    local stagger=true;for stat in pairs(stats)do if Kind(stat)~='excluded'and not Effects.stagger_state(stat)then stagger=false end end
    if stagger then status='deferred';reason='Stagger state is server-only (177).'end
   end
   if Scope and (Scope.excluded[id]or Scope.applications[id])then status='excluded_scope'end
   if Scope and Scope.context[id]then status='loadout_context'end
   audit[#audit+1]={id=id,name=name,group=group,status=status,slot=slot,trait_id=trait,reason=reason}
   if status~="experimental"then return end
   for stat in pairs(stats)do if Kind(stat)=='excluded'then stats[stat]=nil end end
   local enemy_stats,own_stats={},{};local actions={}
   kinds={}
   for n in pairs(templates)do
    for _,method in ipairs((Sources[n]or {}).actions or {})do actions[method]=true end
    local destination=enemy[n]and enemy_stats or own_stats
    for stat in pairs(buff_stats(n,ranks))do if Kind(stat)~='excluded'then destination[stat]=true end end
   end
   if stimm then own_stats={};enemy_stats={};for stat in pairs(stats)do if Kind(stat)~='excluded'then own_stats[stat]=true end end end
   if override.owned_stats then
    for stat in pairs(stats)do if not override.owned_stats[stat]and not(override.movement and stat=='movement_speed')then stats[stat]=nil end end
    for stat in pairs(own_stats)do if not override.owned_stats[stat]and not(override.movement and stat=='movement_speed')then own_stats[stat]=nil end end
    for stat in pairs(enemy_stats)do if not override.owned_stats[stat]and not(override.movement and stat=='movement_speed')then enemy_stats[stat]=nil end end
   end
   for stat in pairs(own_stats)do kinds[Kind(stat)]=true end
   if override.resource or override.window then stats={};own_stats={};enemy_stats={};kinds={}end
   local has_resources=false
   for method in pairs(actions)do if method:find('^Stamina%.add')or method:find('^WarpCharge%.decrease')or method:find('^Health%.add')or method:find('^Ammo%.')or method:find('^restore_ability_')or method=='reduce_permanent_damage'then has_resources=true end end
   if stimm then has_resources=false;for _,method in ipairs((Sources[stimm.buff_target]or {}).actions or {})do if method:find('^Stamina%.add')or method:find('^WarpCharge%.decrease')or method:find('^Health%.add')or method=='restore_ability_resource'or method=='reduce_permanent_damage'then has_resources=true end end end
   local heals={};local function heal(method)if method:find('^Health%.add')or method=='add_heal'then heals.health=true elseif method=='reduce_permanent_damage'then heals.corruption=true end end
   if stimm then for _,method in ipairs((Sources[stimm.buff_target]or {}).actions or {})do heal(method)end else for method in pairs(actions)do heal(method)end end
   if status=='experimental'and not non_toughness and not ability_name and not override.window and not override.resource and not override.metric and not blitz_ids[id]and not has_resources then
    local recovery=false;for method in pairs(actions)do if method:find('^Toughness%.')then recovery=true end end
    if recovery then audit[#audit].status='excluded_toughness';return end
   end
   local relevance={out={},['in']={}};local fixed={}
   if not stimm and not override.window and not override.resource and not override.metric then
    for stat in pairs(own_stats)do
     local fixed_stat=true;local found=false
     for n in pairs(templates)do
      local fields={};stat_fields(Buffs[n],fields)
      -- override.transient: buffs a proximity job adds and removes, which carry no duration (Inspiring Recitation, Nuncio-Aquila, 158).
      if fields[stat]then found=true;if enemy[n]or override.transient and override.transient[n]or not constant(Buffs[n],n,stat)then fixed_stat=false end end
     end
     local kind=Kind(stat)
     -- Reload/support retain the measured time saved, rather than displaying their fixed rate.
     if found and fixed_stat and kind~='reload'and kind~='support'and kind~='swap'then
      local mode=Effects.relevance(stat)
      if mode then relevance[kind=='in'and 'in'or 'out'][stat]=mode end
      if mode or Effects.fixed_unconditional(stat)then fixed[stat]=true;own_stats[stat]=nil;stats[stat]=nil end
     end
    end
    kinds={};for stat in pairs(own_stats)do kinds[Kind(stat)]=true end
    if next(relevance.out)then kinds.out=true end;if next(relevance['in'])then kinds['in']=true end
    if next(fixed)and not next(own_stats)and not next(enemy_stats)and not next(relevance.out)and not next(relevance['in'])and not ability_name and not override.perfect_blocks and not blitz_ids[id]and not has_resources then
     audit[#audit].status='loadout_context';return
    end
   end
   -- the higher chance is the talent's only while the game's own template rolls it
   local gain=override.gain_share
   if gain and gain.template then
    local handlers=(Buffs[gain.template]or {}).specific_proc_func
    if not(handlers and handlers[gain.event])then gain={chance=gain.base,base=gain.base,mixed=gain.mixed}end
   end
   -- A no-stat proc is observed as a trigger, never as permanent parent-buff benefit.
   bindings[#bindings+1]={id=id,name=name,group=group,slot=slot,trait_id=trait,templates=templates,enemy_coverage=override.enemy_coverage,health_damage_coverage=override.health_damage_coverage,connected_strength=override.connected_strength,ability_attacks=override.ability_attacks,claw_stacks=override.claw_stacks,connected_stat=override.connected_stat,impact_bonus=override.impact_bonus,own_stack=override.own_stack,own_marks=override.own_marks,hit_strength=override.hit_strength,heat_bonus=override.heat_bonus,penetration=override.penetration,penetration_infinite=override.penetration_infinite,stack_time=override.stack_time,charge_bonus=override.charge_bonus,activation_bonus=override.activation_bonus,wind_slash=override.wind_slash,ammo_saved=override.ammo_saved,special_reach=override.special_reach,cleave_bonus=override.cleave_bonus,cleave_consumption=override.cleave_consumption,cleave_bypass=override.cleave_bypass,cleave_unstoppable=override.cleave_unstoppable,cleave_refund=override.cleave_refund,reload_bonus=override.reload_bonus,block_coverage=override.block_coverage,strength_attack_type=override.strength_attack_type,crit_bonus=override.crit_bonus,lucky_bonus=override.lucky_bonus,crit_any_melee=override.crit_any_melee,relevance=relevance,relevance_only=not next(own_stats)and not next(enemy_stats)and (next(relevance.out)~=nil or next(relevance['in'])~=nil)and not ability_name and not has_resources and not override.metric and not override.perfect_blocks,stats=stats,kinds=kinds,enemy=enemy,enemy_stats=enemy_stats,own_stats=own_stats,observation=override.observation or not override.owned_stats and not direct and next(templates)and 'linked_state'or nil,ability_name=ability_name,metric=override.metric,out_of_melee=override.out_of_melee,blitz=blitz_ids[id],uptime=override.uptime,perfect_blocks=override.perfect_blocks,guaranteed=override.guaranteed,constant_guarantee=override.constant_guarantee,window=override.window,resource=override.resource,proc_resource=override.proc_resource,server_only=override.server_only,resource_update=override.resource_update,actions=actions,has_resources=has_resources,heals=heals,stimm=stimm,warp=override.warp,stack_changes=override.stack_changes,next_attack=override.next_attack,next_attack_trigger=override.next_attack_trigger,gain_share=gain}
   if override.movement then
    -- Movement speed (182): the buff's own ceiling, for the longest-at-max figure
    local nb=bindings[#bindings];nb.movement=true
    for tname in pairs(templates)do local v=Buffs[tname]and Buffs[tname].max_stacks;if type(v)=='number'and v>(nb.max_stacks or 0)then nb.max_stacks=v end end
   end
   if override.components then
    local whole=table.remove(bindings);local parts={};local complete=true
    for _,component in ipairs(override.components)do
     local part={};for k,v in pairs(whole)do part[k]=v end
     part.strength_attack_type=component.strength_attack_type or whole.strength_attack_type;part.component=component.id;part.crit_bonus=component.crit_bonus;part.critical_damage=component.critical_damage;part.ammo_return=component.ammo_return;part.connected_stat=component.connected_stat or whole.connected_stat;part.cleave_bonus=component.cleave_bonus;if component.templates then local t={};for k in pairs(component.templates)do if whole.templates[k]then t[k]=true end end;part.templates=t end
     if component.connected_strength~=nil then part.connected_strength=component.connected_strength;if not component.connected_strength then part.connected_stat=component.connected_stat end elseif part.crit_bonus or part.critical_damage or component.cleave_bonus or component.window then part.connected_strength=nil;part.connected_stat=nil end;part.window=component.window
     -- A component may carry its own enemy coverage or penetration reference (158); false clears the whole binding's.
     if component.enemy_coverage~=nil then part.enemy_coverage=component.enemy_coverage or nil end
     if component.penetration~=nil then part.penetration=component.penetration or nil end
     -- Malefic Momentum (168): warp=true counts a component on warp hits only, warp=false on non-warp hits only.
     if component.warp~=nil then part.warp=component.warp end
     -- a component's impact_bonus and cleave_bonus are its own (Backstabber's backstab and flanking coverage, 163); the whole binding's never pass down
     part.impact_bonus=component.impact_bonus or nil
     part.stats={};part.own_stats={};part.enemy_stats={};part.kinds={}
     for stat in pairs(component.stats or {})do if whole.own_stats[stat]then part.stats[stat]=true;part.own_stats[stat]=true;part.kinds[Kind(stat)]=true else complete=false end end
     if next(part.stats)or (component.window or component.enemy_coverage)and not next(component.stats or {})then parts[#parts+1]=part else complete=false end
    end
    if complete then for _,part in ipairs(parts)do bindings[#bindings+1]=part end
    else audit[#audit].status='unmapped';audit[#audit].reason='Missing declared mixed effect component.'end
   end
  end
  for _,talent in ipairs(snapshot.talents or {})do
   if talent.id and selectable[talent.id]and definitions[talent.id]then bind(talent.id,talent.name,'talents',definitions[talent.id])end
  end
  for _,slot in ipairs({'melee','ranged'})do for _,ref in ipairs(snapshot[slot..'_traits']or {})do
   local item=items and items[ref.id];local key=item and item.trait
   if key and Traits[key]then
    local name=ref.name or item.display_name or key
    local labels=Names and Names(snapshot[slot..'_blessings'])or {}
    local i=1;for j,r in ipairs(snapshot[slot..'_traits'])do if r==ref then i=j;break end end
    name=labels[i]and labels[i]:gsub(' [IV]+$','')or name;bind(key,name,'blessings',Traits[key],slot,ref.id)
   else audit[#audit+1]={id=ref.id,name=ref.name or ref.id,group='blessings',slot=slot,status='unmapped'}end
  end end
  return bindings,audit
 end
 return R
end
