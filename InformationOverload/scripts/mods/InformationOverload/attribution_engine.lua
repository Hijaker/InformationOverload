-- Loadout-wide reductions over shared buff reads. No raw hit log or damage calculator.
return function(options,reader,settings,roster,effects)
 local G={};local bindings,by_template={},{};local coverage_bindings={out={},['in']={}};local run,own,loadout;local snapshot_bindings={{},{}};local now=0
 -- per-run scratch state, never written to the saved run table; reset_run starts it over
 local live_activations,stack_seen,killed,held,last_throw,last_melee_in,multi_hit_end={},{}
 local move_runs={}
 local critical_damage_bindings,guarantee_bindings,impact_bonus_bindings,reload_bindings,heat_bindings,cleave_bindings={},{},{},{},{},{}
 -- built at configure: each own snapshot mode's bindings, which flags any binding has, and each binding's enemy directions
 local mode_lists,special,skip_observe,has,cleave_has,enemy_dirs={generic={}},{},{},{},{},{}
 local own_snapshot_modes={penetration='penetration',charge='charge_bonus',activation='activation_bonus',strength='connected_strength',crit_bonus='crit_bonus',lucky='lucky_bonus',impact_bonus='impact_bonus',cleave_consumption='cleave_consumption'}
 -- bindings with one of these are read only by their own snapshot mode, and a finished buff no longer counts for them
 local special_flags={'penetration','stack_time','charge_bonus','activation_bonus','cleave_bonus','heat_bonus','connected_strength','crit_bonus','lucky_bonus','critical_damage','impact_bonus','hit_strength','reload_bonus','constant_guarantee'}
 -- G.observe leaves bindings with one of these to their own counters
 local observe_flags={'lucky_bonus','penetration','stack_time','charge_bonus','activation_bonus','wind_slash','ammo_saved','special_reach','cleave_bonus','heat_bonus','connected_strength','critical_damage','impact_bonus','reload_bonus','block_coverage','proc_resource','constant_guarantee','enemy_coverage','window','resource'}
 local want_flags={'crit_bonus','constant_guarantee','lucky_bonus','penetration_infinite','penetration','charge_bonus','activation_bonus','wind_slash','ammo_saved','block_coverage'}
 local cleave_flags={'cleave_refund','cleave_unstoppable','cleave_bypass','cleave_consumption'}
 local function any_flag(b,flags)for _,flag in ipairs(flags)do if b[flag]then return true end end;return false end
 local relevance_modes={"enemy","armour"}
 -- Multi-category enemy restrictions keep each qualifying category (doc 01): the breed tags or hit stagger states their native predicates read, in display order.
 local enemy_category_tags={damage_vs_elites={'elite'},damage_vs_monsters={'monster'},damage_vs_ogryn_and_monsters={'ogryn','monster'},damage_vs_staggered={'staggered'},damage_vs_medium_staggered={'medium_staggered'},damage_vs_burning={'burning'},damage_vs_electrocuted={'electrocuted'},
  companion_damage_vs_elites={'elite'},companion_damage_vs_special={'special'}}
 local category_order={'elite','special','ogryn','monster','staggered','medium_staggered','burning','electrocuted'};local state_categories={staggered=true,medium_staggered=true,burning=true,electrocuted=true}
 local category_lists=setmetatable({},{__mode='k'})
 local function enemy_categories(restrictions)
  local list=category_lists[restrictions];if list~=nil then return list end
  local seen={};for stat,mode in pairs(restrictions)do if mode=='enemy'then for _,tag in ipairs(enemy_category_tags[stat]or {})do seen[tag]=true end end end
  list={};for _,tag in ipairs(category_order)do if seen[tag]then list[#list+1]=tag end end
  if #list<2 then list=false end;category_lists[restrictions]=list;return list
 end
 local armour_lists=setmetatable({},{__mode='k'})
 local function armour_categories(restrictions)
  local list=armour_lists[restrictions];if list~=nil then return list end
  list={};for stat,mode in pairs(restrictions)do if mode=='armour'then list[#list+1]=stat end end;table.sort(list)
  if #list<2 then list=false end;armour_lists[restrictions]=list;return list
 end
 local special_epoch=0
 local cleave_epoch=0
 local cleave_signature=''
 local provider_cache=setmetatable({},{__mode='k'})
 local man_keywords={critical_hit_infinite_cleave=true,critical_melee_hit_infinite_cleave=true,ranged_attack_infinite_cleave=true,melee_infinite_cleave=true}
 local bypass_fields={'keywords','conditional_keywords','proc_keywords','off_cooldown_keywords'}
 local refund_keywords={melee_infinite_cleave_on_headshot=true}
 local bypass_keywords={use_reduced_hit_mass=true,ignore_armor_aborts_attack=true,ignore_armor_aborts_attack_critical_strike=true,fully_charged_attacks_infinite_cleave=true,melee_infinite_cleave=true,melee_infinite_cleave_critical_strike=true}
 -- one walk over the live buffs: b's own instance (found), another template with one of the keywords (conflict), a buff with no template (missing)
 local function scan(list,b,keywords)
  local found,conflict,missing=false,false,false
  for _,buff in pairs(list)do if not buff._finished and not buff.__deleted then
   local name=buff._template_name or buff._template and buff._template.name
   if b.templates[name]then found=true else
    local template=buff._template
    if not template then missing=true else
     local by_set=provider_cache[template];if not by_set then by_set={};provider_cache[template]=by_set end
     local provider=by_set[keywords]
     if provider==nil then
      provider=false
      for _,field in ipairs(bypass_fields)do local values=template[field]
       if type(values)=='table'then for _,key in ipairs(values)do if keywords[key]then provider=true end end end
      end
      by_set[keywords]=provider
     end
     conflict=conflict or provider
    end
   end
  end end
  return found,conflict,missing
 end
 -- configure keeps a binding only while its part is on: Talents, or the Melee or Ranged Blessings of the weapon it is on
 local function enabled(b)
  if b.group=='talents'then return options:get('talents')~=false end
  if b.slot then return options:get(b.slot)~=false end
  return options:get('melee')~=false or options:get('ranged')~=false
 end
 local function enemy_route(b,direction,attack_type)
  if not next(b.enemy)then return false end
  local coverage=b.enemy_coverage
  if coverage then return coverage.direction==direction and (not coverage.attack_type or not attack_type or coverage.attack_type==attack_type)end
  local dirs=enemy_dirs[b];return dirs~=nil and dirs[direction]==true
 end
 -- an enemy stat the enemy takes more from (or rending) acts on hits out; one it deals more with acts on hits in
 local function stat_dirs(b)
  local dirs={out=false,['in']=false}
  for stat in pairs(b.enemy_stats)do local kind=effects.kind(stat)
   if kind=='in'or stat=='rending_multiplier'then dirs.out=true elseif kind=='out'then dirs['in']=true end
  end
  return dirs
 end
 local function binding_key(b)return b.group..'/'..b.id..'/'..tostring(b.slot or '')..(b.component and '/'..b.component or '')end
 -- Server-only next-attack buffs (4, 5): a client's copy stays until the server's removal arrives, so the first local shot or sweep finish
 -- ends it here. After a local trigger, attacks before its copy appears are unknown.
 local consumed,unsure,appeared,waits,proc_wants=setmetatable({},{__mode='k'}),setmetatable({},{__mode='k'}),{},{},{}
 local function appear(b,buff)
  local seen=appeared[b.key];if not seen then seen=setmetatable({},{__mode='k'});appeared[b.key]=seen end
  if seen[buff]then return end;seen[buff]=true
  local wait=waits[b.key];waits[b.key]=nil
  if wait=='spent'then consumed[buff]=true elseif wait=='unsure'then unsure[buff]=true end
 end
 local function next_attack_reset()consumed,unsure,appeared,waits,proc_wants=setmetatable({},{__mode='k'}),setmetatable({},{__mode='k'}),{},{},{}end
 function G.time(t)now=t or now end
 local close_activation
 -- an activation still running is closed into the run it began in, unless the same run and unit keep its binding
 local function flush_activations(keep)
  local live=live_activations;live_activations={}
  for _,b in ipairs(bindings)do local entry=live[b.key];if entry then live[b.key]=nil
   if keep and keep[b.key]then live_activations[b.key]=entry elseif run and b.window and b.window.activation then close_activation(b,entry)end
  end end
 end
 local function reset_run()killed=setmetatable({},{__mode='k'});held={};last_throw={};last_melee_in=nil;multi_hit_end=nil end
 reset_run()
 -- a kill counts once per enemy; a reused handle is a new unit_data extension, as the runtime's Hyper-Critical check keys it
 local function new_kill(target,result)
  if result~='died'then return false end
  local key=target and ScriptUnit.has_extension(target,'unit_data_system')or target
  if key==nil then return true end
  if killed[key]then return false end
  killed[key]=true;return true
 end
 -- the report just made, so the blitz call for the same hit reuses its kill check
 local report_target,report_kill
 local function clear_lists()cleave_bindings={};heat_bindings={};critical_damage_bindings={};guarantee_bindings={};impact_bonus_bindings={};reload_bindings={};mode_lists={generic={}};special={};skip_observe={};has={};cleave_has={};enemy_dirs={}end
 function G.detach()flush_activations();stack_seen={};move_runs={};reset_run();next_attack_reset();special_epoch=special_epoch+1;clear_lists();report_target,report_kill=nil,nil;run=nil;own=nil;loadout=nil;bindings={};by_template={};snapshot_bindings={{},{}};coverage_bindings={out={},['in']={}}end
 -- closes every running activation into the run now, as a finished mission is saved, and holds each until its window ends so it is not counted again
 function G.flush()
  if not run then return end
  for _,b in ipairs(bindings)do local entry=live_activations[b.key];if entry then live_activations[b.key]=nil;held[b.key]=true;close_activation(b,entry)end end
 end
 function G.configure(session,snapshot,definitions,selectable,items,unit)
  special_epoch=special_epoch+1
  local cleave_context_changed=run~=session or own~=unit
  local same=run==session and own==unit;local new_run=run~=session
  local all,audit=roster.compile(snapshot,definitions,selectable,items);local kept={}
  if same then for _,b in ipairs(all)do if b.window and b.window.activation and enabled(b)then kept[binding_key(b)]=true end end end
  flush_activations(kept);stack_seen={};move_runs={};if new_run then reset_run()end
  run,own,loadout=session,unit,snapshot;run.audit=audit;bindings={}
  clear_lists()
  for _,b in ipairs(all)do
   local dirs=stat_dirs(b)
   -- a binding is kept while something can measure it: a mechanism, a stat kind an event reads, an enemy stat or no stats at all
   local measurable
   if b.enemy_coverage then measurable=b.enemy_coverage.direction=='out'or b.enemy_coverage.direction=='in'
   else
    measurable=b.block_coverage or b.penetration or b.stack_time or b.charge_bonus or b.activation_bonus or b.wind_slash or b.ammo_saved or b.special_reach or b.cleave_bonus or b.heat_bonus or b.uptime or b.window or b.resource or b.ability_name or b.metric or b.perfect_blocks or not next(b.stats)or dirs.out or dirs['in']
     or b.kinds.out or b.kinds.crit or b.kinds.uptime or b.kinds.reload or b.kinds.swap or b.kinds.support or b.kinds.peril_gain or b.kinds.peril_quell or b.kinds.peril_vent or b.kinds['in']or b.kinds.block
   end
   if measurable and enabled(b)then bindings[#bindings+1]=b;enemy_dirs[b]=dirs end
  end
  by_template={};coverage_bindings={out={},['in']={}}
  next_attack_reset()
  for _,b in ipairs(bindings)do
   b.key=binding_key(b)
   special[b]=any_flag(b,special_flags);skip_observe[b]=any_flag(b,observe_flags)
   for _,flag in ipairs(want_flags)do if b[flag]then has[flag]=true end end
   for event in pairs(b.next_attack or {})do proc_wants[event]=true end;for event in pairs(b.next_attack_trigger or {})do proc_wants[event]=true end
   if b.stats.damage_vs_nonthreat or b.relevance and b.relevance.out and b.relevance.out.damage_vs_nonthreat then has.nonthreat=true end
   if b.cleave_bonus then cleave_bindings[#cleave_bindings+1]=b;for _,flag in ipairs(cleave_flags)do if b[flag]then cleave_has[flag]=true end end end
   if b.heat_bonus then heat_bindings[#heat_bindings+1]=b end
   if b.kinds.reload and not b.observation then reload_bindings[#reload_bindings+1]=b end
   if b.impact_bonus then impact_bonus_bindings[#impact_bonus_bindings+1]=b end
   if b.critical_damage then critical_damage_bindings[#critical_damage_bindings+1]=b end
   if b.constant_guarantee then guarantee_bindings[#guarantee_bindings+1]=b end
   if b.enemy_coverage then local list=coverage_bindings[b.enemy_coverage.direction];list[#list+1]=b end
   for template in pairs(b.relevance_only and {}or b.templates)do local list=by_template[template]or {};by_template[template]=list;list[#list+1]=b end
  end
  local cleave_keys={};for _,b in ipairs(cleave_bindings)do cleave_keys[#cleave_keys+1]=b.key end;table.sort(cleave_keys)
  local next_cleave_signature=table.concat(cleave_keys,'|')
  if cleave_context_changed or cleave_signature~=next_cleave_signature then cleave_epoch=cleave_epoch+1;cleave_signature=next_cleave_signature end
  snapshot_bindings={{},{}}
  for _,b in ipairs(bindings)do
   if (not b.observation or b.observation=='presence_only'or b.observation=='health_cap')and (next(b.own_stats or b.stats)or b.window or b.guaranteed or b.constant_guarantee or b.stack_changes)then snapshot_bindings[1][#snapshot_bindings[1]+1]=b end
   -- A coverage debuff may hold only a keyword (Concussive's count_as_staggered, 154).
   if (next(b.enemy_stats or {})or b.enemy_coverage)and next(b.enemy)then snapshot_bindings[2][#snapshot_bindings[2]+1]=b end
  end
  mode_lists={generic={},uptime={},reload={},cleave=cleave_bindings,heat=heat_bindings,crit_damage=critical_damage_bindings,guarantee=guarantee_bindings}
  for mode in pairs(own_snapshot_modes)do mode_lists[mode]={}end
  for _,b in ipairs(snapshot_bindings[1])do
   local function add(mode)local list=mode_lists[mode];list[#list+1]=b end
   if not special[b]then add('generic')end
   if b.stack_time or not special[b]then add('uptime')end
   if b.kinds.reload and not b.observation then add('reload')end
   for mode,field in pairs(own_snapshot_modes)do if b[field]and not (field=='impact_bonus'and b.impact_bonus.kind=='coverage')then add(mode)end end
  end
  local observed={};for _,b in ipairs(bindings)do if not b.penetration_infinite and not b.cleave_refund and not b.cleave_unstoppable and not b.cleave_bypass and not b.wind_slash and not b.ammo_saved and not b.special_reach and not b.block_coverage and not b.relevance_only and not b.enemy_coverage and not b.constant_guarantee and not (b.impact_bonus and b.impact_bonus.kind=='coverage')then observed[#observed+1]=b end end
  reader.configure(observed,own)
 end
 local stimm_buffs={syringe_broker_buff=true,syringe_broker_buff_stimm_field=true}
 -- A binding whose buff is down shares one of two states nobody writes to; a table of its own is made when a live buff matches.
 -- whether the wearer's own copy of a shared buff is up: one of its marks is live beside it
 local function marked(list,marks)
  for _,buff in pairs(list)do if marks[buff._template_name or buff._template and buff._template.name]and not buff._finished and not buff.__deleted then return true end end
  return false
 end
 local EMPTY={}
 local ABSENT_KNOWN={known=true,values=EMPTY,stacks=0,levels=EMPTY,extra_window=false,guaranteed=false}
 local ABSENT_UNKNOWN={known=false,values=EMPTY,stacks=0,levels=EMPTY,extra_window=false,guaranteed=false}
 function G.snapshot(unit,enemy,scope,direction,attack_type,coverage_only)
  local relevant=enemy and snapshot_bindings[2]or mode_lists[coverage_only]or mode_lists.generic;if #relevant==0 then return {}end
  if enemy and direction then
   local selected={};for _,b in ipairs(relevant)do
    if (coverage_only~=true or b.enemy_coverage)and (coverage_only~='values'or not b.enemy_coverage)and enemy_route(b,direction,attack_type)then selected[#selected+1]=b end
   end
   relevant=selected;if #relevant==0 then return {}end
  end
  local ext=unit and ScriptUnit.has_extension(unit,'buff_system');local list=ext and (ext._buffs_by_index or ext._buffs)
  local out={};local absent=type(list)=='table'and ABSENT_KNOWN or ABSENT_UNKNOWN;for _,b in ipairs(relevant)do
   out[b.key]=b.enemy_coverage and {known=type(list)=='table',present=false,stack_known=b.enemy_coverage.capture_stacks and type(list)=='table'or nil,stacks=0}or b.next_attack and {known=type(list)=='table',values={},stacks=0,levels={},extra_window=false,guaranteed=false}or absent
  end
  local seen={}
  for _,buff in pairs(type(list)=='table'and list or {})do if not seen[buff]then seen[buff]=true
   local name=buff._template_name or buff._template and buff._template.name
   local selected=by_template[name]
   if selected then
    local observed,read,stack_value,stack_read
    for _,b in ipairs(selected)do local state=out[b.key]
     local stimm_ok=not b.stimm or stimm_buffs[name]and (buff._template_data or {}).stimm_provider==own or (buff._template_context or {}).from_talent==b.id
     local spent=b.next_attack and (consumed[buff]or unsure[buff])
     if b.next_attack and not enemy and unit==own and not buff._finished and not buff.__deleted then appear(b,buff);spent=consumed[buff]or unsure[buff]
      if state and unsure[buff]then state.known=false elseif state and not spent then state.next_live=true end
     end
     if state and not spent and (not special[b]or not buff._finished and not buff.__deleted)and stimm_ok and (enemy and b.enemy[name]or not enemy and not b.enemy[name])and (not b.own_marks or marked(list,b.own_marks[name]))then
     if state==ABSENT_KNOWN or state==ABSENT_UNKNOWN then state={known=state.known,values={},stacks=0,levels={},extra_window=false,guaranteed=false};out[b.key]=state end
     -- Empowered Psionics (174): the buff's own stack count; its stat stacks are capped at 1 (max_stat_stacks), so the stat reader cannot count charges.
     if b.stack_changes and not buff._finished and not buff.__deleted then
      local ok,count=false,nil;if type(buff.stack_count)=='function'then ok,count=pcall(buff.stack_count,buff)end
      if ok and type(count)=='number'and count==count and count>=0 and count<math.huge then state.raw_stacks=(state.raw_stacks or 0)+count else state.raw_unknown=true end
     end
     if b.constant_guarantee then state.guaranteed=true
     elseif b.enemy_coverage then
      if not buff._finished and not buff.__deleted then
       state.present=true
       if b.enemy_coverage.capture_stacks then
        if not stack_read then
         stack_read=true
         if type(buff.stat_buff_stacking_count)=='function'then local ok,value=pcall(buff.stat_buff_stacking_count,buff)
          if ok and type(value)=='number'and value==value and value>=0 and value<math.huge then stack_value=value end
         end
        end
        if stack_value then state.stacks=state.stacks+stack_value else state.stack_known=false end
       end
      end
     elseif b.guaranteed then
      local active=(buff._template_data or {}).active
      if type(active)=='boolean'then state.guaranteed=state.guaranteed or active else state.known=false end
     end
     if b.window then
      if not buff._finished and not buff.__deleted then state.window_active=true end
      local started=buff._start_time
      -- Until Death (164): an always-present proc_buff; the window is its proc's active time, from the synced active start time (is_proc_active).
      if b.window.proc_active then
       local ok,value=false,nil
       if type(buff.is_proc_active)=='function'then ok,value=pcall(buff.is_proc_active,buff,now)end
       if ok and type(value)=='boolean'then state.extra_window=state.extra_window or value else state.known=false end
      elseif b.window.linger then
       -- Fast Acting Stimms: the field's linger is synced extra duration on a field buff the wearer's own field applied.
       local data,context=buff._template_data,buff._template_context
       if type(data)~='table'or type(context)~='table'or context.owner_unit==nil then state.known=false
       elseif context.owner_unit==own and type(data.extra_duration)=='number'and data.extra_duration>0 then state.extra_window=true end
      elseif type(started)=='number'then state.extra_window=state.extra_window or now-started>=b.window.baseline
      else state.known=false end
     end
     if b.constant_guarantee or b.enemy_coverage or b.window or b.guaranteed or b.stack_changes and not next(b.stats)then -- presence, window and stack-count ownership need no native reducer pass
     else
      if not read then observed=reader.read(buff);read=true end
      if not observed or observed.unknown then state.known=false else
      local contributing=false
      -- The game counts the higher tier of the two stimm buffs once, so the second one read adds only its tiers past the first.
      local tier
      if b.stimm and stimm_buffs[name]then
       local own_tier=((buff._template_data or {}).talent_tiers or {})[b.id]or 0;local counted=state.stimm_tier or 0
       tier=math.max(0,own_tier-counted);state.stimm_tier=counted+tier
      end
      for stat in pairs(b.stats)do local value=observed.values[stat]
       if tier then
        local amount=(b.stimm.stat_buffs or {})[stat]
        value=amount and (settings.stat_buff_types[stat]=='multiplicative_multiplier'and amount^tier-1 or amount*tier)or 0
       end
       -- An aura every coherency member stacks onto one anonymous instance: the wearer's own share is one native stack.
       if b.own_stack and type(value)=='number'then
        local n=tonumber(observed.stacks)
        if not n or n~=n or n<1 or n==math.huge then value=nil;state.known=false
        elseif settings.stat_buff_types[stat]=='multiplicative_multiplier'then value=(1+value)^(1/n)-1 else value=value/n end
       end
       if type(value)=='number'then
        contributing=contributing or math.abs(value)>1e-9
        if settings.stat_buff_types[stat]=='multiplicative_multiplier'then state.values[stat]=(1+(state.values[stat]or 0))*(1+value)-1
        else state.values[stat]=(state.values[stat]or 0)+value end
       end
      end
      if b.stack_time and type(observed.stacks)~='number'then state.known=false end
      if contributing then state.levels[name]=(state.levels[name]or 0)+(tonumber(observed.stacks)or 0);state.stacks=math.max(state.stacks,state.levels[name])end
      end
     end end
    end
   end
  end
  end
  for _,b in ipairs(relevant)do local state=out[b.key]
   if state and b.next_attack then local wait=waits[b.key];if unit==own and (wait=='armed'or wait=='unsure')and not state.next_live then state.known=false end;state.next_live=nil end
  end
  return out
 end
 function G.proc_wants(event)return run~=nil and proc_wants[event]==true end
 function G.proc_event(event,params)
  if not run then return end
  local list
  for _,b in ipairs(bindings)do
   local consume=b.next_attack and b.next_attack[event];local trigger=b.next_attack_trigger and b.next_attack_trigger[event]
   if consume=='miss'and not (type(params)=='table'and params.num_hit_units==0)then consume=nil end
   if trigger=='slot_primary'and not (type(params)=='table'and params.wielded_slot=='slot_primary')or trigger=='auto_completed'and not (type(params)=='table'and params.is_auto_completed)then trigger=nil end
   if consume or trigger then
    if not list then local ext=own and ScriptUnit.has_extension(own,'buff_system');list=ext and (ext._buffs_by_index or ext._buffs);if type(list)~='table'then list={}end end
    local live=false
    for _,buff in pairs(list)do local name=buff._template_name or buff._template and buff._template.name
     if b.templates[name]and not buff._finished and not buff.__deleted then appear(b,buff)
      if not consumed[buff]then live=true;if consume then consumed[buff]=true;unsure[buff]=nil end end
     end
    end
    local wait=waits[b.key]
    if consume and not live and wait=='armed'then waits[b.key]='spent'
    elseif trigger and not live then waits[b.key]=(wait=='spent'or wait=='unsure')and 'unsure'or 'armed'end
   end
  end
 end
 -- A copy the server adds and removes between two of this machine's reads is never seen live; its arrival still settles the wait (4, 5).
 function G.buff_added(buff)
  if not run or type(buff)~='table'then return end
  local name=buff._template_name or buff._template and buff._template.name
  for _,b in ipairs(bindings)do if b.next_attack and b.templates[name]then appear(b,buff)end end
 end
 function G.nonthreat_wants()return has.nonthreat==true end
 function G.crit_bonus_wants()return has.crit_bonus==true or has.constant_guarantee==true end
 local function exclude(reason)local list=run.exclusions;if not list then list={};run.exclusions=list end;list[reason]=(list[reason]or 0)+1 end
 local function row(b,event,scope,direction)
  local key='effects/'..b.key..'/'..event..'/'..scope
  local r=run.counts[key]
  if not r then
   r={name=b.name,talent_id=b.group=='talents'and b.id or nil,trait_id=b.trait_id,module=b.group..'_'..direction,scope=scope,event=event,total=0,present=0,known=0,unreadable=0,value_sum=0,buckets={},effects={},experimental=true,connected_stat=b.connected_stat,ability_attacks=b.ability_attacks,observation=b.observation,crit_bonus=b.crit_bonus,critical_damage=b.critical_damage,constant_guarantee=b.constant_guarantee}
   if (event=='crit_check'or event=='crit_check_ranged')and not b.observation then r.unit='percentage_points'end
   run.counts[key]=r
  end
  return r
 end
 close_activation=function(b,live)
  local r=row(b,'activation_time','local','out');r.baseline=b.window.baseline;r.base_extend=b.window.base_extend and true or nil;r.total=r.total+1
  if live.unknown then r.unreadable=r.unreadable+1
  else
   local extra=math.max(0,live.time-math.min(live.time,live.base+b.window.baseline))
   r.known=r.known+1;r.value_sum=r.value_sum+live.time;r.extended_sum=(r.extended_sum or 0)+extra;if extra>0 then r.present=r.present+1 end
  end
 end
 -- Back Off! (119): the Lucky Bullet chance bonus the predicted roll reads, one sample per roll on the wearer's own weapon action.
 function G.lucky_wants()return has.lucky_bonus==true end
 function G.lucky_check(snapshot)
  if not run then return end
  for _,b in ipairs(bindings)do if b.lucky_bonus then
   local r=row(b,'lucky_checks','local','out');r.lucky_bonus=true;r.total=r.total+1
   local state=snapshot and snapshot[b.key];local value=state and state.known and state.values and (state.values.leadbelcher_chance_bonus or 0)
   if type(value)~='number'or value~=value or math.abs(value)==math.huge then r.unreadable=r.unreadable+1
   else r.known=r.known+1;r.value_sum=r.value_sum+value;if value>0 then r.present=r.present+1 end end
  end end
 end
 -- Point-Blank Barrage (120): reserve ammo its stance's stop_func returns, as the collectors' shared reserve delta observes it on the client.
 function G.ammo_returned(amount)
  if not run then return end
  for _,b in ipairs(bindings)do if b.ammo_return then
   local r=row(b,'ammo_returned','local','out');r.ammo_return=true;r.total=r.total+1
   if type(amount)~='number'or amount~=amount or amount<0 or amount==math.huge then r.unreadable=r.unreadable+1
   else r.known=r.known+1;r.value_sum=r.value_sum+amount;if amount>0 then r.present=r.present+1 end end
  end end
 end
 function G.critical_damage_wants()return #critical_damage_bindings>0 end
 -- Per-impact conditions use native calculation flags, independently of swing/shot grouping.
 local function impact_route(b,e)
  return b.impact_bonus and (b.slot and b.slot==e.slot or not b.slot and (e.slot=='melee'or e.slot=='ranged'or e.ability_slot and e.attack_type=='melee'))and (e.attack_type=='melee'or e.attack_type=='ranged')and (not b.impact_bonus.attack_type or b.impact_bonus.attack_type==e.attack_type)
 end
 function G.impact_bonus_wants(e)
  for _,b in ipairs(impact_bonus_bindings)do if impact_route(b,e)then return true end end
  return false
 end
 local function stagger_factor(e)
  local count=e.stagger_count
  if type(count)=='number'and count==count and math.abs(count)<math.huge then return math.max(0,math.min(7,count))end
 end
 function G.impact_bonus_inputs(e)
  local values,bleeding,electrocuted,toxin=false,false,false,false
  for _,b in ipairs(impact_bonus_bindings)do if impact_route(b,e)then
   local spec=b.impact_bonus
   values=values or spec.kind=='melee_impact'or spec.kind=='distance'or spec.kind=='stagger_damage'and stagger_factor(e)~=0 or spec.kind=='suppressed_damage'and e.suppressed~=false or spec.kind=='weakspot'and e.weakspot~=false or spec.kind=='electrocuted'and e.electrocuted~=false or spec.kind=='finesse'and not (e.crit==false and e.weakspot==false)
   bleeding=bleeding or spec.condition=='weakspot_bleeding'and e.weakspot~=false
   electrocuted=electrocuted or spec.condition=='electrocuted'or spec.kind=='electrocuted'
   toxin=toxin or spec.condition=='weakspot_toxin'and e.weakspot~=false
  end end
  return values,bleeding,electrocuted,toxin
 end
 local function both(a,b)
  if a==false or b==false then return false end
  if a==true and b==true then return true end
 end
 local function impact_eligible(spec,e)
  if spec.kind=='distance'or spec.kind=='melee_impact'then return true
  elseif spec.kind=='weakspot'then return e.weakspot
  elseif spec.kind=='electrocuted'then return e.electrocuted
  elseif spec.kind=='coverage'then
   if spec.condition=='critical_weakspot'then return both(e.crit,e.weakspot)
   elseif spec.condition=='weakspot_bleeding'then return both(e.weakspot,e.bleeding)
   elseif spec.condition=='flanking'then return e.flanking
   elseif spec.condition=='electrocuted'then return e.electrocuted
   elseif spec.condition=='critical'then return e.crit
   elseif spec.condition=='weakspot'then return e.weakspot
   elseif spec.condition=='backstab'then return e.backstab
   elseif spec.condition=='staggered'then return e.staggered
   elseif spec.condition=='weakspot_toxin'then return both(e.weakspot,e.toxin)end
  elseif e.crit==true or e.weakspot==true then return true
  elseif e.crit==false and e.weakspot==false then return false end
 end
 function G.impact_bonus(e,snapshot)
  if not run then return end
  for _,b in ipairs(impact_bonus_bindings)do if impact_route(b,e)then
   local r=row(b,'impact_bonus_'..e.attack_type,'local','out')
   r.impact_bonus=b.impact_bonus.kind;r.bonus_stat=b.impact_bonus.stat;r.attack_type=e.attack_type
   local eligible=impact_eligible(b.impact_bonus,e)
   if b.impact_bonus.kind=='coverage'then
    r.condition_label=b.impact_bonus.label;r.total=r.total+1
    if eligible==nil then r.unreadable=r.unreadable+1
    else r.known=r.known+1;if eligible then r.present=r.present+1 end end
   elseif b.impact_bonus.kind=='suppressed_damage'or b.impact_bonus.kind=='stagger_damage'then
    r.total=r.total+1;r.hits=(r.hits or 0)+1
    local factor
    if b.impact_bonus.kind=='stagger_damage'then factor=stagger_factor(e)
    elseif e.suppressed~=nil then factor=e.suppressed==true and 1 or 0 end
    if factor==0 then r.known=r.known+1
    elseif factor==nil then r.classification_unknown=(r.classification_unknown or 0)+1;r.unreadable=r.unreadable+1
    else
     r.qualifying_hits=(r.qualifying_hits or 0)+1
     local state=snapshot and snapshot[b.key];local value=state and state.values and state.values[b.impact_bonus.stat]or 0
     if not state or not state.known or type(value)~='number'or value~=value or math.abs(value)==math.huge then r.unreadable=r.unreadable+1
     else r.known=r.known+1;r.value_sum=r.value_sum+value*factor;if value>0 then r.present=r.present+1 end end
    end
   else
   r.hits=(r.hits or 0)+1
   if eligible~=false then
    r.total=r.total+1
    if eligible==nil then r.classification_unknown=(r.classification_unknown or 0)+1;r.unreadable=r.unreadable+1
    else
     r.qualifying_hits=(r.qualifying_hits or 0)+1
     local state=snapshot and snapshot[b.key];local value=state and state.values and state.values[b.impact_bonus.stat]or 0
     if b.impact_bonus.kind=='distance'then
      local distance,close,far=e.distance,e.close,e.far
      if type(value)~='number'or type(distance)~='number'or distance~=distance or math.abs(distance)==math.huge or type(close)~='number'or type(far)~='number'or far<=close then value=0/0
      else value=value*(1-math.sqrt(math.max(0,math.min(1,(distance-close)/(far-close)))))end
     end
     if not state or not state.known or type(value)~='number'or value~=value or math.abs(value)==math.huge then r.unreadable=r.unreadable+1
     else r.known=r.known+1;r.value_sum=r.value_sum+value;if value>0 then r.present=r.present+1 end end
    end
   end
   end
  end end
 end

 function G.cleave_epoch()return cleave_epoch end
 function G.cleave_wants()
  return #cleave_bindings>0
 end
 function G.cleave_parameters()
  local snapshot=G.snapshot(own,false,nil,nil,nil,'cleave');local out,mass_keys={},{}
  for _,b in ipairs(cleave_bindings)do local state=snapshot[b.key]
   if b.cleave_bypass or b.cleave_unstoppable or b.cleave_refund or b.penetration_infinite then out[b.key]=0
   elseif b.cleave_consumption then out[b.key]=0;mass_keys[b.key]=true
   elseif state and state.known then local attack=(state.values.max_hit_mass_attack_modifier or 0)+(state.values.max_melee_hit_mass_attack_modifier or 0);local impact=state.values.max_hit_mass_impact_modifier;out[b.key]=type(impact)=='number'and impact>0 and {attack=attack,impact=impact}or attack end
  end
  return out,mass_keys
 end
 function G.manstopper_wants()return has.penetration_infinite==true end
 function G.manstopper_owners(ext,slot,critical)
  local out={};local list=ext and(ext._buffs_by_index or ext._buffs)
  for _,b in ipairs(bindings)do if b.penetration_infinite then
   if not critical or not ext or not ext:has_keyword('critical_hit_infinite_cleave')then out[b.key]=false
   elseif slot~='slot_secondary'or type(list)~='table'or ext:has_keyword('ranged_attack_infinite_cleave')or ext:has_keyword('melee_infinite_cleave')then out[b.key]='unknown'
   else
    local found,conflict,missing=scan(list,b,man_keywords)
    out[b.key]=found and not conflict and not missing and true or 'unknown'
   end
  end end;return out
 end
 function G.penetration_wants()return has.penetration==true end
 function G.penetration_keys()
  local out={};for _,b in ipairs(bindings)do if b.penetration then out[b.key]=true end end;return out
 end;function G.penetration_budgets(stats) local out,snapshot;for _,b in ipairs(bindings)do if b.penetration=='budget'then snapshot=snapshot or G.snapshot(own,false,nil,nil,nil,'penetration');local s=snapshot[b.key];local share=s and s.known and (s.values.ranged_max_hit_mass_attack_modifier or 0);local mod=type(stats)=='table'and (stats.max_hit_mass_attack_modifier or 1)+(stats.ranged_max_hit_mass_attack_modifier or 1)-1;out=out or {};out[b.key]=type(share)=='number'and type(mod)=='number'and mod>0 and mod-share>0 and (mod-share)/mod or false end end;return out end -- Withering Fire (139): the ray's attack budget without the binding's own ranged share, as a scale on the native budget.
 function G.penetration_factors(weak,override,reducible)
  local snapshot=weak and not override and G.snapshot(own,false,nil,nil,nil,'penetration');local out={};local owners
  for _,b in ipairs(bindings)do if b.penetration=='reduced_keyword'and reducible and not override then
   local ext=ScriptUnit.has_extension(own,'buff_system');owners=G.cleave_bypasses(ext,true,'slot_secondary');break
  end end
  for _,b in ipairs(bindings)do if b.penetration then
   if b.penetration_infinite or b.penetration=='budget'then out[b.key]=1
   elseif b.penetration=='reduced_keyword'then
    local owner=owners and owners[b.key]
    out[b.key]=(override or not reducible or owner==false)and 1 or owner==true and .25 or false
   elseif not weak or override then out[b.key]=1 else
    local s=snapshot and snapshot[b.key];out[b.key]=s and s.known and 1+(s.values.consumed_hit_mass_modifier_on_weakspot_hit or 0)or false
   end
  end end;return out
 end
 function G.penetration_close(results)
  if not run then return end
  for _,b in ipairs(bindings)do if b.penetration then
   local c=results and results[b.key]
   if c and c.measured then local r=row(b,'penetration_reach','local','out');r.total=r.total+1;r.known=r.known+1;r.actual_targets=(r.actual_targets or 0)+c.actual;r.baseline_targets=(r.baseline_targets or 0)+c.baseline
   else exclude(c and c.invalid and 'penetration_unreadable'or 'penetration_unused_or_no_contacts')end
  end end
 end
 function G.cleave_refund_keys()
  local out={};for _,b in ipairs(cleave_bindings)do if b.cleave_refund then out[b.key]=true end end;return out
 end
 function G.cleave_refund_wants()return cleave_has.cleave_refund==true end
 function G.cleave_refund_owners(ext,slot)
  local out={};local list=ext and(ext._buffs_by_index or ext._buffs)
  local active=ext and ext:has_keyword('melee_infinite_cleave_on_headshot')
  for _,b in ipairs(cleave_bindings)do if b.cleave_refund then
   if not active then out[b.key]=false
   elseif slot~='slot_primary'or type(list)~='table'then out[b.key]='unknown'else
    local found,conflict,missing=scan(list,b,refund_keywords)
    out[b.key]=found and not conflict and not missing and true or 'unknown'
   end
  end end
  return out
 end
 function G.cleave_unstoppable_wants()return cleave_has.cleave_unstoppable==true end
 function G.cleave_unstoppable_owners(ext,slot)
  local out={};local list=ext and(ext._buffs_by_index or ext._buffs)
  for _,b in ipairs(cleave_bindings)do if b.cleave_unstoppable then
   if slot~='slot_primary'or type(list)~='table'then out[b.key]='unknown'else
    local found,conflict,missing=scan(list,b,bypass_keywords)
    out[b.key]=(conflict or missing)and 'unknown'or found
   end
  end end
  return out
 end
 function G.cleave_bypass_wants()return cleave_has.cleave_bypass==true end
 function G.cleave_bypasses(ext,critical,slot)
  local out={};local list=ext and(ext._buffs_by_index or ext._buffs)
  for _,b in ipairs(cleave_bindings)do if b.cleave_bypass then
   local expected=b.slot=='ranged'and 'slot_secondary'or 'slot_primary'
   if b.cleave_bypass~='wielded'and critical==false then out[b.key]=false
   elseif type(critical)~='boolean'or slot~=expected or type(list)~='table'then out[b.key]='unknown'
   else
    local found,conflict,unknown=scan(list,b,bypass_keywords)
    if not found then out[b.key]=false
    elseif b.cleave_bypass=='wielded'and not ext:has_keyword('use_reduced_hit_mass')and not ext:has_keyword('ignore_armor_aborts_attack')then out[b.key]=false
    elseif conflict or unknown or not ext:has_keyword('use_reduced_hit_mass')or not ext:has_keyword('ignore_armor_aborts_attack')then out[b.key]='unknown'
    else out[b.key]=true end
   end
  end end
  return out
 end
 function G.cleave_cost_wants()return cleave_has.cleave_consumption==true end
 function G.cleave_factors()
  local snapshot=G.snapshot(own,false,nil,nil,nil,'cleave_consumption');local out={}
  for _,b in ipairs(cleave_bindings)do if b.cleave_consumption then
   local state=snapshot[b.key];out[b.key]=state and state.known and 1+(state.values.consumed_hit_mass_modifier or 0)or false
  end end
  return out
 end
 function G.cleave_close(results,reason)
  if not run then return end
  for _,b in ipairs(cleave_bindings)do
   local r=row(b,'cleave_reach','local','out');local c=results and results[b.key]
   if c and c.measured then
    r.total=r.total+1;r.known=r.known+1
    r.actual_targets=(r.actual_targets or 0)+c.actual;r.baseline_targets=(r.baseline_targets or 0)+c.baseline
   else
    exclude(c and not c.invalid and 'cleave_unused_capacity'or 'cleave_'..(c and c.reason or reason or 'missing_baseline'))
   end
  end
 end
 function G.heat_wants(kind)
  for _,b in ipairs(heat_bindings)do if (not kind or b.heat_bonus[kind])then return true end end
  return false
 end
 function G.heat_inputs(kind,critical)
  for _,b in ipairs(heat_bindings)do if b.heat_bonus[kind]and (not b.heat_bonus.critical_only or critical)then return true end end
  return false
 end
 function G.heat_event(kind,critical,snapshot,actual,without)
  if not run then return end
  for _,b in ipairs(heat_bindings)do if b.heat_bonus[kind]then
   local r=row(b,'heat_saved','local','out');r.total=r.total+1
   if b.heat_bonus.critical_only and critical==false then r.known=r.known+1
   else
    local state=snapshot and snapshot[b.key];local delta=state and state.values and state.values[b.heat_bonus.stat]or 0
    local factor=type(delta)=='number'and 1+delta
    local baseline=factor and factor==factor and factor>0 and factor<math.huge and without(factor)
    if not state or not state.known or type(actual)~='number'or actual~=actual or type(baseline)~='number'or baseline~=baseline or math.abs(baseline)==math.huge then r.unreadable=r.unreadable+1
    else r.known=r.known+1;local saved=math.max(0,baseline-actual)*100;r.value_sum=r.value_sum+saved;if saved>0 then r.present=r.present+1 end end
   end
  end end
 end
 function G.guarantee_wants()return #guarantee_bindings>0 end
 function G.guarantee_check(e,pre,bypassed)
  if not run or e.attack_type~='melee'then return end
  for _,b in ipairs(guarantee_bindings)do if b.slot==e.slot or b.crit_any_melee then
   local r=row(b,'guarantee_checks','local','out');r.total=r.total+1
   local state=pre and pre.effects and pre.effects[b.key]
   if not bypassed or pre and pre.prevented==true or state and state.known and not state.guaranteed then r.known=r.known+1
   elseif pre and pre.prevented==false and state and state.known then r.known=r.known+1;if state.guaranteed then r.present=r.present+1 end
   else r.unreadable=r.unreadable+1 end
  end end
 end
 function G.critical_damage(e,snapshot)
  if not run or e.attack_type~='ranged'and e.attack_type~='melee'then return end
  for _,b in ipairs(critical_damage_bindings)do if b.slot==e.slot or not b.slot then
   local r=row(b,'critical_damage_bonus','local','out')
   r.hits=(r.hits or 0)+1;if not b.slot then r.any_attack=true end
   if e.crit==nil then r.classification_unknown=(r.classification_unknown or 0)+1 end
   if e.crit~=false then
    r.total=r.total+1
    local state=snapshot and snapshot[b.key]
    local values=state and state.values;local value=values and (values.critical_strike_damage or 0)+(values[e.attack_type..'_critical_strike_damage']or 0)or 0
    if e.crit==true then r.critical_hits=(r.critical_hits or 0)+1 end
    if e.crit~=true or not state or not state.known or type(value)~='number'or value~=value or math.abs(value)==math.huge then r.unreadable=r.unreadable+1
    else r.known=r.known+1;r.value_sum=r.value_sum+value;if value>0 then r.present=r.present+1 end end
   end
  end end
 end
 -- One sample at the first living-enemy contact of the native sweep/shot, before on-hit procs.
 -- The attack object owns deduplication: no timing heuristic, no retained per-swing history.
 function G.charge_wants()return has.charge_bonus==true end
 function G.charge_complete(duration,total,min,max,maths,invalid)
  if not run then return end
  local snapshot=not invalid and G.snapshot(own,false,nil,nil,nil,'charge')
  for _,b in ipairs(bindings)do if b.charge_bonus then
   local s=snapshot and snapshot[b.key]
   local saved=s and s.known and maths.saved(duration,total,s.values.charge_up_time or 0,min,max)
   if type(saved)=='number'then local r=row(b,'charge_time_saved','local','out');r.total=r.total+1;r.known=r.known+1;r.value_sum=r.value_sum+saved
   else exclude('charge_baseline')end
  end end
 end
 function G.activation_epoch()return special_epoch end
 function G.activation_wants()return has.activation_bonus==true end
 function G.activation_delta()
  local snapshot=G.snapshot(own,false,nil,nil,nil,'activation')
  for _,b in ipairs(bindings)do if b.activation_bonus then
   local s=snapshot[b.key];return s and s.known and (s.values.weapon_special_max_activations or 0)or nil
  end end
 end
 function G.activation_result(s)
  if not run then return end
  for _,b in ipairs(bindings)do if b.activation_bonus then
   if not s.invalid then local r=row(b,'extra_powered_attacks','local','out');r.total=r.total+s.used;r.known=r.known+s.used;r.value_sum=r.value_sum+s.extra
   else exclude('activation_baseline')end
  end end
 end
 function G.wind_wants()return has.wind_slash==true end
 function G.wind_result(guaranteed,critical)
  if not run then return end
  for _,b in ipairs(bindings)do if b.wind_slash then
   local r=row(b,'wind_slash','local','out');r.total=r.total+1
   if type(guaranteed)=='boolean'and type(critical)=='boolean'and(not guaranteed or critical)then
    r.known=r.known+1;if guaranteed then r.present=r.present+1 end
   else r.unreadable=r.unreadable+1 end
  end end
 end
 function G.ammo_wants()return has.ammo_saved==true end
 function G.ammo_result(saved,crit,crit_saved)
  if not run then return end
  for _,b in ipairs(bindings)do if b.ammo_saved=='crit'then local r=row(b,'ammo_saved','local','out');r.free_shots=true;r.total=r.total+1;if crit==nil then r.unreadable=r.unreadable+1 else r.known=r.known+1;if crit then r.present=r.present+1;r.value_sum=r.value_sum+(type(crit_saved)=='number'and crit_saved or 0)end end elseif b.ammo_saved==true then
   if type(saved)=='number'and saved>=0 then local r=row(b,'ammo_saved','local','out');r.total=r.total+1;r.known=r.known+1;r.value_sum=r.value_sum+saved
   else exclude('ammo_saved_unreadable')end
  end end
 end
 function G.special_begin(slot)
  if not run then return end
  local selected={}
  for _,b in ipairs(bindings)do if b.special_reach and b.slot==slot then selected[#selected+1]=b end end
  if #selected==0 then return end
  for _,b in ipairs(selected)do local r=row(b,'special_reach','local','out');r.total=r.total+1;r.known=r.known+1 end
  return {run=run,epoch=special_epoch,bindings=selected,seen={}}
 end
 function G.special_target(context,target)
  if not context or context.run~=run or context.epoch~=special_epoch or context.seen[target]then return end
  context.seen[target]=true
  for _,b in ipairs(context.bindings)do local r=row(b,'special_reach','local','out');r.targets=(r.targets or 0)+1 end
 end
 -- Psyker Peril (174): whether any enabled binding reads this Peril event kind, so the resource hooks snapshot only when needed.
 function G.peril_wants(kind)
  if not run then return false end
  for _,b in ipairs(bindings)do if b.kinds and b.kinds[kind]then return true end end
  return false
 end
 function G.strength_wants(attack_type)
  for _,b in ipairs(bindings)do if b.connected_strength and (not attack_type or (b.strength_attack_type=='both'or (b.strength_attack_type or 'melee')==attack_type))then return true end end
  return false
 end
 function G.connected_strength(attack,e,snapshot)
  if not run or not G.strength_wants(e.attack_type)or (e.attack_type~='melee'and e.attack_type~='ranged')or (e.slot~='melee'and e.slot~='ranged'and not (e.ability_slot and e.attack_type=='melee'))then return end
  if not attack then
   exclude('strength_ungrouped');return
  end
  if attack.strength_counted then return end
  attack.strength_counted=true
  for _,b in ipairs(bindings)do if b.connected_strength and (b.strength_attack_type=='both'or (b.strength_attack_type or 'melee')==e.attack_type) and (not b.slot or b.slot==e.slot) and (not b.ability_attacks or e.ability_slot)then
   local r=row(b,b.connected_stat and 'connected_bonus'or e.attack_type=='ranged'and 'connected_strength_ranged'or 'connected_strength','local','out');r.total=r.total+1;r.attack_type=b.strength_attack_type=='both'and 'melee/ranged'or e.attack_type
   local state=snapshot and snapshot[b.key]
   if state and state.known then
    local value=b.connected_stat and (state.values[b.connected_stat]or 0)or (state.values[e.attack_type=='ranged'and 'ranged_power_level_modifier'or 'melee_power_level_modifier']or 0)+(state.values.power_level_modifier or 0);if b.out_of_melee and last_melee_in and now-last_melee_in<=b.out_of_melee then value=0 end
    if value==value and value~=math.huge and value~=-math.huge then
     r.known=r.known+1;r.value_sum=r.value_sum+value;if value>0 then r.present=r.present+1 end
    else r.unreadable=r.unreadable+1 end
   else r.unreadable=r.unreadable+1 end
  end end
 end
 -- Called only for the canonical report stream. Contact capture supplies state, not another event.
 function G.enemy_event(direction,scope,e,snapshot)
  if not run then return end
  for _,b in ipairs(coverage_bindings[direction]or {})do local coverage=b.enemy_coverage
   -- Empyric Shock (169): a warp-flagged coverage binding counts only warp hits (true) or non-warp hits (false); an unknown damage type is unreadable.
   local warp_unknown=b.warp~=nil and e.warp==nil
   if coverage and enemy_route(b,direction,e.attack_type)and (b.warp==nil or warp_unknown or e.warp==b.warp)then
    local r=row(b,direction=='out'and 'debuff_target'or 'debuff_attacker',scope,direction)
    r.coverage=true;r.attack_type=coverage.attack_type;r.total=r.total+1
    local state=snapshot and snapshot[b.key]
    local readable=state and state.known and (not coverage.attack_type or e.attack_type~=nil)and not warp_unknown
    if readable then r.known=r.known+1;if state.present then r.present=r.present+1 end else r.unreadable=r.unreadable+1 end
    if coverage.capture_stacks then
     if readable and state.stack_known then r.stack_known=(r.stack_known or 0)+1;r.stack_sum=(r.stack_sum or 0)+state.stacks
     else r.stack_unreadable=(r.stack_unreadable or 0)+1 end
    end
    if coverage.categories=='enemy_type'then
     r.categories=r.categories or {}
     if type(e.tags)~='table'then r.category_unreadable=(r.category_unreadable or 0)+1
     else
      local captain=e.tags.captain==true or e.tags.cultist_captain==true
      local monster=e.tags.monster==true
      local function category(name)
       local c=r.categories[name]or {total=0,present=0,known=0,unreadable=0};r.categories[name]=c;c.total=c.total+1
       if readable then c.known=c.known+1;if state.present then c.present=c.present+1 end else c.unreadable=c.unreadable+1 end
      end
      if captain then category('captain')end;if monster then category('monster')end
      if not captain and not monster then category('ordinary')end
     end
    end
   end
  end
 end
 function G.block_source_wants()return has.block_coverage==true end
 -- Chordclaw attacks by damage profile (cryptic_transonic_claw.lua): the heavy's latch and its rip (dodging out rips with its own profile), Axial Slash's swipe and Probing Strikes' stabs.
 local claw_kinds={chordclaw_main='latch',chordclaw_sticky='rip',chordclaw_sticky_dodge='rip',chordclaw_horizontal='swipe',chordclaw_stab_bleed='stab'}
 -- a stat's kind never changes, so it is worked out once
 local kind_memo={}
 function G.observe(event,scope,e,snapshot)
  if not run then return end
  -- Kill Zone (139): the wearer's last incoming melee attack, hit or blocked.
  if scope=='local'and (event=='incoming'or event=='block')and e and e.attack_type=='melee'then last_melee_in=now end
  -- Empowered Psionics (174): the synced empowered stack count, compared tick to tick; a rise is a stack gained, a drop a stack spent on a blitz. An unreadable
  -- tick forgets the previous count, so nothing is inferred across it.
  if event=='uptime'and scope=='local'then
   for _,b in ipairs(bindings)do if b.stack_changes then
    local s=snapshot and snapshot[b.key];local now_stacks=s and s.known and not s.raw_unknown and (s.raw_stacks or 0)or nil
    local last=stack_seen[b.key]
    if type(now_stacks)=='number'and type(last)=='number'then
     if now_stacks>last then local r=row(b,'stacks_gained','local','out');r.total=r.total+now_stacks-last;r.known=r.known+now_stacks-last;r.present=r.present+now_stacks-last
      local share=b.gain_share;if share then r.gain_share=(share.chance-share.base)/share.chance;r.gain_mixed=nil
       for _,t in ipairs(type(loadout)=='table'and loadout.talents or {})do if type(t)=='table'and t.id==share.mixed then r.gain_mixed=true end end
      end
     elseif now_stacks<last and b.stack_changes=='both'then local r=row(b,'stacks_spent','local','out');r.total=r.total+last-now_stacks;r.known=r.known+last-now_stacks;r.present=r.present+last-now_stacks end
    end
    stack_seen[b.key]=now_stacks
   end end
  end
  if event=='uptime'and scope=='local'and type(e.elapsed)=='number'and e.elapsed>0 and e.elapsed<=1 then
   for _,b in ipairs(bindings)do if b.stack_time then
    local r=row(b,'stack_time','local','out');r.stack_level=b.stack_time;local s=snapshot and snapshot[b.key];r.total=r.total+e.elapsed
    if s and s.known then r.known=r.known+e.elapsed;if s.stacks==b.stack_time then r.present=r.present+e.elapsed end
    else r.unreadable=r.unreadable+e.elapsed end
   end end
  end
  -- Slice and Dice: Chordclaw hits by the stack count of its own buff, from the wearer's synced buff state.
  if event=='impact'and scope=='local'and e and type(e.profile)=='table'and claw_kinds[e.profile.name]then
   for _,b in ipairs(bindings)do if b.claw_stacks then
    local s=snapshot and snapshot[b.key];local r=row(b,'claw_stacks','local','out');r.total=r.total+1
    if s and s.known then local k=tostring(s.stacks or 0);r.known=r.known+1;r.buckets[k]=(r.buckets[k]or 0)+1;if (s.stacks or 0)>0 then r.present=r.present+1 end
    else r.unreadable=r.unreadable+1 end
   end end
  end
  -- True Grit (145): the wearer's health-damaging incoming hits, and those whose reported damage equals the per-hit cap its own buff holds.
  if event=='incoming'and scope=='local'and type(e.damage)=='number'and e.damage>0 and e.damage<math.huge then
   for _,b in ipairs(bindings)do if b.observation=='health_cap'then
    local state=snapshot and snapshot[b.key];local r=row(b,'capped_incoming','local','in');r.total=r.total+1
    local cap=state and state.known and state.values.max_health_damage_taken_per_hit
    -- Exactly twice the cap: health and permanent damage were both capped (160); between the two, the report cannot tell.
    if type(cap)~='number'then r.unreadable=r.unreadable+1 else r.known=r.known+1
     if math.abs(e.damage-cap)<1e-6 then r.present=r.present+1 elseif math.abs(e.damage-2*cap)<1e-6 then r.present=r.present+1;r.both_capped=(r.both_capped or 0)+1 end end
   end end
  end
  -- The Emperor's Fist (159): its first-target state is server-only, so the native rule is read from the hit itself: the first target of each melee attack.
  if event=='impact'and scope=='local'then
   for _,b in ipairs(bindings)do if b.observation=='first_target'then
    local r=row(b,'first_target_hits','local','out');r.total=r.total+1
    if type(e.target_index)~='number'then r.unreadable=r.unreadable+1 else r.known=r.known+1;if e.target_index==1 then r.present=r.present+1 end end
   end end
  end
  -- Abilities that extend themselves by moving their start time: each activation's observed active time, and the part past the base duration.
  if event=='uptime'and scope=='local'and type(e.elapsed)=='number'and e.elapsed>0 and e.elapsed<=1 then
   for _,b in ipairs(bindings)do if b.window and b.window.activation then
    local s=snapshot and snapshot[b.key];local live=live_activations[b.key]
    -- an activation closed by G.flush stays closed until its window is seen to end
    if s and s.known and not s.window_active then held[b.key]=nil end
    if held[b.key]then live=nil
    elseif s and s.known and s.window_active or not (s and s.known)and live then
     live=live or {time=0,base=0};live_activations[b.key]=live;live.time=live.time+e.elapsed;if not (s and s.known)then live.unknown=true end
    elseif live then live_activations[b.key]=nil;close_activation(b,live)end
   end end
  end
  -- Boiling Blood (7): base Rampage's own per-hit extension, while base Rampage alone would still be running.
  if event=='impact'and scope=='local'and e.attack_type=='melee'then
   for _,b in ipairs(bindings)do local base=b.window and b.window.base_extend;local live=base and live_activations[b.key]
    if live and live.time<live.base+b.window.baseline then live.base=math.min(live.time,live.base+base.per_hit/base.divisor^math.floor(live.time/base.step))end
   end
  end
  if event=='impact'or event=='ranged_impact'or event=='uptime'or event=='incoming'then G.window(event,e,snapshot)end
  if event=='impact'and scope=='local'and e.attack_type=='melee'then for _,b in ipairs(bindings)do if b.hit_strength then
   local r=row(b,'hit_counts','local','out');r.total=r.total+1;r.categories=r.categories or {}
   local strength=type(e.profile)=='table'and e.profile.melee_attack_strength
   if type(strength)=='string'then r.categories[strength]=(r.categories[strength]or 0)+1 else r.category_unreadable=(r.category_unreadable or 0)+1 end
  end end end
  if event=='block'then
   for _,b in ipairs(bindings)do if b.block_coverage and scope=='local'and (not e.slot or b.slot==e.slot)then
    local r=row(b,'blocked_attacks',scope,'in');r.total=r.total+1
    if not e.slot or (e.attack_type~='melee'and e.attack_type~='ranged')then r.unreadable=r.unreadable+1
    else r.known=r.known+1;r.present=r.present+1;r.buckets[e.attack_type]=(r.buckets[e.attack_type]or 0)+1 end
   end end
   -- One perfect-block row per modifier, however many components it has (Retaliatory Force, 153).
   local perfect_once={}
   for _,b in ipairs(bindings)do if b.perfect_blocks and not perfect_once[b.id]then
    perfect_once[b.id]=true
    local r=row(b,'perfect_blocks',scope,'in');r.total=r.total+1
    if e.perfect==nil then r.unreadable=r.unreadable+1 else r.known=r.known+1;if e.perfect then r.present=r.present+1 end end
   end end
  end
  if event=='crit_check_ranged'and not e.crit_bonus_only then
   for _,b in ipairs(bindings)do if b.guaranteed then
    local s=snapshot and snapshot[b.key];local r=row(b,'guaranteed_crit_checks',scope,'out');r.total=r.total+1
    if not s or not s.known then r.unreadable=r.unreadable+1 else r.known=r.known+1;if s.guaranteed then r.present=r.present+1 end end
   end end
  end
  local target=event=='enemy_target' or event=='enemy_attacker'
  local kind=(event=='reload'or event=='swap'or event=='support'or event=='peril_gain'or event=='peril_quell'or event=='peril_vent')and event or event=='incoming'and 'in'or event=='block'and 'block'or (event=='crit_check'or event=='crit_check_ranged')and 'crit'or event=='uptime'and 'uptime'or 'out'
  local direction=(kind=='in'or kind=='block'or event=='enemy_attacker')and 'in'or 'out'
  for _,b in ipairs(bindings)do
   local restrictions=b.relevance and b.relevance[direction]
   if restrictions and next(restrictions)and (event=='impact'or event=='ranged_impact'or event=='incoming'or event=='companion_hit')and (not b.slot or direction=='in'or b.slot==(e.slot or (e.attack_type=='ranged'and 'ranged'or 'melee')))then
    for _,measurement in ipairs(relevance_modes)do
    local matched,unknown,applicable=false,false,false
    for stat,mode in pairs(restrictions)do if mode==measurement and (event=='companion_hit')==(stat:find('^companion_')~=nil)then
     applicable=true;local eligible=effects.eligible(stat,e)
     if eligible==true then matched=true elseif eligible==nil then unknown=true end
    end
    end
    if applicable then
    local r=row(b,'relevance_'..direction..'/'..measurement,scope,direction);r.relevance=measurement;r.total=r.total+1
    if matched or not unknown then
     r.known=r.known+1;if matched then r.present=r.present+1 end
     -- Heavyweight's native predicates overlap; classify the event once, after the union.
     if b.id=='ogryn_ogryn_killer'and measurement=='enemy'then
      r.enemy_types=r.enemy_types or {}
      local category=not matched and 'other'or e.source_breed
      if category then
       r.enemy_types[category]=(r.enemy_types[category]or 0)+1
      else r.enemy_type_unreadable=(r.enemy_type_unreadable or 0)+1 end
     end
     -- A hit in several qualifying categories counts in each; the matching total above counts it once.
     local categories=measurement=='enemy'and enemy_categories(restrictions)
     if categories then
      local c=r.enemy_categories;if not c then c={other=0};for _,tag in ipairs(categories)do c[tag]=0 end;r.enemy_categories=c end
      if matched then local tags=e.tags or {};for _,tag in ipairs(categories)do if (state_categories[tag]and e[tag]or tags[tag])==true then c[tag]=c[tag]+1 end end else c.other=c.other+1 end
     end
     -- Purge the Unclean (163): two or more armour stats count hits and reported damage per armour; a hit has one armour, so the parts sum to the total.
     local armour_stats=measurement=='armour'and armour_categories(restrictions)
     local armour_key
     if armour_stats then
      armour_key='other';for _,stat in ipairs(armour_stats)do if effects.eligible(stat,e)==true then armour_key=stat end end
      r.armour_categories=r.armour_categories or {other=0};r.armour_categories[armour_key]=(r.armour_categories[armour_key]or 0)+1
     end
     if type(e.damage)=='number'and e.damage>=0 and e.damage<math.huge then
      r.damage_known=(r.damage_known or 0)+1;r.damage_total=(r.damage_total or 0)+e.damage
      if matched then r.damage_matching=(r.damage_matching or 0)+e.damage end
      if armour_key then r.armour_damage=r.armour_damage or {};r.armour_damage[armour_key]=(r.armour_damage[armour_key]or 0)+e.damage end
     end
    else r.unreadable=r.unreadable+1 end
    end end
   end
   local direction=event=='uptime'and b.kinds['in']and not (b.kinds.out or b.kinds.crit or b.kinds.uptime)and 'in'or direction
   if (not e.crit_bonus_only or b.crit_bonus)and (not b.crit_bonus or e.crit_bonus_only)and not skip_observe[b]and (not b.observation or b.observation=='presence_only')and (target and next(b.enemy)or not target and (b.kinds[kind]or kind=='out'and b.kinds.crit or event=='uptime'and (b.uptime or b.kinds['in']or b.kinds.out or b.kinds.crit)))and (target or not b.slot or b.crit_any_melee and e.attack_type=='melee'or event=='incoming'or event=='block'or event=='uptime'or b.slot==(e.slot or (e.attack_type=='ranged'and 'ranged'or 'melee')))then
    local state=snapshot and snapshot[b.key];local qualifies=false;local unknown=false;local active=false;local values={};local crit=0
    for stat in pairs(target and b.enemy_stats or b.own_stats or b.stats)do
     local sk=kind_memo[stat];if sk==nil then sk=effects.kind(stat);kind_memo[stat]=sk end
     -- Cyber-Mastiff damage stats (146) count only on the mastiff's own reports, and nothing else does.
     if (event=='companion_hit')==(stat:find('^companion_')~=nil)then
     local target_stat=event=='enemy_target'and (sk=='in'or stat=='rending_multiplier')or event=='enemy_attacker'and sk=='out'and stat~='rending_multiplier'
     local channel=not (stat:find('^melee_')and e.attack_type~='melee'or stat:find('^ranged_')and e.attack_type~='ranged')
     if (not target and (sk==kind or kind=='out'and sk=='crit'or event=='uptime'and (b.uptime or b.kinds['in']or b.kinds.out or b.kinds.crit) and sk~='uptime')or target and target_stat)and (channel or event=='uptime')then
     qualifies=true
     local eligible=event=='uptime'and true or effects.eligible(stat,e)
     -- Malefic Momentum (168): a binding's warp flag limits it to warp (true) or non-warp (false) hits; an unknown damage type is unknown.
     if eligible and event~='uptime'and b.warp~=nil then if e.warp==nil then eligible=nil elseif e.warp~=b.warp then eligible=false end end
     if eligible==nil then unknown=true
     elseif eligible then
      if not (b.crit_bonus and e.crit_bypassed)and (not state or not state.known)then unknown=true
      else local value=e.crit_bypassed and b.crit_bonus and 0 or state.values[stat]or 0
       if event~='uptime'and (stat=='damage_near'or stat=='damage_far'or stat=='ranged_damage_far')then
        local range=math.max(0,math.min(1,((e.distance or 0)-(e.close or 12.5))/((e.far or 30)-(e.close or 12.5))))
        value=value*(stat=='damage_near'and (1-math.sqrt(range))or math.sqrt(range))
       end
       if (b.crit_bonus or b.health_damage_coverage)and (value~=value or value==math.huge or value==-math.huge)then unknown=true
       else values[stat]=value;active=active or math.abs(value)>1e-9;crit=crit+value end end
     end
    end end end
    if b.health_damage_coverage then
     if event=='incoming'and (qualifies or unknown)then
      local health_known=type(e.damage)=='number'and e.damage==e.damage and e.damage>=0 and e.damage<math.huge
      local protected=not unknown and (values.damage_taken_multiplier or 0)<0
      if protected or health_known and e.damage>0 then
       local r=row(b,'protected_incoming',scope,direction);r.total=r.total+1
       if unknown then r.unreadable=r.unreadable+1 else r.known=r.known+1;if protected then r.present=r.present+1 end end
      elseif unknown or not health_known then
       exclude('protection_eligibility_unknown')
      end
     end
    elseif qualifies or unknown then
     -- Peril events (174) weigh by the Peril moved, in percentage points.
     local r=row(b,event,scope,direction);local weight=event=='uptime'and (e.elapsed or 0)or (event=='peril_gain'or event=='peril_quell'or event=='peril_vent')and (e.amount or 0)or 1
     r.total=r.total+weight
     if unknown then r.unreadable=r.unreadable+weight;if b.movement and move_runs[b.key]then move_runs[b.key]={zero=0,top=0}end
     else
      r.known=r.known+weight;if active then r.present=r.present+weight end
      -- the seconds a long-range bonus's uptime was read right; those saved without it read 0 whatever was up
      if event=='uptime'and (values.damage_far or values.ranged_damage_far)then r.far_known=(r.far_known or 0)+weight end
      if (event=='crit_check'or event=='crit_check_ranged')and not b.observation then r.value_sum=r.value_sum+crit*100*weight end
      if not b.crit_bonus then local bucket=tostring(state and state.stacks or 0);r.buckets[bucket]=(r.buckets[bucket]or 0)+weight end
      -- Movement speed (182): the longest unbroken time with no stacks and at the buff's ceiling. A tick that could not be read ends both runs.
      if b.movement and b.own_stats.movement_speed and event=='uptime'and not b.crit_bonus then
       local m=move_runs[b.key]or {zero=0,top=0};move_runs[b.key]=m;local n=state and state.stacks or 0
       local ceiling=math.max(b.max_stacks or 0,r.max_stacks or 0,n)
       if ceiling>(r.max_stacks or 0)then r.max_stacks=ceiling;if (b.max_stacks or 0)<ceiling then m.top=0 end end
       if n<=0 then m.zero=m.zero+weight else m.zero=0 end
       if ceiling>1 and n>=ceiling then m.top=m.top+weight else m.top=0 end
       if m.zero>(r.longest_zero or 0)then r.longest_zero=m.zero end
       if m.top>(r.longest_max or 0)then r.longest_max=m.top end
      end
      if not b.crit_bonus and not b.observation then for stat,value in pairs(values)do local v=r.effects[stat]or {sum=0,known=0,present=0};r.effects[stat]=v;v.sum=v.sum+value*weight;v.known=v.known+weight;if math.abs(value)>1e-9 then v.present=(v.present or 0)+weight end end end
     end
    end
   end
  end
 end
 function G.window(event,e,snapshot)
  if not run then return end
  for _,b in ipairs(bindings)do if b.window and not b.window.activation and (event=='incoming')==(b.window.incoming==true)and (event=='uptime'or not b.window.uptime and (not b.window.attack_type or e.attack_type==b.window.attack_type))then
   local state=snapshot and snapshot[b.key];local weight=event=='uptime'and (e.elapsed or 0)or 1
   local r=row(b,event=='uptime'and 'extra_duration_time'or event=='incoming'and 'window_incoming'or 'extra_duration_hits','local',b.window.incoming and 'in'or 'out');r.total=r.total+weight;if b.window.uptime then r.window_uptime=true end
   if not state or not state.known then r.unreadable=r.unreadable+weight else r.known=r.known+weight;if state.extra_window then r.present=r.present+weight end end
  end end
 end
 -- Native action scale is frozen at action start. Remove only this rule's reducer delta.
 function G.reload_wants()
  return #reload_bindings>0
 end
 function G.reload(elapsed,snapshot,scale)
  if not run or elapsed<=0 then return end
  for _,b in ipairs(reload_bindings)do
   local state=snapshot and snapshot[b.key];local r=row(b,'reload_time_saved','local','out');r.total=r.total+elapsed
   local contribution=state and state.values and state.values.reload_speed or 0
   if not state or not state.known or type(contribution)~='number'or contribution~=contribution or math.abs(contribution)==math.huge then r.unreadable=r.unreadable+elapsed
   else
    local baseline=math.max(scale.min,math.min(scale.max,scale.handling*(scale.modifier-contribution)))
    r.known=r.known+elapsed;r.value_sum=r.value_sum+(contribution==0 and 0 or elapsed*(scale.actual/baseline-1))
   end
  end
 end
 function G.resource(buff,kind,requested,actual)
  if not run or not buff then return end
  local context=buff._template_context or {};if context.unit~=own then return end
  local data=context.unit and ScriptUnit.has_extension(context.unit,'unit_data_system');if data and data.is_resimulating then return end
  local name=buff._template_name or buff._template and buff._template.name
  -- A component is one stat of a split binding, and a duration window measures time; neither owns its template's resource actions (a component would repeat them per component).
  for _,b in ipairs(by_template[name]or {})do
   if (not b.stimm or context.from_talent==b.id)and (b.resource==kind or not b.observation and not b.resource and not b.component and not b.window and b.has_resources)then
    local r=row(b,kind..'_restored','local','out');r.total=r.total+1;r.known=r.known+1;r.present=r.present+1;r.value_sum=r.value_sum+(actual or 0);r.requested=(r.requested or 0)+(requested or 0)
   end
  end
 end
 -- Only the server applies a heal (a client's own health extension ignores add_heal), so off the host a healing binding gets a marked row, never a count.
 -- A binding whose one figure is written in a proc the server alone runs (server_only) is marked the same way; server_only names the figure where resource does not.
 function G.host_only()
  if not run then return end
  for _,b in ipairs(bindings)do for kind in pairs(b.heals or {})do
   if b.resource==kind or not b.observation and not b.resource and not b.component and not b.window and b.has_resources then row(b,kind..'_restored','local','out').host_only=true end
  end
   local kind=b.resource or b.server_only~=true and b.server_only
   if b.server_only and kind then row(b,kind..'_restored','local','out').host_only=true end
  end
 end
 function G.buff_event(buff,event,count)
  if not run then return end
  local context=buff._template_context or {};if context.unit~=own and context.owner_unit~=own then return end
  local data=context.unit and ScriptUnit.has_extension(context.unit,'unit_data_system');if data and data.is_resimulating then return end
  local name=buff._template_name or buff._template and buff._template.name
  for _,b in ipairs(by_template[name]or {})do
   local direction=(b.kinds['in']or b.kinds.block)and not (b.kinds.out or b.kinds.crit or b.kinds.uptime)and 'in'or 'out'
   if not b.penetration and not b.stack_time and not b.charge_bonus and not b.activation_bonus and not b.wind_slash and not b.ammo_saved and not b.special_reach and not b.cleave_bonus and not b.heat_bonus and not b.connected_strength and not b.crit_bonus and not b.critical_damage and not b.impact_bonus and not b.reload_bonus and not b.block_coverage and not b.proc_resource and not b.constant_guarantee and not b.enemy_coverage and not b.health_damage_coverage and not b.hit_strength then
    local r=row(b,event,'local',direction);r.total=r.total+(count or 1);r.present=r.present+(count or 1);r.known=r.known+(count or 1)
   end
  end
 end
 -- Redoubled Zeal (165) equips Fury of the Faithful's two-charge clone, Master-Crafted Shroudfield (166) Shroudfield's longer clone; their casts are the base talent's.
 -- Telekine Dome and Bolstered Shield swap in clones of Telekine Shield (172).
 local ability_aliases={zealot_targeted_dash_improved_double='zealot_targeted_dash_improved',zealot_invisibility_improved='zealot_invisibility',psyker_force_field_dome='psyker_force_field',psyker_force_field_improved='psyker_force_field'}
 function G.ability(name)
  -- One use row per ability: its components share the cast.
  name=ability_aliases[name]or name
  local counted={}
  for _,b in ipairs(bindings)do if b.ability_name==name and not counted[b.id]then
   counted[b.id]=true;local r=row(b,'ability_use','local','out');r.total=r.total+1;r.present=r.present+1;r.known=r.known+1
  end end
 end
 function G.metric(metric,event,present)
  if not run then return end
  for _,b in ipairs(bindings)do if b.metric==metric then
   local r=row(b,event,'local','out');r.total=r.total+1;r.known=r.known+1;if present then r.present=r.present+1 end
  end end
 end;function G.throw_spawn(name,t) if not run or type(t)~='number'then return end;local last=last_throw[name];local extra=last and t-last.t>=0 and t-last.t<=.1 and not last.extra;last_throw[name]={t=t,extra=extra} for _,b in ipairs(bindings)do if b.metric=='extra_grenade'then local r=row(b,'extra_throws','local','out');if extra then r.present=r.present+1 else r.total=r.total+1;r.known=r.known+1 end end end end -- Grenadier (139): a second own spawn of the same grenade within 0.1 s is the extra throw.
 function G.blitz(family,result,target,amount,profile_name,tick)
  local reported=report_target~=nil and report_target==target;local kill=reported and report_kill;report_target,report_kill=nil,nil
  if not run or not family then return end
  if family=='companion'and own then
   -- The target's breed classifies the mastiff's hit for its type bonuses (147, 150); a missing breed stays unknown.
   local data=target and ScriptUnit.has_extension(target,'unit_data_system');local breed=data and type(data.breed)=='function'and data:breed()or nil
   local ranged;if breed then ranged=(breed.tags and breed.tags.far or breed.ranged)and true or false end
   G.observe('companion_hit','local',{attack_type='companion',companion=true,tags=breed and breed.tags,ranged_target=ranged},G.snapshot(own,false))
  end
  if not reported then kill=new_kill(target,result)end
  -- One blitz row per talent or blessing: its components (Chordclaw Strike's damage and rending) share the hit.
  local counted={}
  for _,b in ipairs(bindings)do local owner=b.group..'/'..b.id..'/'..tostring(b.slot or '')
   if b.blitz==family and not counted[owner]then counted[owner]=true
   if not tick then local r=row(b,'blitz_hits','local','out');r.total=r.total+1;r.present=r.present+1;r.known=r.known+1 end
   if type(amount)=='number'and amount>0 then local d=row(b,'blitz_damage','local','out');d.total=d.total+1;d.known=d.known+1;d.present=d.present+1;d.value_sum=d.value_sum+amount end
   if kill then local k=row(b,'blitz_kills','local','out');k.total=k.total+1;k.present=k.present+1;k.known=k.known+1 end
   -- Each Chordclaw attack type: hits, the damage reported for them and kills.
   local kind=family=='chordclaw'and claw_kinds[profile_name]
   if kind then local c=row(b,'claw_'..kind,'local','out');c.total=c.total+1;if type(amount)=='number'and amount>0 then c.known=c.known+1;c.value_sum=c.value_sum+amount end;if kill then c.present=c.present+1 end end
  end end
 end
 -- Capacitor Reclamation Loop (178): on_hit with target_number>0 and target_number or target_index equal to 3, at most once per 0.25 s window
 -- that only a proc opens (cryptic_buff_templates.lua:2035-2072, talent_settings_cryptic.lua:447-451). procs is false for a hit that cannot raise on_hit.
 function G.multi_hit(number,index,t,procs)
  if not run or procs==false then return end
  local target=type(number)=='number'and number>0 and number or index
  local condition=target==3;local timed=type(t)=='number'
  local eligible=condition and timed and (not multi_hit_end or t>=multi_hit_end)
  if eligible then multi_hit_end=t+0.25 end
  for _,b in ipairs(bindings)do if b.metric=='multi_hit'then
   local r=row(b,'multi_hit_trigger','local','out');r.total=r.total+1
   if condition and not timed then r.unreadable=r.unreadable+1 else r.known=r.known+1;if eligible then r.present=r.present+1 end end
  end end
 end
 function G.report(profile,result,breed,target,attack_type,weakspot)
  if not run then return end
  local kill=new_kill(target,result);report_target,report_kill=target,kill
  local name=profile and profile.name or ''
  if name=='killing_blow'and kill and attack_type=='melee'and target then
   local tags=breed and breed.tags or {}
   if breed and not breed.is_boss and not(tags.ogryn or tags.monster or tags.captain or tags.cultist_captain)then
    local ext=own and ScriptUnit.has_extension(own,'buff_system');local equipped=false
    if ext and type(ext.has_buff_using_buff_template)=='function'then
     for _,b in ipairs(bindings)do if b.metric=='haymaker'then
      for template in pairs(b.templates)do if ext:has_buff_using_buff_template(template)then equipped=true end end
     end end
    end
    if equipped then G.metric('haymaker','haymaker_kills',true)end
   end
  end
  if name:find('^chordclaw_')then
   G.metric('horizontal_claw','claw_hits',name=='chordclaw_horizontal')
   G.metric('stab_claw','claw_hits',name=='chordclaw_stab_bleed')
  end
  -- Voltaic Arcs: the discharge's forward arcs exist only with the talent (discharge_ability_arc_chain_lightning_source).
  if name=='discharge_chain_jump_damage'then G.metric('arc_hits','arc_hits',true)end
  -- Voltaic Emitter: its explosion and 3-charge weapon shocks; the malfunction explosion is crowd control.
  if name=='cryptic_discharge_explosion'or name=='cryptic_discharge_weapon_shock'then G.metric('voltaic_emitter','ability_hits',true)end
  -- Voltaic Resistance: the field's expiry arcs exist only with the talent and carry their own profile.
  if name=='force_field_chain_jump_damage'then G.metric('field_arcs','arc_hits',true)end
  -- Purgator Servo-Skull: the extra skull's flamer carries its own companion profile.
  if name=='companion_servo_skull_flamer'then G.metric('purgator_flamer','purgator_hits',true)end
  -- Booby Trap: the stimm field's expiry explosion exists only with the talent and carries its own profiles; its Chem Toxin is a DoT application.
  if name=='broker_stimm_field'or name=='broker_stimm_field_close'then G.metric('booby_trap','ability_hits',true)end
  -- Crystalline Will (175): the wearer's own Perils explosion (plasma_overheat, its +100% damage and +25% radius); an elite kill by it spares the corruption.
  if name=='plasma_overheat'then
   G.metric('crystalline_will','explosion_hits',true)
   if kill then local tags=breed and breed.tags or {};G.metric('crystalline_will','explosion_kills',tags.elite==true)end
  end
  if kill then
   local tags=breed and breed.tags or {};local eligible=tags.elite==true or tags.special==true
   -- Higher Purpose rides the base kill recharge, which restores nothing in Precision Stance.
   local ext=own and ScriptUnit.has_extension(own,'buff_system')
   local stance=ext and type(ext.has_keyword)=='function'and ext:has_keyword('cryptic_precision_stance')
   G.metric('resource_kill','resource_kill',eligible and not stance)
   -- Arc Grenades: Capacitance on elite/specialist kills by the grenade's own profiles.
   if name=='arc_grenade'or name=='arc_grenade_chain_jump_damage'or name=='cryptic_arc_grenade_shock_damage'then G.metric('arc_grenade_kill','resource_kill',eligible)end
   -- Reactor Coil Recharge (178): CheckProcFunctions.on_weakspot_kill reads the hit_weakspot this report carries (attack.lua:383, :387).
   G.metric('weakspot_kill','resource_kill',weakspot==true)
   -- Satiated Steel (178): a melee kill with a transonic_claw damage type, which every Chordclaw action passes (cryptic_transonic_claw.lua:268-999).
   G.metric('chordclaw_kill','resource_kill',attack_type=='melee'and claw_kinds[name]~=nil)
  end
 end
 reader.on_proc=function(buff,events)for _,count in pairs(events)do if type(count)=='number'and count>0 then G.buff_event(buff,'trigger',count)end end end
 reader.on_refresh=function(buff)G.buff_event(buff,'refresh',1)end
 reader.on_stack=function(buff,count)G.buff_event(buff,'stacks_applied',count)end
 function G.coverage_wants(direction,attack_type)
  for _,b in ipairs(coverage_bindings[direction]or {})do if enemy_route(b,direction,attack_type)then return true end end
  return false
 end
 -- the answer changes only when the bindings do, and every configure and detach makes a new list of them
 local wants_memo,wants_for={},nil
 local function raw_wants(event,attack_type,exclude_coverage)
  for _,b in ipairs(bindings)do
   if not (exclude_coverage and b.enemy_coverage)and (event=='enemy_target'and enemy_route(b,'out',attack_type)or event=='enemy_attacker'and enemy_route(b,'in',attack_type))then return true end
  end
  return false
 end
 function G.wants(event,attack_type,exclude_coverage)
  if wants_for~=bindings then wants_for=bindings;wants_memo={}end
  local by_event=wants_memo[event];if not by_event then by_event={};wants_memo[event]=by_event end
  local key=attack_type==nil and 1 or attack_type;local by_type=by_event[key];if not by_type then by_type={};by_event[key]=by_type end
  local flag=exclude_coverage and true or false;local v=by_type[flag]
  if v==nil then v=raw_wants(event,attack_type,exclude_coverage);by_type[flag]=v end
  return v
 end
 return G
end
