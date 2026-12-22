-- Information Overload: the note a report carries, typed into a box drawn over the panel before the report is made. Enter or Make Report makes it;
-- Esc, Back and right click leave it unmade. It takes every click and key while it is up.
local mod=get_mod("information_overload")
local base="InformationOverload/scripts/mods/InformationOverload/"
local UIWidget=require("scripts/managers/ui/ui_widget")
local D=mod:io_dofile(base.."io_view_definitions")
local C,F=D.c,D.font
local N={MAX=500};N.__index=N
local W,BW,BH,CX,FW,LINES,LH,SIZE=640,380,46,660,580,5,26,18
local CHAR="[%z\1-\127\194-\244][\128-\191]*"
local function count(s)return select(2,s:gsub("[^\128-\191]",""))end
N.count=count
-- what this frame's keys do to the text: characters added up to max, Backspace takes the last one off, Ctrl+V pastes; true when Enter was pressed
function N.type(text,keys,max,paste,ctrl)
 max=max or N.MAX;local enter=false
 -- Backspace comes as the engine's own number for it
 local back=Keyboard and Keyboard.BACKSPACE or 8
 for _,k in ipairs(keys or {})do
  if k==back then text=text:gsub(CHAR.."$","")
  elseif k==13 or k=="\r"or k=="\n"then enter=true
  elseif type(k)=="string"then
   local add=k;if (k=="\22"or ctrl and (k=="v"or k=="V"))and paste then add=paste()elseif ctrl then add=""end
   add=tostring(add or ""):gsub("[\r\n\t]"," "):gsub("[%z\1-\31\127]","")
   for ch in add:gmatch(CHAR)do if count(text)>=max then break end;text=text..ch end
  end
 end
 return text,enter
