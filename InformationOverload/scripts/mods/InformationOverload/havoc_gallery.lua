-- Information Overload: player screenshots of the shown Assignment's map from io.cogitator.tools, faded through over the Havoc screen's
-- picture all the time it is open, paused while the mouse is over it; nothing is fetched until the screen asks. Your own Assignment's map's
-- pictures are kept for the game session, so the screen opened again loads nothing; any other map's are let go when it is left
local G={}
G.SITE="https://io.cogitator.tools/maps/"
-- each picture held 3 seconds, then the next fades in over it in 1.5, the one under it kept whole until the new one is in; a clicked step
-- fades in half a second
G.HOLD,G.FADE,G.CLICK=3,1.5,.5
-- a picture still loading is waited for 15 seconds past its hold at most, so a load that never ends cannot stop the round
G.WAIT=15
-- a dot for each picture in its bottom right: 7 square, 5 apart, 12 in from the right and 10 up from the foot, the one showing gold and
-- the two in a fade dimming and brightening with their pictures
G.DOT,G.GAP,G.RIGHT,G.FOOT=7,5,12,10
G.GOLD,G.DIM={255,232,198,102},{90,182,190,170}
G.PICTURE="content/ui/materials/base/ui_default_base"
local REASON="io_havoc_map_screenshots"
local function call(o,f,...)local fn=type(o)=="table"and o[f];if type(fn)~="function"then return false end;return pcall(fn,o,...)end
local function later(p,ok,err)if type(p)~="table"or type(p.next)~="function"then return false end;return (pcall(p.next,p,ok,err))end
local function let(asked)local ul=Managers and Managers.url_loader;for _,url in ipairs(asked)do call(ul,"unload_texture",url)end end
-- the map lists are kept for the game session, a list of picture addresses or false where the map has none or the fetch failed
function G.new()return setmetatable({lists={},asked={},shots={},gen=0,ids=0,waited=0},{__index=G})end
-- the addresses of a map's pictures from its index.json, in its order; nil where it names none
function G.parse(map,body)
 local images=type(body)=="table"and body.images;if type(images)~="table"then return nil end
 local out={}
 for _,x in ipairs(images)do local f=type(x)=="table"and x.file
  if type(f)=="string"and f:match("^[%w_%-%.]+$")and not f:find("..",1,true)then out[#out+1]=G.SITE..map.."/"..f end end
 return #out>0 and out or nil
end
function G:fetch(map)
 local lists=self.lists;lists[map]="asking"
 local b=Managers and Managers.backend
 local ok,p=call(b,"url_request",G.SITE..map.."/index.json",{require_auth=false})
 if not (ok and later(p,function(r)lists[map]=G.parse(map,type(r)=="table"and r.body)or false end,function()lists[map]=false end))then lists[map]=false end
end
-- the pictures load one at a time in the list's order, a failed one left out; each one asked for is let go once. A load landing while its
-- map's pictures are kept aside goes in with them
function G:load(list)
 local i,gen=self.next or 1,self.gen;local url=list[i]
 local ul=Managers and Managers.url_loader
 local ok,p=call(ul,"load_texture",url,false,REASON)
 if not ok then self.next=#list+1;return end
 self.asked[#self.asked+1]=url;self.loading=true
 local function done(r)local t=gen==self.gen and self or self.parked and self.parked.gen==gen and self.parked;if not t then return end
  t.loading=false;t.next=i+1;t.waited=0
  if type(r)=="table"and r.texture then t.shots[#t.shots+1]={url=url,texture=r.texture,w=tonumber(r.width)or 1920,h=tonumber(r.height)or 1200}end end
 if not later(p,done,function()done(nil)end)then done(nil)end
end
-- each frame the switch is on and an Assignment is on the screen: its map's list fetched once, then its pictures loaded. Leaving your own
-- map keeps its pictures aside, a load under way included, and back on it they show with nothing loaded again; leaving any other map lets
-- its pictures go, and a map that is not a plain id is left the same way and shows nothing
function G:want(map)
 if type(map)~="string"or not map:match("^[%w_]+$")then if self.map then self:away()end;return false end
 if self.map~=map then if self.map then self:away()end
  local p=self.parked;if p and p.map==map then self:unpark()else self.map=map end end
 local l=self.lists[map]
 if l==nil then self:fetch(map)elseif type(l)=="table"and not self.loading and (self.next or 1)<=#l then self:load(l)end
 return true
end
-- a picture of the map's still to come: its list not in yet, or one loading or not yet asked for
function G:coming()
 local l=self.map and self.lists[self.map]
 return l=="asking"or type(l)=="table"and (self.loading or (self.next or 1)<=#l)
end
function G:busy()return self.map~=nil or #self.asked>0 or self.parked~=nil end
-- your own Assignment's map, given each frame; a new one lets the old one's kept pictures go
function G:mine(map)
 if type(map)~="string"or not map:match("^[%w_]+$")then map=nil end
 if map==self.own then return end;self.own=map
 local p=self.parked;if p and p.map~=map then self.parked=nil;let(p.asked)end
end
-- nothing on show, under a new number so a load landing for what was on show finds it gone
function G:fresh()self.ids=self.ids+1;self.gen=self.ids;self.asked,self.shots,self.loading,self.next,self.map={}, {}, false,nil,nil;self:reset()end
-- off the map on show: your own map's pictures kept aside as they are, any other map's let go
function G:away()
 if self.map~=self.own then let(self.asked);return self:fresh()end
 if self.parked then let(self.parked.asked)end
 self.parked={map=self.map,asked=self.asked,shots=self.shots,loading=self.loading,next=self.next,gen=self.gen};self:fresh()
end
function G:unpark()local p=self.parked;self.parked=nil
 self.map,self.asked,self.shots,self.loading,self.next,self.gen=p.map,p.asked,p.shots,p.loading,p.next,p.gen;self:reset()end
-- the screen left: on your own map its pictures stay, a load under way included, and any other map's are let go; opened again it starts
-- from the game's picture
function G:leave()if self.map and self.map~=self.own then self:away()end;self:reset()end
-- every picture let go, the kept ones too and a load still under way (the game's loader's update frees it once it lands with no count
-- left), the lists kept
function G:clear()local p=self.parked;self.parked=nil;if p then let(p.asked)end;let(self.asked);self:fresh()end
-- back to the game's own picture, from the start of its hold
function G:reset()self.cur,self.nxt,self.since,self.q,self.led,self.waited=nil,nil,0,0,false,0 end
-- the pictures in turn all the time: 1 the game's own, then each screenshot; nil with nothing loaded. With the mouse over a held picture
-- stays and its hold starts again, so leaving gives it a whole hold; a fade under way when the mouse comes runs on to the picture coming,
-- then that one stays. The last loaded picture holds on while the next is still coming, so no fade runs to a picture not yet in, for
-- WAIT at most until that load ends, after which the round goes on with the pictures in. A fade
-- runs dir 1 forward or -1 back over dur, and q more clicked steps follow it one picture at a time. One table is filled each frame, read only
-- in that frame
function G:step(over,dt)
 local n=1+#self.shots
 if n<2 then self:reset();return nil end
 if not self.cur then self.cur,self.since,self.q=1,0,0 else self.since=self.since+(dt or 0)end
 for _=1,2*n+2 do
  if not self.nxt then if over then self.since=0;break end;if self.since<G.HOLD then break end
   if self.cur==n and self:coming()and self.waited<G.WAIT then self.waited=self.waited+self.since-G.HOLD;self.since=G.HOLD;break end
   self.since=self.since-G.HOLD;self.nxt,self.dir,self.dur,self.led=self.cur%n+1,1,G.FADE,false
  else if self.since<self.dur then break end;self.since=self.since-self.dur;self.cur,self.nxt=self.nxt,nil
   if self.q~=0 then local d=self.q>0 and 1 or -1;self.q=self.q-d;self.nxt,self.dir=(self.cur-1+d)%n+1,d else self.led=false end end
 end
 local o=self.out or {};self.out=o
 o.n,o.cur,o.nxt,o.a=n,self.cur,self.nxt,self.nxt and math.min(1,self.since/self.dur)or 0
 return o
end
-- a click steps one picture, d 1 forward or -1 back, round at both ends, and the hold starts again once it is in. Held, the step fades
-- in at once. In a fade the step counts from the picture showing more, or from the last click's picture: one the fade is heading for
-- hurries the fade and follows it, one behind turns the fade round where it stands; nothing jumps, none is passed, and at most once round
function G:click(d)
 local n=1+#self.shots
 if not self.cur or n<2 or (d~=1 and d~=-1)then return false end
 if not self.nxt then self.nxt,self.dir,self.q,self.dur,self.since,self.led=(self.cur-1+d)%n+1,d,0,G.CLICK,0,true;return true end
 local a=math.min(1,self.since/self.dur)
 local t=(self.led and self.dir+self.q or (a<.5 and 0 or self.dir))+d
 if t*self.dir>0 then self.q=t-self.dir else self.cur,self.nxt,self.dir,self.q,a=self.nxt,self.cur,-self.dir,t,1-a end
 local m=n-1;if self.q>m then self.q=m elseif self.q<-m then self.q=-m end
 self.dur,self.since,self.led=G.CLICK,a*G.CLICK,true
 return true
end
-- a w by h box covered by an iw by ih picture, cut equally from both sides and never stretched
function G.crop(w,h,iw,ih)
 local ra,ia=w/h,iw/ih
 if ra>ia then local m=(1-ia/ra)/2;return {{0,m},{1,1-m}}end
 local m=(1-ra/ia)/2;return {{m,0},{1-m,1}}
end
-- two picture layers just over the game's own on its node, z its layer, and a dot for each of the n pictures over them
function G.build(UIWidget,node,w,h,z,n)
 local function pic(id,at)return {pass_type="texture_uv",value=G.PICTURE,style_id=id,style={visible=false,color={255,255,255,255},offset={0,0,at},size={w,h},uvs={{0,0},{1,1}},material_values={}}}end
 local passes={pic("lo",z+1),pic("hi",z+2)}
 for i=1,n do local c=G.DIM
  passes[#passes+1]={pass_type="rect",style_id="dot"..i,style={color={c[1],c[2],c[3],c[4]},offset={w-G.RIGHT-G.DOT-(n-i)*(G.DOT+G.GAP),h-G.FOOT-G.DOT,z+3},size={G.DOT,G.DOT}}}
 end
 local wd=UIWidget.init("io_havoc_gallery",UIWidget.create_definition(passes,node,{},{w,h}))
 wd.visible=true;wd.io_n,wd.io_w,wd.io_h=n,w,h;return wd
end
local function show(st,shot,a,w,h)
 st.visible=shot~=nil and a>0;if not st.visible then return end
 if shot.cw~=w or shot.ch~=h then shot.uv,shot.cw,shot.ch=G.crop(w,h,shot.w,shot.h),w,h end
 st.material_values.texture_map=shot.texture;st.uvs=shot.uv;st.color[1]=math.floor(255*a+.5)
end
-- a step drawn: the screenshot under stays whole while the next fades in over it; back to the game's own, it fades out over the game's
-- picture instead, which shows the same; the leaving picture's dot dims as the coming one's brightens, with the picture
function G:paint(wd,s)
 local w,h,st,sh=wd.io_w,wd.io_h,wd.style,self.shots
 show(st.lo,s.cur>1 and sh[s.cur-1]or nil,s.nxt==1 and 1-s.a or 1,w,h)
 show(st.hi,s.nxt and s.nxt>1 and sh[s.nxt-1]or nil,s.a,w,h)
 for i=1,wd.io_n do local d=st["dot"..i].color;local t=i==s.cur and 1-s.a or i==s.nxt and s.a or 0
  for k=1,4 do d[k]=math.floor(G.DIM[k]+(G.GOLD[k]-G.DIM[k])*t+.5)end end
end
return G
