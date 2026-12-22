local C={}
local incapacitated={knocked_down=true,dead=true,hogtied=true}
-- held by an enemy or a ledge: not standing, but not down either
local disabled={pounced=true,netted=true,mutant_charged=true,consumed=true,grabbed=true,warp_grabbed=true,vortex_grabbed=true,ledge_hanging=true}
-- held in a way the game ends the mission over, once nobody else can fight
local lost={netted=true,ledge_hanging=true,warp_grabbed=true}
-- stands whose owner was free to fight in them, not already held as the last teammate went down
local fought=setmetatable({},{__mode="k"})
function C.sample(m,states,own)
 if not m or not own or m.context.difficulty=="psykhanium"then return end
 local own_state=states[own];if not own_state then return end
 m.clutches=m.clutches or {episodes=0,seen=false,failed_stands=0};local c=m.clutches
 local own_ready=not incapacitated[own_state]and not disabled[own_state]
 local living,down,unknown,has_down=0,{},false,false
 for id,state in pairs(states)do if state=="unknown"then unknown=true elseif incapacitated[state]then if id~=own then down[id]=true;if state=="knocked_down"then has_down=true end end elseif id==own or not disabled[state]then living=living+1 end end
 -- a stand begins only once its owner is free to fight, so two held as the rest go down are neither the last one standing
 local standing=not unknown and not incapacitated[own_state]and living==1 and next(down)~=nil and (own_ready or c.standing==true)
 if standing and not c.standing then c.attempts=(c.attempts or 0)+1;fought[c]=nil end
 if standing and own_ready then fought[c]=true end
 -- a stand fails only when the last one standing goes down; one a teammate got back up from is a clutch, won or lost
 if c.standing and not standing and incapacitated[own_state]then c.failed_stands=(c.failed_stands or 0)+1 end;c.standing=standing
 if c.active and not unknown and own_ready and living==1 and next(down)and not has_down then c.active_kind="full"end
 if c.active then
  if incapacitated[own_state]or own_state=="unknown"then c.active=nil
  else
   -- a held teammate freed meanwhile could do the revive, so the stand is over
   local others=living-1;for id in pairs(c.active)do local state=states[id];if state and state~="unknown"and not incapacitated[state]and not disabled[state]then others=others-1 end end
   if others>0 and not unknown then c.active=nil end
  end
  if c.active then for id in pairs(c.active)do local state=states[id];if state and state~="unknown"and not incapacitated[state]then if m.clutch_bot_recovered and m.clutch_bot_recovered[id]then c.active=nil;break end;c.episodes=c.episodes+1;local field=c.active_kind=="full"and "full_episodes"or "semi_episodes";c[field]=(c[field]or 0)+1;c.active=nil;break end end end
 end
 if not unknown and own_ready and living==1 and next(down)and not c.active then c.active=down;c.active_kind=has_down and "semi"or "full";c.seen=true end
end
-- the mission is lost with a stand still open: it failed when its owner was caught in it
function C.lost(c,state)if type(c)=="table"and c.standing and fought[c]and lost[state]then c.failed_stands=(c.failed_stands or 0)+1;c.standing=false end end
-- a saved match's failed stands; a match saved before they were kept: its stands less the ones a teammate got back up from
function C.failed(c)return type(c)=="table"and (tonumber(c.failed_stands)or math.max(0,(tonumber(c.attempts)or 0)-(tonumber(c.episodes)or 0)))or 0 end
-- a saved match's clutches as its pages show them: full and semi, and in a loss the stands that failed; yours under "me", a teammate's by character id
function C.shown(run,won)
 local out={};if type(run)~="table"then return out end
 if won==nil then won=run.victory==true end
 local function put(key,c)
  if type(c)~="table"then return end
  local e={full=tonumber(c.full_episodes)or 0,semi=tonumber(c.semi_episodes)or 0,failed=won and 0 or C.failed(c)}
  if e.full+e.semi+e.failed>0 then out[key]=e end
 end
 if type(run.operative_clutches)=="table"then for _,p in pairs(run.operative_clutches)do if type(p)=="table"then
  if p.personal then put("me",p.clutches)elseif p.character_id~=nil then put(tostring(p.character_id),p.clutches)end end end end
 if not out.me then put("me",run.clutches)end
 return out
end
function C.text(c)
 if type(c)~="table"then return nil end
 local p={};local function k(n,one)return n.." "..one..(n==1 and ""or "es")end
 if c.full>0 then p[#p+1]=k(c.full,"Full Clutch")end;if c.semi>0 then p[#p+1]=k(c.semi,"Semi-Clutch")end
 if c.failed>0 then p[#p+1]=k(c.failed,"Failed Clutch")end
 return #p>0 and table.concat(p,", ")or nil
end
return C