end
-- the text in lines that fit the box, a word too long for a line broken where it runs out
function N.wrap(text,width,measure)
 local lines,cur={},text:match("^%s*")
 local function fits(s)return measure((s:gsub("%s+$","")))<=width end
 local function push(s)lines[#lines+1]=s end
 for chunk in text:gmatch("%S+%s*")do
  if cur:match("%S")and not fits(cur..chunk)then push(cur);cur=chunk else cur=cur..chunk end
  while not fits(cur)do local cut,at=1,0
   for ch in cur:gmatch(CHAR)do if not fits(cur:sub(1,at+#ch))then break end;at=at+#ch;cut=at end
   if at==0 then cut=#cur:match(CHAR)end;push(cur:sub(1,cut));cur=cur:sub(cut+1)
  end
 end
 push(cur);return lines
end
-- o: make, given the note or nil when it was left blank
function N.new(view,o)
 local self=setmetatable({o=o,view=view,text="",typing=true},N)
 local h=84+LINES*LH+20+36+2*(BH+10)+20
 local y=math.floor((D.panel_size[2]-h)/2);self.box={CX-W/2,y,W,h}
 self.field={CX-FW/2,y+84,FW,LINES*LH+20}
 local by=y+84+LINES*LH+20+36
 self.buttons={{x=CX-BW/2,y=by,w=BW,h=BH,label="Make Report",main=true,fn=function()self:make(self.view)end},
  {x=CX-BW/2,y=by+BH+10,w=BW,h=BH,label="Cancel",fn=function()self:back(self.view)end}}
 self:frame()
 return self
end
function N:frame()
 local view=self.view;local cv=D.canvas();local b,f=self.box,self.field
 local measure=function(s)return view:_w(s,SIZE,F.medium)end
 cv.z=0;cv:rect(-1300,-1110,3920,3080,D.rgba(0,0,0,.72))
 cv.z=1;cv:rect(b[1],b[2],b[3],b[4],C.pop);cv.z=2;cv:edges(b[1],b[2],b[3],b[4],1,C.frame);cv:corners(b[1]-1,b[2]-1,b[3]+2,b[4]+2,C.corner)
 cv:text("MAKE REPORT",b[1],b[2]+24,W,44,30,C.gold,"center",F.title)
 cv.z=2;cv:rect(f[1],f[2],f[3],f[4],C.fill);cv.z=3;cv:edges(f[1],f[2],f[3],f[4],1,C.hover)
 local lines=N.wrap(self.text,FW-24,measure);local first=math.max(1,#lines-LINES+1)
 for i=first,#lines do cv:text(lines[i],f[1]+12,f[2]+10+(i-first)*LH,FW-24,LH,SIZE,C.value,"left",F.medium)end
 if self.text==""then cv:text("What appeared to be the problem?",f[1]+12,f[2]+10,FW-24,LH,SIZE,C.muted,"left",F.medium)end
 if self.blink then local last=lines[#lines]or "";local cx=f[1]+12+(last==""and 0 or measure(last)+2)
  cv.z=4;cv:rect(math.min(cx,f[1]+FW-10),f[2]+10+(#lines-first)*LH+4,2,LH-8,C.gold)end
 cv:text(count(self.text).."/"..N.MAX,f[1],f[2]+f[4]+4,FW,20,14,C.muted,"right",F.medium)
 for i,k in ipairs(self.buttons)do local on=self.hover==i
  cv.z=2;cv:rect(k.x,k.y,k.w,k.h,on and C.fill_h or C.fill);cv.z=3;cv:edges(k.x,k.y,k.w,k.h,1,k.main and C.gold or on and C.hover or C.frame)
  cv:text(k.label:upper(),k.x,k.y,k.w,k.h,20,k.main and C.gold or C.value,"center",F.title)
 end
 self:release()
 self.under,self.over=cv:widgets("io_note_frame",80)
end
function N:release()
 local r=self.view and self.view._ui_renderer
 for _,w in ipairs({self.under or false,self.over or false})do if w and r then pcall(UIWidget.destroy,r,w)end end
 self.under,self.over=nil,nil
end
local function held(names)for _,n in ipairs(names)do local i=Keyboard.button_index(n);if i and Keyboard.button(i)>.5 then return true end end;return false end
local function hit(name)local i=Keyboard.button_index(name);return i~=nil and Keyboard.pressed(i)==true end
-- the keys typed since the last frame, and the caret blinking twice a second; nothing while another view or a popup lies over the panel or chat takes the keys
function N:tick(view,t)
 self.view=view;if not Keyboard or self.done or view._shut or D.chatting()then return end
 local ui=Managers and Managers.ui;if view.view_name and ui and ui.active_top_view then local ok,top=pcall(ui.active_top_view,ui);if ok and top and top~=view.view_name then return end end
 local ok,keys=pcall(Keyboard.keystrokes);keys=ok and type(keys)=="table"and keys or {}
 local paste=function()local got,s=pcall(function()return Clipboard and Clipboard.get()end);return got and type(s)=="string"and s or ""end
 local text,enter=N.type(self.text,keys,N.MAX,paste,held({"left ctrl","right ctrl"})and not held({"right alt"}))
 enter=enter or hit("enter")or hit("numpad enter")
 local blink=math.floor((t or 0)*2)%2==0
 if text~=self.text or blink~=self.blink then self.text,self.blink=text,blink;self:frame()end
 if enter then self:make(view)end
end
function N:at(x,y)if not x then return end;for i,k in ipairs(self.buttons)do if x>=k.x and x<k.x+k.w and y>=k.y and y<k.y+k.h then return i end end end
function N:point(x,y)if self.done then return end;local i=self:at(x,y);if i~=self.hover then self.hover=i;self:frame()end end
function N:click(view,x,y)local i=self:at(x,y);if i then self.buttons[i].fn()end end
function N:make(view)
 if self.done then return end;self.done=true;self:close(view)
 local note=self.text:gsub("^%s+",""):gsub("%s+$","");if self.o.make then self.o.make(note~=""and note or nil)end
end
function N:back(view)self.done=true;self:close(view)end
function N:close(view)self.view=view or self.view;if view and view.io_modal==self then view.io_modal=nil end;self:release()end
function N:draw(view,renderer)if self.under then UIWidget.draw(self.under,renderer)end;if self.over then UIWidget.draw(self.over,renderer)end end
return N
