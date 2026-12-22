-- Information Overload: a class's talent tree from the game's own layout and node art, a build's picks lit, and the talent screen's hover card on every node.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local D=mod:io_dofile(base.."io_view_definitions")
local Overview=mod:io_dofile(base.."io_overview")
local Tip=mod:io_dofile(base.."io_game_tip")
local C=D.c
local T={}
local ICON="content/ui/materials/frames/talents/talent_icon_container"
-- the node art as talent_builder_view_settings and _node_definitions name it since 7 December 2026, under frames/talents/nodes/
local FRAME,MASK="content/ui/textures/frames/talents/nodes/circular_frame","content/ui/textures/frames/talents/nodes/circular_frame_mask"
local SMALL_SELECTED,ROUND_SELECTED="content/ui/materials/frames/talents/nodes/circular_small_frame_selected","content/ui/materials/frames/talents/nodes/circular_frame_selected"
-- a stat boost is its own small disc, as the talent screen draws it, not an icon in a frame; the game draws an iconic node with the stat node's definition
local SMALL_BG="content/ui/materials/frames/talents/nodes/circular_small_bg"
local SMALL={stat=true,iconic=true}
-- the talent screen's paths: a picked one pale with a glow round it, the rest dark
local WHITE,LINE,LIT,GLOW=D.rgba(255,255,255),D.rgba(42,55,59),D.rgba(224,250,255),D.rgba(99,167,176,.7)
local trees={}
-- the talent screen's frames and each class's icons sit in packages the game may not have loaded, in a mission above all; they are held while the panel draws a tree
local VIEW_PACKAGE="packages/ui/views/talent_builder_view/talent_builder_view"
-- each tree's layout file and the package holding its icons, as the class names them; the Stimm Lab's centre frame is in its own screen's package
local PATHS={main={"talent_layout_file_path","talents_package_path"},stimm={"specialization_talent_layout_file_path","specialization_talent_package_path","packages/ui/views/broker_stimm_builder_view/broker_stimm_builder_view"}}
-- shared by every copy io_dofile runs and kept over a mods reload, so one release frees every package any copy loaded
local held=mod.persistent_table and mod:persistent_table("io_talent_held")or {}
local function art_ready(tree)
 local pm=Managers and Managers.package;if not pm then return true end
 local ready,list=true,{VIEW_PACKAGE,tree.arch[PATHS[tree.which][2]],PATHS[tree.which][3]}
 for i=1,3 do local p=list[i];if type(p)=="string"then
  if not held[p]then local ok,id=pcall(pm.load,pm,p,"information_overload",nil);if ok then held[p]=id end end
  local ok,done=pcall(pm.has_loaded,pm,p);if not (ok and done)then ready=false end
 end end
 return ready
