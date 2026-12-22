-- Information Overload: a match's Build tab: an operative's weapons, curios and talent tree, and what the talents did where the match recorded it.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local D=mod:io_dofile(base.."io_view_definitions")
local Data=mod:io_dofile(base.."io_data_missions")
local People=mod:io_dofile(base.."mission_presentation")
local Loadouts=mod:io_dofile(base.."operative_loadout")
local Tree=mod:io_dofile(base.."talent_tree")
local Tip=mod:io_dofile(base.."io_game_tip")
local Attribution=mod:io_dofile(base.."attribution_presentation")
local Squad=mod:io_dofile(base.."squad_builds")
local Labels=mod:io_dofile(base.."saved_labels")
local Names=mod:io_dofile(base.."attribution_blessing_names")
local C,F=D.c,D.font
local TURN=3.5
local TOP_H,GAP,TREE_W=160,10,300
local function plain(s)return (tostring(s or ""):gsub("{#[^}]*}",""))end
local function you_first(a,b)if a.you~=b.you then return a.you==true end;return a.label<b.label end
local function split(s,sep)local out={};for p in (tostring(s or "")..sep):gmatch("(.-)"..sep)do p=p:match("^%s*(.-)%s*$");if p~=""and not Labels.none(p)and p:lower()~="unavailable"then out[#out+1]=p end end;return out end
local function blessings(s)local out={};for _,p in ipairs(Names(s))do if not Labels.none(p)and p:lower()~="unavailable"then out[#out+1]=p end end;return out end
-- game text drawn in its colours while it fits, else cut down as plain text
local function line(view,cv,s,x,y,w,h,size,c,font)
 s=tostring(s);if view:_w(s,size,font)>w then s=view:_fit(plain(s),size,w,font)end
 cv:text(s,x,y,w+40,h,size,c,"left",font)
end
local function operatives(view,cv,popup,run,tracker,st)
 local c=run.context;local members=run.party_records and run.party_records.members or {}
 local roster,identities=c.operative_roster or {},c.operative_identities or {}
 local squad,by=Squad.squad(run)
 local ids,opts={},{}
 for _,e in ipairs(squad)do ids[e.id]=true end
 for id in pairs(identities)do ids[id]=true end
 for id in pairs(roster)do ids[id]=true end
 for id in pairs(members)do ids[id]=true end
 if c.character then ids[tostring(c.character)]=true end
 for id in pairs(ids)do
  local e=by[tostring(id)];local member=members[id]or {};local you=member.personal==true or tostring(id)==tostring(c.character)or e~=nil and e.you
  local legacy_name=not you and e and e.legacy and e.id
  local cls=member.class or (identities[id]or {}).class or (roster[id]or {}).class or e and e.class or nil
  opts[#opts+1]={value=tostring(id),label=legacy_name or People.name(c,id,tracker,member.class),you=you,class=cls}
 end
 table.sort(opts,you_first)
 local current=opts[1];for _,o in ipairs(opts)do if o.value==st.build then current=o end end
 if current then for _,o in ipairs(opts)do o.current=current.value end
  Data.dropdown(view,cv,popup,"io_run_build",1010,D.row2,280,"Operative:",current.label,opts,function(v)st.build=v end)
 end
 if not current then return end
 local e=by[current.value]
 return e and e.snap,current.you and c.class or current.class,current
end
local function weapon(view,cv,x,y,w,h,title,snap,id,attribution)
 view:_card(cv,x,y,w,h,title)
 local cx,cw=x+36,w-72
 line(view,cv,snap[id]or "Item Unavailable",cx,y+42,cw,26,16,snap[id]and C.value or C.muted)
 local ry=y+70
 for i,p in ipairs(split(snap[id.."_perk_details"]or snap[id.."_perks"],"/"))do if i>2 then break end;line(view,cv,p,cx,ry,cw,20,14,C.value,F.medium);ry=ry+20 end
 local names=blessings(snap[id.."_blessings"]);if #names==0 then return end
 -- each blessing opens its text, as the game words it now, when the pointer rests on it; an older match's are matched by name
 local by=y+h-42;local lw=view:_w("Blessings",14);cv:text("Blessings",cx,by,lw+6,22,14,C.gold)
 local bx,room=cx+lw+10,cw-lw-10;local all=table.concat(names,", ");local traits=Loadouts.blessing_refs(snap,id)
 cv:text(view:_fit(all,14,room,F.medium),bx,by,room+40,22,14,C.label,"left",F.medium)
 for i,name in ipairs(names)do
  local x0=bx+(i>1 and view:_w(table.concat(names,", ",1,i-1)..", ",14,F.medium)or 0);local x1=math.min(bx+room,x0+view:_w(name,14,F.medium))
  local text=x1-x0>10 and Loadouts.trait_text(traits[i])
  local measured=text and Attribution.lines(attribution,nil,(name:gsub(" [IV]+$","")),id,traits[i]and traits[i].id)
  if text then view:_hit("base",x0,by,x1-x0,22,nil,{under=C.value},nil,Tip.lines("blessing|"..name.."|"..text.."|"..tostring(measured),function()return {kind="Blessing",name=name,text=text,more=measured and {{"In This Match",measured}}or nil}end))end
 end
end
-- the curios, one at a time: they turn every few seconds while the pointer is off them, and 1 2 3 holds one; st is the operative's own, so each keeps its place
local function curios(view,cv,x,y,w,h,snap,st)
 view:_card(cv,x,y,w,h,"Curios")
 local list={}
 for i=1,3 do local id="curio_"..i;local name,bonus=snap[id],snap[id.."_blessings"]
  if name or bonus or snap[id.."_perks"]then
   local kind=Labels.known(bonus)and not Labels.none(bonus)and bonus or name or "Curio Bonus Unavailable"
   local perks=split(snap[id.."_perks"],"/");local sorted={};for j,p in ipairs(perks)do sorted[j]=plain(p)end;table.sort(sorted)
   list[#list+1]={slot=i,kind=kind,perks=perks,key=plain(kind).."|"..table.concat(sorted,"|")}
  end
 end
 if #list==0 then cv:text("No curios were saved for this operative.",x+36,y+44,w-72,24,14,C.muted,"left",F.medium);return end
 local alike=true;for _,c in ipairs(list)do if c.key~=list[1].key then alike=false end end
 local n=#list;local at=math.min(st.curio or 1,n)
 if n>1 and not alike then
  view:_hit("base",x,y,w,h,nil,nil,nil,nil,"io_curio")
  if not st.curio_hold and view.io_hkey~="io_curio"then local now=view.now or 0
   -- a turn missed by more than a moment was missed off the tab, so the wait starts again rather than flipping the moment the tab shows
   if not st.curio_next or now-st.curio_next>.5 then st.curio_next=now+TURN elseif now>=st.curio_next then at=at%n+1;st.curio_next=now+TURN end
   view.redraw_at=math.min(view.redraw_at or math.huge,st.curio_next)
  else st.curio_next=nil end
  for i,c in ipairs(list)do local bx,on=x+w-14-(n-i+1)*30,i==at
   cv.z=6;cv:rect(bx,y+14,26,20,on and C.fill_s or C.fill);cv:edges(bx,y+14,26,20,1,on and C.sel or C.frame)
   cv:text(tostring(c.slot),bx,y+14,26,20,13,on and C.gold_hi or C.value,"center")
   view:_hit("base",bx,y+14,26,20,function()st.curio,st.curio_hold=i,true;return true end,not on and {bg=C.fill_h,edge=C.hover}or nil,nil,nil,"io_curio")
  end
 end
 st.curio=at
 local c,cx,cw=list[at],x+36,w-72
 local same=0;for _,o in ipairs(list)do if o.kind==c.kind then same=same+1 end end
 local tag=same<n and same.." Of "..n or nil;local tw=tag and view:_w(tag,13,F.medium)+10 or 0
 line(view,cv,c.kind,cx,y+42,cw-tw,26,16,C.value)
 if tag then cv:text(tag,cx+math.min(view:_w(c.kind,16),cw-tw)+10,y+44,tw,24,13,C.muted,"left",F.medium)end
 local ry=y+70
 for i,p in ipairs(c.perks)do if i>3 then break end;line(view,cv,p,cx,ry,cw,20,14,C.value,F.medium);ry=ry+20 end
 local twin;for _,o in ipairs(list)do if o~=c and o.key==c.key then twin=twin or o.slot end end
 if alike and n>1 then cv:text(n==2 and "Both Curios Alike."or "All "..n.." Curios Alike.",cx,y+h-30,cw,20,13,C.muted,"left",F.medium)
 elseif twin then cv:text("Same As Curio "..twin..".",cx,y+h-30,cw,20,13,C.muted,"left",F.medium)end
end
-- what each talent did, the rows Attribution.report made from the match's attribution: {node=,detail=,figure=,extra=}
local function node_rows(report)
 local rows={};for _,r in ipairs(type(report)=="table"and type(report.rows)=="table"and report.rows or {})do if r.node then rows[#rows+1]=r end end
 return rows
end
-- each node's lines, its rows' own lines one under another
local function lines_by_node(rows)
 local by={};for _,r in ipairs(rows)do local t=r.extra or r.detail;if t then by[r.node]=by[r.node]and by[r.node].."\n"..t or t end end
 return by
end
-- the build's picks by kind, for a match with no talent figures: read off the trees, or for a build saved before talents were kept, off its saved names
local KINDS={{"Combat Ability",{ability=1,ability_modifier=1},"ability"},{"Blitz",{tactical=1,tactical_modifier=1},"blitz"},{"Aura",{aura=1,aura_modifier=1},"aura"},
 {"Keystone",{keystone=1,keystone_small=1,keystone_modifier=1},"keystone"},{"Talents",{default=1}},{"Stat Boosts",{stat=1}},{"Stimm Lab",{broker_stimm=1}}}
-- an Act of Faith and its modifiers come under the slot the build put it in, the ability's or the blitz's
local function kind_type(tree,n,snap)
 local slot=Tree.slot(tree,n,snap);if not slot then return n.type end
 return (slot=="blitz"and "tactical"or "ability")..(n.type=="ability_choice_modifier"and "_modifier"or "")
end
local function picks(build,snap)
 local out,seen={},{};local saved=build.legacy or not build[1].tree
 for _,k in ipairs(KINDS)do local names,count,order={},{},{}
  local function add(name)if not count[name]then order[#order+1]=name end;count[name]=(count[name]or 0)+1 end
  if not saved then for _,b in ipairs(build)do if b.tree then for _,n in ipairs(b.tree.nodes)do if b.picked[n.name]and k[2][kind_type(b.tree,n,snap)]then add(Tree.name(b.tree,n))end end end end
  elseif k[3]then for _,v in ipairs(split(snap[k[3]],","))do add(v)end
  -- with no tree to read, the saved talents are listed, the ones named above left out
  elseif k[1]=="Talents"then for _,t in ipairs(type(snap.talents)=="table"and snap.talents or {})do if t.name and not seen[t.name]then add(t.name)end end end
  for _,name in ipairs(order)do seen[name]=true;names[#names+1]=name..(count[name]>1 and " ×"..count[name]or "")end
  if #names>0 then out[#out+1]={k[1],table.concat(names,", ")}end
 end
 return out
end
-- each node's kind as its card names it, kept once read
local function kind_of(tree,n)tree.kinds=tree.kinds or {};local k=tree.kinds
 if not k[n.name]then k[n.name]=n.type=="start"and (tree.which=="stimm"and "Stimm Lab"or "Class")or Tree.card(tree,n,true).kind end
 return k[n.name]
end
-- the measured talents in the order their rows come, the Stimm Lab one entry where its first node's rows come, its rows the summed block
local function measured(build,rows)
 local function node_of(name)for _,b in ipairs(build)do local n=b.tree and b.tree.by_name[name];if n then return n,b.tree,b end end end
 local ids,start={},nil
 for _,b in ipairs(build)do if b.tree and b.tree.which=="stimm"then for _,n in ipairs(b.tree.nodes)do if n.type=="start"then start=start or n else ids[n.name]=true end end end end
 local lines=start and Attribution.stimm_sum(rows,ids);local stimm=lines and {lines=lines,node=start.name}
 local items,seen,put={},{},false
 for _,r in ipairs(rows)do if not seen[r.node]then seen[r.node]=true
  if stimm and ids[r.node]then
   if not put then put=true;local rs={};for _,l in ipairs(stimm.lines)do rs[#rs+1]={detail=l.label,figure=l.value,extra=l.line}end
    items[#items+1]={node=start.name,name="Stimm Lab",kind="Stimm Lab",stimm=true,rs=rs}
   end
  else local n,tree=node_of(r.node);local rs={}
   for _,x in ipairs(rows)do if x.node==r.node then rs[#rs+1]={detail=x.detail,figure=x.figure or "",extra=x.extra or x.detail,main=x.main}end end
   items[#items+1]={node=r.node,name=n and Tree.name(tree,n)or "Unknown Talent",kind=n and kind_of(tree,n)or "Talent",rs=rs}
  end
 end end
 return items,stimm,node_of
end
-- the blessings' own lines in this match, a row each in the Spreadsheet
local function blessing_lines(snap,attribution)
 local out={}
 if not attribution then return out end
 for _,slot in ipairs({{"melee","Melee"},{"ranged","Ranged"}})do local traits=Loadouts.blessing_refs(snap,slot[1])
  for i,name in ipairs(blessings(snap[slot[1].."_blessings"]))do local lines=Attribution.lines(attribution,nil,(name:gsub(" [IV]+$","")),slot[1],traits[i]and traits[i].id)
   if lines then out[#out+1]={slot=slot[2],name=name,lines=lines,text=Loadouts.trait_text(traits[i])}end
  end
 end
 return out
end
local COLS={{"name","Talent",220},{"kind","Kind",130},{"measure","Measure",390},{"num","Result",100}}
local EVEN,BLESSING=D.rgba(216,229,207,.035),D.rgba(190,160,96)
local TRACK,BAR,NEG,HL_BAR,HL=D.rgba(60,78,57,.55),D.rgba(132,154,122),D.rgba(160,112,92),D.rgba(221,183,99),D.rgba(167,129,64,.16)
-- a row opened from the Spreadsheet: its card, as the talent screen words it, with what it did in this match under it
local function row_page(view,cv,x,y,w,h,card,st,key)
 if st.tt_page_at~=key then st.tt_page_at,st.tt_off_page=key,0 end
 local lx,lw=x+24,math.min(760,w-20)-28;local top,bottom=y+46,y+h-48
 local parts={}
 local function put(s,size,c,font,lh)for _,r in ipairs(Tip.rows(view,s,size,lw,font))do parts[#parts+1]={r,size,c,font,lh}end end
 local function gap(n,line)parts[#parts+1]={gap=n,line=line}end
 gap(4)
 if card.kind then parts[#parts+1]={card.kind,14,C.gold,F.medium,20}end
 put(card.name or "",30,C.value,F.title,38)
 if card.text and plain(card.text)~=""then gap(6);put(card.text,15,C.label,F.medium,22)end
 for _,m in ipairs(card.more or {})do gap(10,true);gap(11)
  if m[1]then parts[#parts+1]={m[1],14,C.muted,F.medium,20}end;put(m[2],15,C.value,F.body,22)
 end
 gap(14)
 local full=0;for _,p in ipairs(parts)do full=full+(p.gap or p[5])end
 view:_scroll_box(cv,st,"tt_off_page",x+10,top,w-20,bottom-top,full,function()
  local ry=top;cv.z=5
  for _,p in ipairs(parts)do
   if p.gap then if p.line then cv:rect(lx,ry+p.gap,lw,1,C.line,true)end;ry=ry+p.gap
   else cv:text(p[1],lx,ry,lw+200,p[5],p[2],p[3],"left",p[4]);ry=ry+p[5]end
  end
 end)
end
local function spreadsheet(view,cv,x,y,w,h,items,stimm,node_of,blessings,st,crumb_key)
 local all=Attribution.table_rows(items,blessings)
 local sort=type(st.tt_sort)=="table"and st.tt_sort or {k="num",dir=-1}
 Attribution.sort_rows(all,sort.k,sort.dir)
 local open;for _,r in ipairs(all)do if view.io_tt_page==crumb_key..r.i then open=r end end
 if open then
  -- the opened row names its way up in the crumbs, and Back or a click on Build closes it
  local cr=view.io_crumbs;if type(cr)=="table"and cr[#cr]then cr[#cr][2]=function()view.io_tt_page=nil end;cr[#cr+1]={open.name}end
  local card
  if open.bless then card={kind="Blessing · "..open.bless.slot,name=open.bless.name,text=open.bless.text,more={{"In This Match",open.extra}}}
  else local n,tree,b=node_of(open.node);local extra=open.sum and stimm and (function()local t={};for _,l in ipairs(stimm.lines)do t[#t+1]=l.line end;return table.concat(t,"\n")end)()or open.extra
   card=n and Tree.card(tree,n,b.picked[n.name]==true,extra)or {name=open.name,more={{"In This Match",extra}}}
   card.status=nil
  end
  local more={};for i,m in ipairs(card.more or {})do more[i]={m[1],Attribution.with_pct(Attribution.qd_line(m[2]))}end;card.more=more
  return row_page(view,cv,x,y,w,h,card,st,view.io_tt_page)
 end
 local L0,hy=x+10,y+46;local at,cx={},0
 for _,c in ipairs(COLS)do at[c[1]]=cx;cx=cx+c[3]end
 cv.z=5
 for _,c in ipairs(COLS)do local k=c[1];local right=k=="num";local on=sort.k==k;local hk="io_tt_sort:"..k
  local col=(on or view.io_hkey==hk)and C.value or C.muted;local cw=c[3]-8;local tx=L0+at[k]+4;local tw=math.min(cw,view:_w(c[2],13))
  cv:text(c[2],tx,hy,cw,22,13,col,right and "right"or "left")
  -- the column sorted by carries an arrow, down for largest or Z first, up for the other way
  if on then local ax=right and tx+cw-tw-14 or tx+tw+6
   for i=0,3 do local yy=sort.dir>0 and hy+9+i or hy+12-i;cv:rect(ax+3-i,yy,1+2*i,1,C.value,true)end
  end
  view:_hit("base",L0+at[k],hy,c[3],22,function()st.tt_sort=sort.k==k and {k=k,dir=-sort.dir}or {k=k,dir=right and -1 or 1};return true end,nil,nil,nil,hk)
 end
 cv:rect(L0,hy+21,w-20,1,C.frame,true)
 local top,bottom=y+69,y+h-48
 view:_scroll_box(cv,st,"tt_off_table",L0,top,w-20,bottom-top,#all*20,function(hit)
  for i,r in ipairs(all)do local ry=top+(i-1)*20
   if i%2==0 then cv.z=5;cv:rect(L0,ry,w-20,20,EVEN)end
   hit("base",L0,ry,w-20,20,function()view.io_tt_page=crumb_key..r.i end,{bg=C.row_h},nil,nil,r.node and "io_tn:"..r.node or nil)
   cv:text(view:_fit(r.name,13,212),L0+at.name+4,ry,252,20,13,C.value)
   cv:text(view:_fit(r.kind,13,122,F.medium),L0+at.kind+4,ry,162,20,13,r.bless and BLESSING or C.muted,"left",F.medium)
   cv:text(view:_fit(r.measure,13,382,F.medium),L0+at.measure+4,ry,422,20,13,C.label,"left",F.medium)
   cv:text(view:_fit(Attribution.fig_pct(r.fig),13,92),L0+at.num+4,ry,92,20,13,C.value,"right")
  end
  if #all==0 then cv:text("Nothing was measured for this build in this match.",L0+4,top+4,w-28,20,13,C.muted,"left",F.medium)end
 end)
end
local function coverage(view,cv,x,y,w,h,items,stimm,node_of,build,st,lines_of)
 local share,bonus=Attribution.coverage(items,stimm)
 local top=0;for _,b in ipairs(bonus)do top=math.max(top,math.abs(b.v))end;top=math.max(top,1e-9)
 local ly,lh=y+74,h-48-74
 -- a click lights the talent in both columns and brings the other column to it; the tree card turns to the tree that talent is on
 local function light(it,from)
  st.tt_hl=it.key
  if build[2]then st.tree=it.key=="stimm"and "stimm"or "main"end
  local other=from=="a"and bonus or share
  for j,o in ipairs(other)do if o.key==it.key then st[from=="a"and "tt_off_b"or "tt_off_a"]=math.max(0,(j-1)*22-lh/2+11);break end end
  return true
 end
 local function col(cx,head,list,which,scale)
  local seen,n={},0;for _,it in ipairs(list)do if not seen[it.key]then seen[it.key]=true;n=n+1 end end
  cv.z=5;cv:text(head,cx,y+46,300,24,16,C.gold)
  cv:text(n..(n==1 and " Talent"or " Talents"),cx+110,y+46,300,24,13,C.muted,"right",F.medium)
  cv:rect(cx,ly,410,1,C.frame,true)
  view:_scroll_box(cv,st,"tt_off_"..which,cx,ly+1,410,lh-1,#list*22,function(hit)
   for i,it in ipairs(list)do local ry=ly+1+(i-1)*22;local hl=st.tt_hl==it.key
    local n,tree,b=node_of(it.node);local extra=it.extra or lines_of[it.node]
    local tip=n and Tip.lines("talent|"..tree.key.."|"..n.name.."|"..tostring(extra),function()return Tree.card(tree,n,b.picked[n.name]==true,extra)end)
    cv.z=5;if hl then cv:rect(cx,ry,410,21,HL)end;cv:rect(cx,ry+21,410,1,C.line,true)
    local fn=function()return light(it,which)end
    hit("base",cx,ry,410,22,fn,{bg=C.row_h},nil,tip,"io_tn:"..tostring(it.node))
    cv:text(view:_fit(it.name,13,172),cx+4,ry,212,21,13,hl and C.gold_hi or C.value)
    cv.z=5;cv:rect(cx+182,ry+7,150,7,TRACK);cv.z=6;cv:rect(cx+182,ry+7,math.max(1,math.floor(150*math.min(1,scale(it))+.5)),7,hl and HL_BAR or it.v<0 and NEG or BAR)
    cv:text(it.text,cx+182+150,ry,410-182-150-4,21,12,C.value,"right")
    -- a count out of a total shows its percent, the count itself on hovering it
    if it.count then hit("base",cx+410-4-view:_w(it.text,12),ry,view:_w(it.text,12),22,fn,nil,nil,{it.count})end
   end
   if #list==0 then cv:text("No talent in this build measures this.",cx+4,ly+11,402,20,13,C.muted,"left",F.medium)end
  end,cx+410+3)
 end
 col(x+20,"Share Of Attacks",share,"a",function(it)return it.v end)
 col(x+450,"Average Bonus",bonus,"b",function(it)return math.abs(it.v)/top end)
end
local VIEWS={{"table","Spreadsheet"},{"bars","Coverage"}}
local function did(view,cv,x,y,w,h,build,snap,you,report,st,attribution,crumb_key)
 st=st or {}
 local title=you and "What Your Talents Did"or "What Their Talents Did"
 view:_card(cv,x,y,w,h,title)
 local rows=node_rows(report)
 local cx,cr=x+36,x+w-36
 -- a match can keep its blessings' figures and none of its talents'
 local mode=view.io_did_view=="bars"and "bars"or "table"
 local bless=(#rows==0 or mode=="table")and blessing_lines(snap,attribution)or {}
 if #rows==0 and #bless==0 then
  cv:text("Not recorded for this match.",cx,y+46,w-72,24,14,C.muted,"left",F.medium)
  -- the picks under it, a kind to a row, its names running on under one another
  -- each kind but the last leaves room under it for the line saying more did not fit
  local ry,lw=y+80,140;local list=picks(build,snap)
  for i,p in ipairs(list)do
   local rows_of=Tip.rows(view,p[2],14,cr-cx-lw,F.medium)
   if ry+20*#rows_of+(i<#list and 28 or 0)>y+h-12 then cv:text("More picks than this card holds.",cx,ry,w-72,20,13,C.muted,"left",F.medium);break end
   cv:text(p[1],cx,ry,lw-8,20,13,C.gold)
   for i,l in ipairs(rows_of)do cv:text(l,cx+lw,ry+(i-1)*20,cr-cx-lw+40,20,14,C.value,"left",F.medium)end
   ry=ry+20*#rows_of+8
  end
  return
 end
 local items,stimm,node_of=measured(build,rows)
 local lines_of=lines_by_node(rows)
 if mode=="bars"then coverage(view,cv,x,y,w,h,items,stimm,node_of,build,st,lines_of)
 else spreadsheet(view,cv,x,y,w,h,items,stimm,node_of,bless,st,crumb_key)end
 -- the view switch along the card's foot
 local bw=(w-24-6*(#VIEWS-1))/#VIEWS
 for i,o in ipairs(VIEWS)do local bx,on=x+12+(i-1)*(bw+6),mode==o[1]
  cv.z=6;cv:rect(bx,y+h-40,bw,22,on and C.fill_s or C.fill);cv:edges(bx,y+h-40,bw,22,1,on and C.sel or C.frame)
  cv:text(o[2],bx,y+h-40,bw,22,13,on and C.gold_hi or C.value,"center")
  if not on then view:_hit("base",bx,y+h-40,bw,22,function()view.io_did_view=o[1]end,{bg=C.fill_h,edge=C.hover},nil,nil,"io_did_view:"..o[1])end
 end
end
-- the tree's card: a Hive Scum's switches between Talents and Stimm Lab; a build saved before talents were kept lights what its saved names match,
-- and one with no class, or whose names match nothing, keeps the old list of its blitz, aura and keystone
local Copy=mod:io_dofile("InformationOverload/scripts/mods/InformationOverload/build_copy")
-- the game's own popup with one button, for what Copy Build did or why it could not
local function say(title,text)local e=Managers and Managers.event;if e then e:trigger("event_show_ui_popup",{title_text_unlocalized=title,description_text_unlocalized=text,options={{text="OK",no_localization=true,close_on_pressed=true,hotkey="back"}}})elseif mod.echo then mod:echo("%s",text)end end
local function copy_build(snap)
 local ok,done,n,total,_,left=pcall(Copy.copy,snap)
 if not ok then say("Copy Build","The build could not be copied.");mod:error("I/O Copy Build: %s",tostring(done));return end
 if not done then say("Copy Build",n);return end
 -- a new preset always goes at the end, so the popup names no number; what was left out says why: not enough points yet, no longer on the tree, or no way to it
 left=left or {};local lines={n<total and "Saved as a new loadout preset, with "..n.." of "..total.." talents."or "Saved as a new loadout preset."}
 if (left.points or 0)>0 then lines[#lines+1]="Your character doesn't have enough points for the rest yet."end
 if (left.gone or 0)>0 then lines[#lines+1]=left.gone==1 and "1 isn't in the talent tree any more."or left.gone.." aren't in the talent tree any more."end
 if (left.unlinked or 0)>0 then lines[#lines+1]=left.unlinked.." can't be reached in the talent tree any more."end
 lines[#lines+1]="Pick it in your inventory to use it."
 say("Build Copied",table.concat(lines,"\n"))
end
local function tree_card(view,cv,x,y,w,h,build,snap,report,st)
 view:_card(cv,x,y,w,h,"Talent Tree")
 local main=build[1]
 -- Copy Build, for a build saved with its talents: a new loadout preset on the character played, as much of it as that character can have
 if main.tree and not main.legacy then local bw=view:_w("Copy Build",13)+22;local bx=x+w-24-bw
  cv.z=6;cv:rect(bx,y+16,bw,24,C.fill);cv:edges(bx,y+16,bw,24,1,C.frame);cv:text("Copy Build",bx,y+16,bw,24,13,C.value,"center")
  view:_hit("base",bx,y+16,bw,24,function()copy_build(snap)end,{bg=C.fill_h,edge=C.hover},nil,nil,"io_copy_build")
 end
 if main.tree and not (main.legacy and main.found==0)then
  local b,top=main,y+64
  if build[2]then
   b=st.tree=="stimm"and build[2]or main;top=y+92
   local bx=x+36
   for _,opt in ipairs({{"main","Talents"},{"stimm","Stimm Lab"}})do local on=(st.tree or "main")==opt[1];local bw=view:_w(opt[2],13)+18
    cv.z=6;cv:rect(bx,y+62,bw,22,on and C.fill_s or C.fill);cv:edges(bx,y+62,bw,22,1,on and C.sel or C.frame)
    cv:text(opt[2],bx,y+62,bw,22,13,on and C.gold_hi or C.value,"center")
    if not on then view:_hit("base",bx,y+62,bw,22,function()st.tree=opt[1];return true end,{bg=C.fill_h,edge=C.hover})end
    bx=bx+bw+6
   end
  end
  local sub=b.legacy and main.tree.class.." · Main Picks Only"or (b==main and main.tree.class or "Stimm Lab").." · "..b.points.." Points"
  cv:text(sub,x+36,y+38,w-60,20,14,C.muted,"left",F.medium)
  local by=lines_by_node(node_rows(report))
  local hl=type(view.io_hkey)=="string"and view.io_hkey:match("^io_tn:(.+)$")
  Tree.draw(view,cv,b.tree,b.picked,x+12,top,w-24,y+h-12-top,{hl=hl,extra=function(n)local r=by[n.name];if not r then return end
   return r end})
  return
 end
 local ry=y+46
 for _,f in ipairs({{"aura","Aura"},{"blitz","Blitz"},{"keystone","Keystone"}})do if snap[f[1]]then
  cv:text(f[2],x+36,ry,w-60,20,13,C.muted,"left",F.medium);line(view,cv,snap[f[1]],x+36,ry+20,w-72,24,16,C.value);ry=ry+52 end end
 if ry==y+46 then cv:text("No talents were saved for this operative.",x+36,ry,w-60,24,14,C.muted,"left",F.medium)end
end
return function(view,cv,popup,run,tracker,st)
 local snap,hint,current=operatives(view,cv,popup,run,tracker,st)
 view:_sheet(cv,D.sheet)
 if not snap then view:_card(cv,D.left,D.sheet,D.width,92,"Build Unavailable");cv:text("No build data was saved for this operative.",D.left+36,D.sheet+46,D.width-72,24,14,C.muted,"left",F.medium);return view:_sheet_end(cv)end
 -- what the page keeps for each operative: the curio shown, the one held and the tree picked
 st.cs=st.cs or {};local cs=st.cs[current.value]or {};st.cs[current.value]=cs
 local L,y=D.left,D.sheet;local tw=(D.width-2*GAP)/3
 local attribution=current.you and run.attribution or nil
 weapon(view,cv,L,y,tw,TOP_H,"Melee",snap,"melee",attribution)
 weapon(view,cv,L+tw+GAP,y,tw,TOP_H,"Ranged",snap,"ranged",attribution)
 curios(view,cv,L+2*(tw+GAP),y,tw,TOP_H,snap,cs)
 -- the talents and, for a Hive Scum, the Stimm Lab, each with its picks; a build saved before talents were kept has no Stimm Lab picks to show
 local cls=Tree.class_of(snap,hint);local build={}
 for i,which in ipairs({"main","stimm"})do local tree=(i==1 or not build[1].legacy)and Tree.load(cls,which)
  if tree or i==1 then local b={tree=tree,picked={},points=0}
   if tree then local found;b.picked,b.points,found=Tree.picked(tree,snap);if found then b.legacy,b.found=true,found end end
   build[#build+1]=b
  end
 end
 build.legacy=build[1].legacy
 local trees={};for _,b in ipairs(build)do trees[#trees+1]=b.tree end
 local report=Attribution.report(attribution,trees);local y2=y+TOP_H+GAP;local h2=D.bottom-11-y2
 tree_card(view,cv,L,y2,TREE_W,h2,build,snap,report,cs)
 did(view,cv,L+TREE_W+GAP,y2,D.width-TREE_W-GAP,h2,build,snap,current.you,report,cs,attribution,tostring(run.id).."|"..current.value.."|")
 view:_sheet_end(cv)
end
