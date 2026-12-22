return function(Records,copy,key,Private)
function Records:dodge(c)
    if not self:accept(c) then return end
    self.current.dodges = self.current.dodges + 1
    self:best(c, "dodges", self.current.dodges)
end

function Records:damage_received(c, source)
    if not self:accept(c) then return end
    -- The adapter must classify actual damage, not attempted hits/blocks.
    if source == "enemy_attack" then self.current.dodges = 0 end
end

function Records:begin_attack(c)
    if not self:accept(c) then return nil end
    assert(c.category == "melee" or c.category == "ranged", "Attack category must be melee or ranged")
    self.next_id = self.next_id + 1
    local id = self.next_id
    self.pending[id] = { context = copy(c), damage = 0, kills = 0, headshot = false, resolved = false,
        armour_damage = {}, target_damage = {}, seen = {}, boss_damage = {}, boss_health = {} }
    self.queue[#self.queue + 1] = id
    return id
end

-- range keeps the lowest and highest single hit, for a kind of damage over time; a tick of held lightning adds its damage and no hit
local function add_to(group,key,damage,health,range,tick)
        local stats=group[key] or {total=0,useful=0,overkill=0,hits=0,health_hits=0}
        group[key]=stats
        stats.total=stats.total+damage
        if not tick then stats.hits=stats.hits+1 end
        if range then
            stats.tick_low=math.min(stats.tick_low or damage,damage)
            stats.tick_high=math.max(stats.tick_high or damage,damage)
        end
        if type(health)=="number" and health==health and health>0 and health<math.huge then
            local useful=math.min(damage,health)
            stats.useful=stats.useful+useful
            stats.overkill=stats.overkill+damage-useful
            if not tick then stats.health_hits=stats.health_hits+1 end
        end
end
-- every hit goes in the row of all armours and in its own armour's
local function add_damage(group,armour,damage,health,range,tick)
    add_to(group,"all",damage,health,range,tick);add_to(group,armour,damage,health,range,tick)
end

function Records:weapon_damage_hit(slot,special,armour,damage,health,tick)
    local m=self.mission
    if not m or m.context.excluded or armour=="void_shield" or type(damage)~="number"
        or damage~=damage or damage<=0 or damage>=math.huge then return end
    m.damage=m.damage or {}
    m.damage.weapons=m.damage.weapons or {}
    local weapons=m.damage.weapons
    weapons[slot]=weapons[slot] or {}
    local groups=weapons[slot]
    local mode=special==true and "special" or special==false and "regular" or "unknown"
    groups[mode]=groups[mode] or {}
    add_damage(groups[mode],armour or "unknown",damage,health,nil,tick)
end

function Records:run_damage_hit(c,e)
    local m=self.mission
    if not m then return end
    local damage=e.calculated_damage or e.damage
    if type(damage)~="number" or damage~=damage or damage<0 or damage>=math.huge then return end
    m.damage=m.damage or {}
    m.damage.dot_version=1
    local category=c.category=="dot" and "dot" or c.category=="melee" and "melee" or "ranged"
    local armour=tostring(e.armour or "unknown")
    local groups={"total",category}
    if category=="dot" then groups[#groups+1]="dot_"..tostring(e.dot_type or "other") end
    -- the Flamer's own share of the burn; its table is there from the first burn tick, so a match with it is known to keep the split
    if category=="dot" and e.dot_type=="burn" then m.damage.dot_burn_flamer=m.damage.dot_burn_flamer or {};if e.flamer then groups[#groups+1]="dot_burn_flamer" end end
    for _,name in ipairs(groups) do
        local group=m.damage[name] or {};m.damage[name]=group
        add_damage(group,armour,damage,e.health_before,name:sub(1,4)=="dot_")
    end
end

-- an attack that aims at no hit zone: its headshot streaks stay as they were, whatever it hits
function Records:attack_unaimed(id)
    local a = self.pending[id]
    if a then a.headshot_unknown = true end
end

function Records:hit(id, e)
    local a = self.pending[id]
    if not a or a.resolved or e.origin ~= "player_attack" or e.status_effect then return false end
    assert(e.event_id ~= nil, "Damage events need a stable deduplication ID")
    if a.seen[e.event_id] then return false end
    a.seen[e.event_id] = true
    if e.spare then a.spare=(a.spare or 0)+1 end
    self:run_damage_hit(a.context,e)
    if e.armour=="void_shield"then return false end
    local damage = math.max(0, tonumber(e.damage) or 0)
    a.cleave = a.cleave or e.cleave == true
    a.damage = a.damage + damage
    -- the blast a powered melee swing sets off is that swing's explosion: no part of its single-target hit or its cleave
    if a.context.category=="melee" and e.is_explosion==true then
        local target = tostring(e.target_id or e.boss_id or e.event_id)
        a.blast_damage=(a.blast_damage or 0)+damage
        a.blast_names=a.blast_names or {};a.blast_names[target]=e.enemy or a.blast_names[target] or "Unknown"
        local armour=tostring(e.armour or "unknown")
        local group=a.armour_damage[armour] or {total=0,targets={}}
        a.armour_damage[armour]=group
        group.total=group.total+damage
        group.blast_total=(group.blast_total or 0)+damage
        group.blast_targets=group.blast_targets or {};group.blast_targets[target]=(group.blast_targets[target] or 0)+damage
        a.kills = a.kills + (e.killed and 1 or 0)
        if e.boss_id and e.boss_max_health then
            local boss = tostring(e.boss_id)
            a.boss_damage[boss] = (a.boss_damage[boss] or 0) + damage
            a.boss_health[boss] = e.boss_max_health
        end
        return true
    end
    if a.context.explosive and e.is_explosion~=false then a.explosion_damage=(a.explosion_damage or 0)+damage end
    local target = tostring(e.target_id or e.boss_id or e.event_id)
    a.target_names=a.target_names or {};a.target_names[target]=e.enemy or a.target_names[target] or "Unknown"
    a.target_damage[target] = (a.target_damage[target] or 0) + damage
    local armour=tostring(e.armour or "unknown")
    local group=a.armour_damage[armour] or {total=0,targets={}}
    a.armour_damage[armour]=group
    group.total=group.total+damage
    if a.context.explosive and e.is_explosion~=false then group.explosion_total=(group.explosion_total or 0)+damage end
    group.targets[target]=(group.targets[target] or 0)+damage
    -- an exploding round's own strike on an enemy is a hit like any other; a thrown grenade's is not
    if a.context.explosive and e.is_explosion==false and not self:is_class_grenade(a.context) then
        a.direct_target_damage=a.direct_target_damage or {};a.direct_target_damage[target]=(a.direct_target_damage[target] or 0)+damage
        group.direct_targets=group.direct_targets or {};group.direct_targets[target]=(group.direct_targets[target] or 0)+damage
    end
    if a.context.explosive and e.is_explosion==true then
        group.explosion_targets=group.explosion_targets or {};group.explosion_targets[target]=(group.explosion_targets[target] or 0)+damage
        a.explosion_target_names=a.explosion_target_names or {};a.explosion_target_names[target]=a.target_names[target]
    end
    a.kills = a.kills + (e.killed and 1 or 0)
    a.headshot = a.headshot or e.headshot == true
    -- a hit whose zone could not be read: if no hit of the attack is a known headshot, its headshot streaks stay as they were
    if e.headshot_unknown == true then a.headshot_unknown = true end
    if e.boss_id and e.boss_max_health then
        local boss = tostring(e.boss_id)
        a.boss_damage[boss] = (a.boss_damage[boss] or 0) + damage
        a.boss_health[boss] = e.boss_max_health
    end
    return true
end

-- an attack that struck an enemy already dead, which the game never reports
function Records:attack_body(id)
    local a = self.pending[id]
    if a then a.body = true end
end

-- the enemies a hit struck, sorted and joined, each named once
local function joined(names)
    local list,seen={},{}
    for _,enemy in pairs(names or {}) do if not seen[enemy] then seen[enemy]=true;list[#list+1]=enemy end end
    table.sort(list);return table.concat(list,", ")
end
-- the enemy taking the most of a group's damage, then every enemy it struck joined
local function enemies_of(names,targets)
    local high,top,named=-1,nil,{}
    for target,value in pairs(targets or {}) do local enemy=names and names[target] or "Unknown";named[#named+1]=enemy;if value>high then high=value;top=enemy end end
    return top,joined(named)
end
-- an armour record on the context's rows and in the replay; names and targets give its enemy, else the context's stays
local function armour_best(self,c,rows,armour,stat,n,names,targets,row_key)
    local function source()local s=Records.source_copy(c);if targets then local top,all=enemies_of(names,targets);s.enemy=stat=="single_hit" and top or all end;s.enemy_id=self:enemy_of(s);return s end
    if self.mission then
        local m=self.mission;m.replay_armour=m.replay_armour or {}
        local id=(row_key or key(c,false)).."|"..armour.."|"..stat;local old=m.replay_armour[id]
        if not old or n>old.value then m.replay_armour[id]={context=source(),armour=armour,name=stat,value=n} end
    end
    for _,row in ipairs(rows) do
        row.armour_best=row.armour_best or {}
        local bucket=row.armour_best[armour] or {best={},sources={}};row.armour_best[armour]=bucket
        if n>(bucket.best[stat] or 0) then bucket.best[stat]=n;bucket.sources[stat]=source();self.dirty=true end
    end
end
function Records:commit(a)
    local c, cur = a.context, self.current
    if a.cancelled then
        -- Unknown/missing server confirmations must not fabricate a miss or
        -- bridge an unverified attack into a longer confirmed streak.
        cur.head_melee, cur.head_ranged, cur.head_combined, cur.kills = 0, 0, 0, 0
        return
    end
    -- part of an attack: what landed counts, and what is not known of the rest resets no streak
    -- nor does an attack that struck bodies and nothing else
    if (a.part or a.body) and next(a.seen)==nil then return end
    local head = c.category == "melee" and "head_melee" or "head_ranged"
    if a.headshot or not (a.headshot_unknown or a.part) then
        cur[head] = a.headshot and cur[head] + 1 or 0
        cur.head_combined = a.headshot and cur.head_combined + 1 or 0
    end
    -- hits on bodies alone neither add to the kills in a row nor end them
    local bodies=a.spare;if bodies then for _ in pairs(a.seen)do bodies=bodies-1 end;bodies=bodies==0 end
    if a.kills > 0 or not (a.part or bodies) then cur.kills = a.kills > 0 and cur.kills + a.kills or 0 end
    -- the attack's rows and their keys are worked out once for every record it sets
    local rows,keys=self:rows_for(c)
    self:best(c, head, cur[head], rows, keys)
    self:best(c, "head_combined", cur.head_combined, rows, keys)
    self:best(c, "kills", cur.kills, rows, keys)
    self:best(c, "damage", a.damage, rows, keys)
    if c.explosive and (a.explosion_damage or 0)>0 then
        c.enemy=joined(a.explosion_target_names or a.target_names);self:best(c,"explosive_hit",a.explosion_damage or 0,rows,keys);c.enemy=nil
    elseif (a.blast_damage or 0)>0 then
        c.enemy=joined(a.blast_names);self:best(c,"explosive_hit",a.blast_damage,rows,keys);c.enemy=nil
    end
    local targets = 0
    for target,damage in pairs(a.target_damage) do
        c.enemy=a.target_names and a.target_names[target] or "Unknown"
        targets=targets+1
        if not c.explosive and not self:is_class_grenade(c) then self:best(c,"single_hit",damage,rows,keys)
        elseif a.direct_target_damage and a.direct_target_damage[target] then self:best(c,"single_hit",a.direct_target_damage[target],rows,keys) end
    end
    c.enemy=nil
    if c.category == "melee" and targets>1 then
        c.enemy=joined(a.target_names);self:best(c,"melee_cleave",a.damage-(a.blast_damage or 0),rows,keys);c.enemy=nil
    end
    for armour,group in pairs(a.armour_damage) do
        local metrics={damage=group.total}
        -- what the swing itself dealt to this armour, and how many enemies of it: a cleave against an armour is two or more of them
        local swung,struck=0,0
        for _,damage in pairs(group.targets) do swung=swung+damage;struck=struck+1 end
        if (group.blast_total or 0)>0 then metrics.explosive_hit=group.blast_total end
        if c.explosive then
            if (group.explosion_total or 0)>0 then metrics.explosive_hit=group.explosion_total end
        else
            if not self:is_class_grenade(c) then
                for _,damage in pairs(group.targets) do metrics.single_hit=math.max(metrics.single_hit or 0,damage) end
            end
        end
        for _,n in pairs(group.direct_targets or {}) do metrics.single_hit=math.max(metrics.single_hit or 0,n) end
        if c.category=="melee" and struck>1 then metrics.melee_cleave=swung end
        for stat,n in pairs(metrics) do
            armour_best(self,c,rows,armour,stat,n,stat=="explosive_hit"and not group.explosion_targets and a.blast_names or a.target_names,stat=="single_hit"and group.direct_targets or stat=="explosive_hit"and (group.explosion_targets or group.blast_targets) or group.targets,keys[2])
        end
    end
    for boss, damage in pairs(a.boss_damage) do
        if a.boss_health[boss] > 0 and damage >= a.boss_health[boss] then
            for _, row in ipairs(rows) do row.boss_attacks = row.boss_attacks + 1 end
            self.dirty = true
        end
    end
end

function Records:cancel(id)
    if not self.pending[id] then return false end
    self.pending[id].cancelled = true
    return self:resolve(id)
end

-- an attack cut short by the mission's end, or with a hit no attack can be told to own
function Records:settle(id)
    if not self.pending[id] then return false end
    self.pending[id].part = true
    return self:resolve(id)
end

function Records:resolve(id)
    local a = self.pending[id]
    if not a then return false end
    a.resolved = true
    while self.queue[1] and self.pending[self.queue[1]].resolved do
        local next_id = table.remove(self.queue, 1)
        self:commit(self.pending[next_id])
        self.pending[next_id] = nil
    end
    return true
end

-- a kill known to be one only after its hit was counted
function Records:late_kill(id,c)
    local a=self.pending[id];if a then a.kills=a.kills+1;return end
    local cur=self.current;cur.kills=cur.kills+1;self:best(c,"kills",cur.kills)
end

function Records:kill_run(c)
    self.data.kill_runs=self.data.kill_runs or {}
    local id=tostring(c.character)
    self.data.kill_runs[id]=self.data.kill_runs[id] or {current={special=0,elite=0,regular=0,total=0},best={special=0,elite=0,regular=0,total=0},class=c.class,name=c.character_name}
    local run=self.data.kill_runs[id]
    run.name=c.character_name or run.name
    return run
end
function Records:kill_credit(c,category,ranged)
    if not c or c.excluded then return false end
    
    if c.difficulty=="psykhanium" then return true end
    if self.mission then local m=self.mission;m.replay_kill_segments=m.replay_kill_segments or {{}};local segment=m.replay_kill_segments[#m.replay_kill_segments];segment.total=(segment.total or 0)+1;if category then segment[category]=(segment[category]or 0)+1 end;self.mission.kills=(self.mission.kills or 0)+1
        local kind=category=="regular"and (ranged and "horde_ranged"or "horde_melee")or category
        if kind then self.mission.kill_categories=self.mission.kill_categories or {};self.mission.kill_categories[kind]=(self.mission.kill_categories[kind]or 0)+1 end
    end
    local run=self:kill_run(c)
    local mode=Private.mode(c);local scoped=self:class_mode_streak(c.patch,mode,c.class);scoped.current.kill_run=(scoped.current.kill_run or 0)+1;scoped.best.kill_run=math.max(scoped.best.kill_run or 0,scoped.current.kill_run)
    local mode_record=self:mode_streak(c.patch,mode)
    mode_record.current.kill_run=(mode_record.current.kill_run or 0)+1;mode_record.best.kill_run=math.max(mode_record.best.kill_run or 0,mode_record.current.kill_run)
    run.current.total=run.current.total+1
    if category=="special" or category=="elite" or category=="regular" then run.current[category]=run.current[category]+1 end
    local improved=false
    for stat,n in pairs(run.current) do if n>(run.best[stat] or 0) then run.best[stat]=n;improved=true end end
    self.dirty=true
    return improved
end
function Records:reset_kill_run(c)
    if self.mission then self.mission.replay_kill_segments=self.mission.replay_kill_segments or {{}};table.insert(self.mission.replay_kill_segments,{})end
    if not c or c.difficulty=="psykhanium" then return end
    local run=self:kill_run(c)
    local mode=Private.mode(c)
    self:class_mode_streak(c.patch,mode,c.class).current.kill_run=0
    self:mode_streak(c.patch,mode).current.kill_run=0
    for stat in pairs(run.current) do run.current[stat]=0 end
    self.dirty=true
end

-- Server-only blasts have no client shot grouping. This metric is explicitly one target report. A direct hit no shot was matched to is
-- told by stat, and is one report too.
function Records:reported_explosion_hit(c,e,direct)
    local n=e.damage
    if not self:accept(c) or type(n)~="number" or n~=n or n<=0 or n>=math.huge or e.armour=="void_shield" then return end
    local stat=direct or "explosive_single_hit"
    self:best(c,stat,n)
    armour_best(self,c,self:rows_for(c),tostring(e.armour or "unknown"),stat,n)
end

end