end
local function loaded(kind,path)return path==nil or not (Application and Application.can_get_resource)or Application.can_get_resource(kind,path)end
function T.release()local pm=Managers and Managers.package;for p,id in pairs(held)do if pm then pcall(pm.release,pm,id)end;held[p]=nil end end
mod.io_release_talent_art=T.release
local function game(path)local ok,m=pcall(require,path);return ok and type(m)=="table"and m or nil end
local function valid(s)return type(s)=="string"and s~=""and not s:find("<unlocalized",1,true)end
-- a class's tree, read once: each node centred in the layout's units, with its kind's size, frame and colours; stimm asks for the Hive Scum's Stimm Lab instead of the talents
function T.load(name,which)
 if type(name)~="string"then return nil end
 which=PATHS[which]and which or "main";local key=name.."|"..which
 if trees[key]~=nil then return trees[key]or nil end
 local tree=false
 local archetypes=game("scripts/settings/archetype/archetypes");local arch=archetypes and archetypes[name]
 local path=arch and arch[PATHS[which][1]]
 local layout=type(path)=="string"and game(path)
 local settings=game("scripts/ui/views/talent_builder_view/talent_builder_view_settings");local by_type=settings and settings.settings_by_node_type
 if layout and type(layout.nodes)=="table"and type(by_type)=="table"then
  local cls=type(arch.archetype_name)=="string"and Localize(arch.archetype_name)
  tree={name=name,key=key,which=which,arch=arch,class=valid(cls)and cls or Overview.class_names[name]or name,nodes={},by_name={}}
  for _,n in ipairs(layout.nodes)do
   local s=by_type[n.type]or by_type.default or {};local size=type(s.size)=="table"and s.size[1]or 80
   local node={name=n.widget_name,type=n.type,talent=n.talent,icon=n.icon,cost=n.cost or 0,children=n.children or {},x=(n.x or 0)+size/2,y=(n.y or 0)+size/2,size=size,s=s}
   if node.name then tree.nodes[#tree.nodes+1]=node;tree.by_name[node.name]=node end
  end
  if #tree.nodes==0 then tree=false end
 end
 trees[key]=tree;return tree or nil
end
-- the class a saved build belongs to: saved with it, else the one class whose talents hold every talent it names
function T.class_of(snapshot,hint)
 if type(snapshot.archetype)=="string"then return snapshot.archetype end
 local archetypes=game("scripts/settings/archetype/archetypes");if not archetypes then return hint end
 if hint and archetypes[hint]then return hint end
 local found
 for name,arch in pairs(archetypes)do if type(arch)=="table"and type(arch.talents)=="table"then local all=true
  for _,t in ipairs(snapshot.talents or {})do if t.id and not arch.talents[t.id]then all=false;break end end
  if all and #(snapshot.talents or {})>0 then if found then return hint end;found=name end
 end end
 return found or hint
end
-- true when a saved list, "A, B", names the talent whole: a name can hold a comma of its own
local function tidy(s)return (tostring(s or ""):gsub("%s*,%s*",", "):match("^%s*(.-)%s*$"))end
function T.lists(text,name)name=tidy(name);return name~=""and (", "..tidy(text)..", "):find(", "..name..", ",1,true)~=nil end
-- the nodes a saved build picked and the points they cost; a node the layout no longer has, or a build saved before nodes were named, is matched by talent, stat boosts left out as they repeat
-- a build saved before talents were kept at all has only its blitz, ability, aura and keystone by name; those nodes are lit, points left unknown, and the count of them comes back third
local NAMED={tactical="blitz",ability="ability",ability_choice="ability",aura="aura",keystone="keystone",keystone_small="keystone"}
function T.picked(tree,snapshot)
 local set,points,by_talent={},0,{}
 for _,n in ipairs(tree.nodes)do if n.type=="start"then set[n.name]=true elseif n.type~="stat"and n.talent then by_talent[n.talent]=by_talent[n.talent]or n end end
 local talents=type(snapshot.talents)=="table"and snapshot.talents or {}
 if #talents==0 then
  if tree.which~="main"then return set,0 end
  local found=0
  -- an Act of Faith is saved under the slot it filled, the ability or the blitz
  for _,n in ipairs(tree.nodes)do local field=NAMED[n.type];if field and (T.lists(snapshot[field],T.name(tree,n))or n.type=="ability_choice"and T.lists(snapshot.blitz,T.name(tree,n)))then set[n.name]=true;found=found+1 end end
  return set,nil,found
 end
 for _,t in ipairs(talents)do
  local n=t.node and tree.by_name[t.node]or t.id and by_talent[t.id]
  if n and not set[n.name]then set[n.name]=true;points=points+(n.cost or 0)end
 end
 return set,points
end
function T.card(tree,n,on,extra)
 local Parser=game("scripts/ui/views/talent_builder_view/utilities/talent_layout_parser")
 local def=tree.arch.talents and tree.arch.talents[n.talent]
 local kind=n.type=="start"and (tree.which=="stimm"and "Stimm Lab"or "Class")or valid(n.s.display_name)and Localize(n.s.display_name)or "Talent"
 local name,text
 if n.type=="start"and not def then name,text=tree.class,"Where every path starts."
 elseif def and Parser then
  local ok,t=pcall(Parser.talent_title,def,1);name=ok and valid(t)and t or nil
  local colour=Color and Color.ui_terminal and Color.ui_terminal(255,true)
  ok,t=pcall(Parser.talent_description,def,1,colour);text=ok and valid(t)and t or nil
 end
 return {kind=kind,name=name or kind,text=text,more=extra and {{"In This Match",extra}}or nil,status=n.type=="start"and "Start"or on and "Picked"or "Not Picked",lit=on}
end
-- a build saved before the Dauntless's Acts of Faith were listed by slot names neither as a blitz; its tree takes one in each slot, so of its two
-- the one not listed as the ability, else the second picked, is the blitz, as Copy Build puts it; the node's name, or false, kept per build
local function faith_blitz(tree,snapshot)
 tree.faith=tree.faith or setmetatable({},{__mode="k"})
 local v=tree.faith[snapshot];if v~=nil then return v end
 local picks,seen={},{}
 for _,t in ipairs(type(snapshot.talents)=="table"and snapshot.talents or {})do
  local x=t.node and tree.by_name[t.node]
  if not x and t.id then for _,c in ipairs(tree.nodes)do if c.talent==t.id and c.type~="start"and c.type~="stat"then x=c;break end end end
  if x and x.type=="ability_choice"and not seen[x.name]then seen[x.name]=true;picks[#picks+1]={node=x.name,name=t.name or T.name(tree,x)}end
 end
 v=false
 if #picks==2 and not T.lists(snapshot.blitz,picks[1].name)and not T.lists(snapshot.blitz,picks[2].name)then
  v=(T.lists(snapshot.ability,picks[2].name)and not T.lists(snapshot.ability,picks[1].name)and picks[1]or picks[2]).node end
 tree.faith[snapshot]=v;return v
end
-- the slot an Act of Faith filled, "ability" or "blitz", for an ability_choice node or a modifier under one, else nil; the build keeps it in its saved names,
-- a choice named among its blitzes the blitz and any other the ability, the node's own target_slot; a modifier goes with the choice above it, as the talent screen ties them
function T.slot(tree,n,snapshot)
 if n.type~="ability_choice"and n.type~="ability_choice_modifier"then return end
 local up=tree.up
 if not up then up={};for _,p in ipairs(tree.nodes)do for _,c in ipairs(p.children or {})do up[c]=up[c]or {};up[c][#up[c]+1]=p end end;tree.up=up end
 local seen={}
 while n and n.type=="ability_choice_modifier"and not seen[n.name]do seen[n.name]=true
  local above;for _,p in ipairs(up[n.name]or {})do if p.type=="ability_choice"or p.type=="ability_choice_modifier"and not above then above=p end end;n=above end
 if not n or n.type~="ability_choice"then return "ability"end
 -- by the talent's own saved name, which stays in the language the match was saved in
 local name
 for _,t in ipairs(type(snapshot.talents)=="table"and snapshot.talents or {})do if t.node==n.name or t.id and t.id==n.talent and not tree.by_name[t.node]then name=t.name;break end end
 if T.lists(snapshot.blitz,name or T.name(tree,n))then return "blitz"end
 return faith_blitz(tree,snapshot)==n.name and "blitz"or "ability"
end
-- a node's name alone, kept once read
function T.name(tree,n)
 tree.names=tree.names or {};local s=tree.names[n.name]
 if not s then s=T.card(tree,n,true).name;tree.names[n.name]=s end
 return s
end
local function hl_material(n)if SMALL[n.type]then return SMALL_SELECTED end;return n.s.selected_material or ROUND_SELECTED end
-- the tree's bounds in layout units and its smallest node, worked out once
function T.extent(tree)
 local e=tree.ext
 if not e then local x0,y0,x1,y1,m=math.huge,math.huge,-math.huge,-math.huge,math.huge
  for _,n in ipairs(tree.nodes)do local r=n.size/2;x0=math.min(x0,n.x-r);x1=math.max(x1,n.x+r);y0=math.min(y0,n.y-r);y1=math.max(y1,n.y+r);m=math.min(m,n.size)end
  e={x0,y0,x1,y1,m};tree.ext=e end
 return e[1],e[2],e[3],e[4],e[5]
end
-- the room a node has at scale k for its click, half the nearest centre, worked out once per scale
local function room(tree,k)
 local f=tree.room
 if not f or f.k~=k then
  local near,ns=math.huge,tree.nodes
  for i=1,#ns do local a=ns[i];for j=i+1,#ns do local b=ns[j];near=math.min(near,math.max(math.abs(a.x-b.x),math.abs(a.y-b.y))*k)end end
  f={k=k,r=near/2};tree.room=f
 end
 return f
end
-- a node's rate: a pie under its art, a dim disc in the links' colour and over it a gold wedge from the top clockwise to the rate; the art hides the middle, so only a thin rim shows
-- the art's edge as a share of its square, the innermost of each frame's outline as the 7 December 2026 textures draw it; a small stat disc, and the plain dot drawn while art loads
T.ART={circular_frame=.385,hex_frame=.38,square_frame=.383,quatrefoil_frame=.38,diamond_frame=.27,small=.196,dot=.38}
-- the rim shows T.RIM past the art's edge and its gold runs T.TUCK in under it; the canvas has no arc, so the gold is short turned rects about four units long, worked out once per node, size and rate
T.GOLD,T.TRACK=D.rgba(216,180,106),LINE
T.RIM,T.TUCK,T.TRACK_Z,T.ARC_Z=2,1,5.5,5.6
local TAU=2*math.pi
local function art_of(n)local a=n.art;if not a then a=T.ART[(n.s.frame or FRAME):match("[^/]+$")]or T.ART.circular_frame;n.art=a end;return a end
local function segs(out,a0,a1,r,n,t)
 local d=(a1-a0)/n;local len,rm=2*r*math.sin(d/2)+t*math.tan(d/2),r*(1+math.cos(d/2))/2
 for i=0,n-1 do local m=a0+(i+.5)*d;out[#out+1]={rm*math.sin(m),-rm*math.cos(m),len,m}end
end
local function ring_of(n,s,rate,a)
 local g=n.ring
 if not g or g.s~=s or g.rate~=rate or g.a~=a then
  local R,t=a*s+T.RIM,T.RIM+T.TUCK;local r=R-t/2;local full=math.max(12,math.min(48,math.ceil(TAU*r/4)))
  local cut=TAU*math.max(0,math.min(1,rate));g={s=s,rate=rate,a=a,R=R,t=t,arc={}}
  if cut>0 then segs(g.arc,0,cut,r,math.max(1,math.ceil(full*cut/TAU-1e-9)),t)end
  n.ring=g
 end
 return g
end
local function rim(cv,cx,cy,g)
 cv.z=T.TRACK_Z;cv:circle(cx,cy,g.R,T.TRACK,nil,true)
 local t,out=g.t,cv.under
 for _,p in ipairs(g.arc)do local len=p[3];out[#out+1]={pass_type="rotated_rect",style={color=D.copy(T.GOLD),offset={cx+p[1]-len/2,cy+p[2]-t/2,T.ARC_Z},size={len,t},angle=D.angle_sign*p[4],pivot={len/2,t/2}}}end
end
-- the whole tree fitted into the box; opt.hl names a node drawn ringed and opt.rings a set of them, opt.extra(node) gives a node's In This Match line,
-- opt.rate(node) the share its rim fills, a pick or win rate, or nil for none, the box kept clear of whatever a small node's rim shows past its square, opt.status(node) the card's status line
function T.draw(view,cv,tree,picked,x,y,w,h,opt)
 opt=opt or {}
 local x0,y0,x1,y1,m=T.extent(tree)
 local k=math.min(w/(x1-x0),h/(y1-y0))
 local pad=opt.rate and math.max(0,T.RIM+.5-(.5-T.ART.circular_frame)*m*k)or 0
 if pad>0 then k=math.min((w-2*pad)/(x1-x0),(h-2*pad)/(y1-y0))end
 local ox,oy=x+(w-(x1-x0)*k)/2-x0*k,y+(h-(y1-y0)*k)/2-y0*k
 local fit=room(tree,k)
 local ready=art_ready(tree);if not ready then view.redraw_at=(view.now or 0)+.5 end
 local z=cv.z;cv.z=5
 local lit={}
 for _,n in ipairs(tree.nodes)do for _,c in ipairs(n.children)do local m=tree.by_name[c]
  if m then local l={ox+n.x*k,oy+n.y*k,ox+m.x*k,oy+m.y*k};if picked[n.name]and picked[m.name]then lit[#lit+1]=l else cv:line(l[1],l[2],l[3],l[4],math.max(1.5,6*k),LINE,nil,true)end end
 end end
 for _,l in ipairs(lit)do cv:line(l[1],l[2],l[3],l[4],math.max(3,10*k),GLOW,nil,true);cv:line(l[1],l[2],l[3],l[4],math.max(1.5,4*k),LIT,nil,true)end
 for _,n in ipairs(tree.nodes)do
  local cx,cy,s,on=ox+n.x*k,oy+n.y*k,n.size*k,picked[n.name]==true
  cv.z=6
  local frame,mask,a=n.s.frame or FRAME,n.s.icon_mask or MASK,T.ART.dot
  -- the art drawn is the art the card shows, lit; none while it loads
  local art
  -- while the art loads only the lines show: no dot and no rim, never a texture the game can't find
  if not ready then
  elseif n.type=="start"then if n.icon and loaded("material",n.icon)then cv:texture(n.icon,cx-s/2,cy-s/2,s,s,WHITE)else cv:circle(cx,cy,s*a,C.gold_hi)end
  elseif SMALL[n.type]then if loaded("material",SMALL_BG)then a=T.ART.small;art="small";cv:texture(SMALL_BG,cx-s/2,cy-s/2,s,s,WHITE,nil,nil,{saturation=1,intensity=on and 0 or -.8,frame_intensity=on and 1 or .45})else cv:circle(cx,cy,s*a,on and C.gold_hi or C.frame)end
  elseif loaded("material",ICON)and loaded("texture",n.icon)and loaded("texture",frame)and loaded("texture",mask)and loaded("texture",n.s.gradient_map)then
   a=art_of(n);art="icon";cv:texture(ICON,cx-s/2,cy-s/2,s,s,WHITE,nil,nil,{icon=n.icon,frame=frame,icon_mask=mask,gradient_map=n.s.gradient_map,saturation=1,intensity=on and 0 or -.8,frame_intensity=on and 1 or .45})
  else cv:circle(cx,cy,s*a,on and C.gold_hi or C.frame)end
  local t=ready and opt.rate and n.type~="start"and opt.rate(n);if t then rim(cv,cx,cy,ring_of(n,s,t,a))end
  -- every pick wears the talent screen's selected ring in gold, so a build reads at a glance; the node named by opt.hl rings white over it
  -- the build's own picks wear the game's selected ring, but not over Build History's gold pick-rate rims
  if on and not opt.rate and n.type~="start"and ready and loaded("material",hl_material(n))then cv.z=7;cv:texture(hl_material(n),cx-s/2,cy-s/2,s,s,C.gold_hi)end
  if (opt.hl==n.name or opt.rings and opt.rings[n.name])and ready and loaded("material",hl_material(n))then cv.z=7;cv:texture(hl_material(n),cx-s/2,cy-s/2,s,s,C.value)end
  local r=math.min(math.max(s/2,9),fit.r);local extra=opt.extra and opt.extra(n)
  local stats=opt.stats and opt.stats(n)
  local status=opt.status and opt.status(n)
  local key="talent|"..tree.key.."|"..n.name.."|"..tostring(on).."|"..tostring(extra).."|"..tostring(status).."|"..tostring(art)
  for _,row in ipairs(stats or {})do key=key.."|"..row[2]end
  view:_hit("base",cx-r,cy-r,2*r,2*r,opt.pick and opt.pick(n),nil,nil,Tip.lines(key,function()
   local card=T.card(tree,n,on,extra)
   if stats then card.more=stats end
   if opt.status and n.type~="start"then card.status=status end
   if art=="small"then card.art={SMALL_BG,{saturation=1,intensity=0,frame_intensity=1}}
   elseif art=="icon"then card.art={ICON,{icon=n.icon,frame=frame,icon_mask=mask,gradient_map=n.s.gradient_map,saturation=1,intensity=0,frame_intensity=1}}end
   return card
  end),"io_tn:"..n.name)
 end
 cv.z=z
end
return T
