-- Settings › Help: a report of the last five matches, the game logs of the sessions they were played in and the player's note, players' names
-- and ids taken out, made into a zip over frames and sent only once its popup is confirmed.
local R={DISCORD="https://discord.com/channels/1048312349867646996/1568630492348031118",WIKI="https://github.com/Hijaker/InformationOverload/wiki",HOST="io.cogitator.tools",PORT=443,SECURE=true,PATH="/report",CAP=9*1048576,LOG_CAP=2*1048576,CATALOG_CAP=4*1048576,LOGS=5,MATCHES=5,SLICE=65536,SCRUB=16384,BUDGET=.004}
local floor=math.floor
-- the game takes io and os.remove out of Lua's own libraries; the mod loader keeps the real ones in Mods.lua
local function open(path,mode)local l=rawget(_G,"Mods")and Mods.lua;local f=l and l.io and l.io.open or rawget(_G,"io")and io.open;if f then return f(path,mode)end end
local function remove(path)local l=rawget(_G,"Mods")and Mods.lua;local f=l and l.os and l.os.remove or os.remove;if f then pcall(f,path)end end
R.open,R.remove=open,remove
local bit=rawget(_G,"bit")
-- CRC-32 through bit where LuaJIT has it, else a byte at a time through lookup tables
local T={}
local function xor(a,b)local r,p=0,1;while a>0 or b>0 do local x,y=a%2,b%2;if x~=y then r=r+p end;a,b,p=(a-x)/2,(b-y)/2,p*2 end;return r end
for i=0,255 do local c=i;for _=1,8 do if c%2==1 then c=xor(floor(c/2),0xEDB88320)else c=floor(c/2)end end;T[i]=c end
local X,T0,T1,T2,T3
local function tables()if X then return end;X,T0,T1,T2,T3={}, {}, {}, {}, {}
 for a=0,255 do local r={};X[a]=r;for b=0,255 do r[b]=xor(a,b)end end
 for i=0,255 do local c=T[i];T0[i]=c%256;T1[i]=floor(c/256)%256;T2[i]=floor(c/65536)%256;T3[i]=floor(c/16777216)end
end
function R.crc()
 local o={}
 if bit then local band,bxor,rshift,TB=bit.band,bit.bxor,bit.rshift,{};for i=0,255 do TB[i]=bit.tobit(T[i])end;local c=bit.tobit(0xFFFFFFFF)
  function o.add(s,i,j)local byte=string.byte;for k=i or 1,j or #s do c=bxor(rshift(c,8),TB[band(bxor(c,byte(s,k)),255)])end end
  function o.value()local v=bit.bnot(c);if v<0 then v=v+4294967296 end;return v end
 else tables();local c0,c1,c2,c3=255,255,255,255
  function o.add(s,i,j)local byte=string.byte;for k=i or 1,j or #s do local n=X[c0][byte(s,k)];c0,c1,c2,c3=X[c1][T0[n]],X[c2][T1[n]],X[c3][T2[n]],T3[n]end end
  function o.value()return (255-c0)+(255-c1)*256+(255-c2)*65536+(255-c3)*16777216 end
 end
 return o
end
function R.crc32(s)local o=R.crc();o.add(s);return o.value()end
local function u16(n)return string.char(n%256,floor(n/256)%256)end
local function u32(n)return string.char(n%256,floor(n/256)%256,floor(n/65536)%256,floor(n/16777216)%256)end
-- the zip's bytes, every file stored as it is: its local header and data, the central directory and the end record
function R.zip(entries,t,pause)
 t=t or os.date("*t");local tm,dt=t.hour*2048+t.min*32+floor(t.sec/2),(t.year-1980)*512+t.month*32+t.day
 local parts,dir,at={}, {},0
 for _,e in ipairs(entries)do
  local crc=e.crc;if not crc then local o=R.crc();for i=1,#e.data,R.SLICE do o.add(e.data,i,math.min(#e.data,i+R.SLICE-1));if pause then pause()end end;crc=o.value()end
  local common=u16(20)..u16(0)..u16(0)..u16(tm)..u16(dt)..u32(crc)..u32(#e.data)..u32(#e.data)..u16(#e.name)..u16(0)
  parts[#parts+1]=u32(0x04034b50)..common..e.name;parts[#parts+1]=e.data
  dir[#dir+1]=u32(0x02014b50)..u16(20)..common..u16(0)..u16(0)..u16(0)..u32(0)..u32(at)..e.name
  at=at+30+#e.name+#e.data
 end
 local d=table.concat(dir)
 parts[#parts+1]=d;parts[#parts+1]=u32(0x06054b50)..u16(0)..u16(0)..u16(#entries)..u16(#entries)..u32(#d)..u32(at)..u16(0)
 return table.concat(parts)
end
function R.zip_size(entries)local n=22;for _,e in ipairs(entries)do n=n+76+2*#e.name+#e.data end;return n end
R.LOG_NAME="^console%-%d%d%d%d%-%d%d%-%d%d%-%d%d%.%d%d%.%d%d%-[%x%-]+%.log$"
-- the newest logs first, by the time in their names
function R.newest_logs(names,n)
 local t={};for _,s in ipairs(names or {})do if s:match(R.LOG_NAME)then t[#t+1]=s end end
 table.sort(t,function(a,b)return a>b end);for i=#t,(n or R.LOGS)+1,-1 do t[i]=nil end;return t
end
-- a log's launch time and a match's start time, each as one string that sorts by time
local function log_key(name)local y,mo,d,h,mi,s=name:match("^console%-(%d%d%d%d)%-(%d%d)%-(%d%d)%-(%d%d)%.(%d%d)%.(%d%d)");return y and y..mo..d..h..mi..s end
-- the game names its logs by UTC and a match keeps its start by the PC's clock, so the start is turned to UTC before the two are compared;
-- R.os is the clock used, the game's own unless a test sets one
local function start_key(at)local y,mo,d,h,mi,s=tostring(at or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d) (%d%d):(%d%d):(%d%d)");if not y then return nil end
 local o=R.os or rawget(_G,"Mods")and Mods.lua and Mods.lua.os or rawget(_G,"os")
 local ok,k=pcall(function()return o.date("!%Y%m%d%H%M%S",o.time({year=tonumber(y),month=tonumber(mo),day=tonumber(d),hour=tonumber(h),min=tonumber(mi),sec=tonumber(s)}))end)
 return ok and type(k)=="string"and #k==14 and k or y..mo..d..h..mi..s
end
-- the logs of the sessions the matches were played in, each the newest launched before its match began, and the newest log, for the session
-- open now; then the newest others, marked extra, until there are five; newest first
function R.session_logs(names,starts)
 local all=R.newest_logs(names,math.huge);local keep,out,n={}, {},0
 local function take(s,v)if not keep[s]then keep[s]=v;n=n+1 end end
 if all[1]then take(all[1],true)end
 for _,at in ipairs(starts or {})do local k=start_key(at);if k then for _,s in ipairs(all)do if log_key(s)<=k then take(s,true);break end end end end
 for _,s in ipairs(all)do if n>=R.LOGS then break end;take(s,"extra")end
 for _,s in ipairs(all)do if keep[s]then out[#out+1]=s end end;return out,keep
end
-- a log's name in the zip, its session id left out
function R.log_entry(name)return "logs/"..(name:match("^(console%-%d%d%d%d%-%d%d%-%d%d%-%d%d%.%d%d%.%d%d)")or "console")..".log"end
-- a log over the cap keeps its last part, from its first whole line
function R.trim(bytes,size,cap)
 cap=cap or R.LOG_CAP;if (size or #bytes)<=cap and #bytes<=cap then return bytes,false end
 bytes=bytes:sub(-cap);local nl=bytes:find("\n",1,true);if nl then bytes=bytes:sub(nl+1)end
 return "[I/O left out the start of this log, which was over "..floor(cap/1048576).." MB.]\n"..bytes,true
end
local HEX8="%x%x%x%x%x%x%x%x"
local UUID=HEX8.."%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-"..HEX8.."%x%x%x%x"
local HEX32=HEX8..HEX8..HEX8..HEX8
local STEAM_DEC="7656"..string.rep("%d",13)
local STEAM_HEX="0110000"..string.rep("%x",9)
local function uuid(s)return type(s)=="string"and s:match("^"..UUID.."$")~=nil end
local function lit(s)return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]","%%%0"))end
local function esc(s)return (s:gsub('[%c"\\/]',function(c)local m={['"']='\\"',["\\"]="\\\\",["/"]="\\/",["\n"]="\\n",["\r"]="\\r",["\t"]="\\t"};return m[c]or string.format("\\u%04x",c:byte())end))end
-- who played: the player's own as You, the others Player1 on in the order of their keys, each with their names, account ids and Steam ids;
-- given the people of earlier matches, someone already seen keeps their label and the numbers go on from there
function R.people(run,out)
 local c=type(run)=="table"and type(run.context)=="table"and run.context or {}
 out=out or {names={},accounts={},steams={}}
 local list={};for k,p in pairs(type(c.operative_roster)=="table"and c.operative_roster or {})do if type(p)=="table"then list[#list+1]={k=tostring(k),p=p}end end
 table.sort(list,function(a,b)if (a.p.personal==true)~=(b.p.personal==true)then return a.p.personal==true end;return a.k<b.k end)
 local n,byacc=out.count or 0,out.byacc or {};out.byacc=byacc
 local function known(p,key)
  local ids={p.account_id,key};for i=1,2 do local v=ids[i];if uuid(v)and out.accounts[v:lower()]then return out.accounts[v:lower()]end end
  local s=p.steam_id;if s~=nil then return out.steams[tostring(s):lower()]end
 end
 local function add(label,p,key)
  for _,f in ipairs({"name","steam_name","friend_name"})do local v=p[f];if type(v)=="string"and v~=""then out.names[v]=out.names[v]or label end end
  local ids={p.account_id,key};for i=1,2 do local v=ids[i];if uuid(v)then out.accounts[v:lower()]=label=="You"and label or out.accounts[v:lower()]or label;byacc[v:lower()]=label end end
  local s=p.steam_id;if s~=nil then s=tostring(s):lower();if s~=""then out.steams[s]=out.steams[s]or label end end
 end
 for _,e in ipairs(list)do local label;if e.p.personal==true then label="You"else label=known(e.p,e.k);if not label then n=n+1;label="Player"..n end end;add(label,e.p,e.k)end
 for k,p in pairs(type(c.operative_identities)=="table"and c.operative_identities or {})do if type(p)=="table"then
  local label=byacc[tostring(k):lower()]or p.personal==true and "You"or known(p,k)
  if not label then n=n+1;label="Player"..n;byacc[tostring(k):lower()]=label end;add(label,p,k)end end
 if type(c.character_name)=="string"and c.character_name~=""then out.names[c.character_name]="You"end
 -- a match of 4 to 7 October has no roster: its teammates are the keys of teammates, and on the first two days their account ids, without
 -- dashes, those of team_accounts
 if not next(type(c.operative_roster)=="table"and c.operative_roster or {})then
  local function keys(t)local l={};for k in pairs(type(t)=="table"and t or {})do if type(k)=="string"and k~=""then l[#l+1]=k end end;table.sort(l);return l end
  for _,name in ipairs(keys(c.teammates))do if not out.names[name]and not name:find("[BOT]",1,true)then n=n+1;out.names[name]="Player"..n end end
  for _,k in ipairs(keys(c.team_accounts))do local v=k:lower():gsub("^(%x%x%x%x%x%x%x%x)(%x%x%x%x)(%x%x%x%x)(%x%x%x%x)(%x%x%x%x%x%x%x%x%x%x%x%x)$","%1-%2-%3-%4-%5")
   if uuid(v)then out.undashed=true;if not out.accounts[v]then n=n+1;out.accounts[v]="Player"..n end end end
 end
 out.count=n;return out
end
-- the names in the matches whose sessions the packed logs may hold, from the oldest log on and the match before it, and the player's own
-- account ids in any match; the runs in skip are in people already
function R.more_people(runs,oldest,people,skip,pause)
 local last,last_key
 for i,run in ipairs(runs)do local c=type(run)=="table"and type(run.context)=="table"and run.context
  if c and not skip[run.id]then
   for k,p in pairs(type(c.operative_roster)=="table"and c.operative_roster or {})do if type(p)=="table"and p.personal==true then
    local v=uuid(p.account_id)and p.account_id or k;if uuid(v)then people.accounts[v:lower()]="You"end end end
   local key=oldest and start_key(run.started_at)
   if key and key>=oldest then R.people(run,people)elseif key and (not last_key or key>last_key)then last,last_key=run,key end
  end
  if pause and i%50==0 then pause()end
 end
 if last then R.people(last,people)end
end
-- the keys the game writes the player's own names and Xbox id under near the top of a log, as <<crashify-property>>steam_user_name = Name<</crashify-property>>
local OWN={"steam_user_name","gdk_gamertag","xbs_gamertag","gdk_xuid"}
-- the names a log gives the player that way, so they are known with no match saved and where the player has been renamed since
function R.own(bytes,people)
 for _,k in ipairs(OWN)do if bytes:find(k,1,true)then for v in bytes:gmatch(k.." = ([^\r\n]*)")do v=v:gsub("<</crashify%-property>>.*$","")
  if v~=""then people.names[v]=people.names[v]or "You"end end end end
end
-- the names of the player and the party in the game now, whatever of them it can give
function R.live(people)
 local function put(v,label)if type(v)=="string"and v~=""then people.names[v]=people.names[v]or label end end
 pcall(function()put(rawget(_G,"Steam").user_name(),"You")end)
 pcall(function()put(Managers.player:local_player_safe(1):profile().name,"You")end)
 pcall(function()for _,m in ipairs(Managers.party_immaterium:other_members())do
  local ok,id=pcall(m.account_id,m);id=ok and uuid(id)and id:lower()or nil;local label=id and people.accounts[id]
  if not label then people.count=(people.count or 0)+1;label="Player"..people.count;if id then people.accounts[id]=label end end
  pcall(function()local p=m:profile();put(p and p.name,label)end);pcall(function()put(m:presence():account_name(),label)end)
  pcall(function()if m:platform()=="steam"then put(rawget(_G,"Friends").name(m:platform_user_id()),label)end end)
 end end)
end
local HOMES={};for i,p in ipairs({"home","var/home","run/media","media"})do HOMES[i]={p:match("%a+$"),"()([/\\]+"..p:gsub("/","[/\\]+").."[/\\]+)[^/\\%s\"'<>|%*%?:,;%)%]]+"}end
-- one scrubber for a report, so every file names the same person and id the same way
function R.scrubber(people)
 people=people or {names={},accounts={},steams={}}
 local ids,steams,nid,nst={}, {},0,0
 for k,v in pairs(people.accounts)do ids[k]=v.."-account"end;for k,v in pairs(people.steams)do steams[k]=v.."-steam"end
 local names={};for name,label in pairs(people.names)do names[#names+1]={name,label}end
 table.sort(names,function(a,b)if #a[1]~=#b[1]then return #a[1]>#b[1]end;return a[1]<b[1]end)
 -- as a match writes them, and with a slash left as it is
 for _,e in ipairs(names)do e[3]=esc(e[1]);if e[1]:find("/",1,true)then e[4]=e[3]:gsub("\\/","/")end end
 local bare=people.undashed and {};if bare then for k,v in pairs(people.accounts)do bare[(k:gsub("-",""))]=v.."-account"end end
 local o={}
 function o.text(s,json)
  -- a join ticket holds the account id encoded, so one goes whole, wherever it is written; and what the game calls the player goes by its key
  s=s:gsub("%f[%w](e[y3][J0])([%w_%-]*%.([%w_%-]+)%.?[%w_%-]*)",function(a,_,b)if (a=="eyJ"or a=="e30")and #b>=10 then return "[ticket]"end end)
  if not json then for _,k in ipairs(OWN)do if s:find(k,1,true)then s=s:gsub("("..k.." = )([^\r\n]*)",function(h,v)
   local e=v:find("<</crashify-property>>",1,true)or #v+1;if e>1 then return h.."You"..v:sub(e)end end)end end end
  s=s:gsub("%f[%w]"..UUID.."%f[%W]",function(v)local k=v:lower();if not ids[k]then nid=nid+1;ids[k]="id-"..nid end;return ids[k]end)
  if bare then s=s:gsub("%f[%w]"..HEX32.."%f[%W]",function(v)return bare[v:lower()]end)end
  local function steam(v)local k=v:lower();if not steams[k]then nst=nst+1;steams[k]="steam-"..nst end;return steams[k]end
  s=s:gsub("%f[%d]"..STEAM_DEC.."%f[%D]",steam):gsub("%f[%w]"..STEAM_HEX.."%f[%W]",steam)
  -- a plain find first, as a pass for each name over text without it is what takes the time
  for _,e in ipairs(names)do local name,label=e[1],e[2];if s:find(json and e[3]or name,1,true)or json and e[4]and s:find(e[4],1,true)then
   -- a name that reads like one of the game's own words, such as zealot or kills, only where a name field holds it in a match, so its keys and
   -- classes keep their words
   local plain=json and name:match("^[%l%d_]+$")
   if plain then s=s:gsub('("[%w_]*name"%s*:%s*)"'..lit(name)..'"','%1"'..label..'"'):gsub('"'..lit(name)..'"(%s*:)','"'..label..'"%1')
   elseif json then s=s:gsub('"'..lit(esc(name))..'"','"'..label..'"');if name:find("/",1,true)then s=s:gsub('"'..lit((esc(name):gsub("\\/","/")))..'"','"'..label..'"')end end
   -- inside longer text too, between word edges, for a name of three letters or more
   if #name>=3 and not plain then local n=json and esc(name)or name
    s=s:gsub((n:match("^%w")and "%f[%w]"or "")..lit(n)..(n:match("%w$")and "%f[%W]"or ""),(label:gsub("%%","%%%%")))end
  end end
  -- the folder after a drive's Users, whatever it is called: the name Windows gives may be in other bytes than the log's
  s=s:gsub("(%a:[/\\]+[Uu][Ss][Ee][Rr][Ss][/\\]+)[^/\\\r\n\"<>|%*%?:]+","%1user")
  -- and the Linux home folder, or a drive mounted for the player, that a game under Proton names, bare or on a Wine drive; not in a longer path
  for _,h in ipairs(HOMES)do if s:find(h[1],1,true)then s=s:gsub(h[2],function(at,home)
   if at==1 or not s:find("^[%w%._%-]",at-1)then return home.."user"end end)end end
  return s
 end
 return o
end
-- what a report holds, in a few words
function R.describe(rep)
 local t={};local m,n=rep and rep.matches or 0,rep and rep.logs or 0
 if m>0 then t[#t+1]=m==1 and "your last match"or "your last "..m.." matches"end
 if n>0 then t[#t+1]=n==1 and "1 game log"or n.." game logs"end
 if rep and rep.catalog then t[#t+1]="a list of your saved matches"end
 if rep and rep.note then t[#t+1]="your note"end
 t[#t+1]="info.txt"
 if #t==1 then return t[1]end;return table.concat(t,", ",1,#t-1).." and "..t[#t]
end
-- the extra logs dropped oldest first, then the matches' logs, then the matches, until the zip, its note and its info fit the cap
function R.fit(entries,cap,reserve)
 local dropped={}
 while R.zip_size(entries)+(reserve or 0)>(cap or R.CAP)do
  local at;for i=#entries,1,-1 do if entries[i].extra then at=i;break end end
  if not at then for i=#entries,1,-1 do if entries[i].log then at=i;break end end end
  if not at then for i=#entries,1,-1 do if entries[i].match then at=i;break end end end
  if not at then break end;dropped[#dropped+1]=entries[at].name;table.remove(entries,at)
 end
 return entries,dropped
end
-- the note for its header, every byte but letters, digits and -._~ written as %XX
function R.url_encode(s)return (tostring(s):gsub("[^A-Za-z0-9%-%._~]",function(c)return string.format("%%%02X",c:byte())end))end
function R.said(code,body)
 if code==200 then local c=type(body)=="string"and body:match('"code"%s*:%s*"(%w+)"');if c then return "Report sent. Code "..c..".",true end;return "The report server gave no code."end
 if code==413 then return "Report too big."end
 if code==429 then return "Too many reports, try later."end
 if code==400 then return "The report server did not take the file."end
 if code==nil then return "Could not reach the report server."end
 return "The report server had a fault, try later."
end
-- WinHTTP and ShellExecute under I/O's own names, so other mods' declarations of the same calls do not clash
function R.winhttp(ffi,keep)
 if not ffi then return nil end
 for _,d in ipairs({'void *io_http_open(const uint16_t *agent, uint32_t access, const uint16_t *proxy, const uint16_t *bypass, uint32_t flags) __asm__("WinHttpOpen");',
  'void *io_http_connect(void *session, const uint16_t *server, uint16_t port, uint32_t reserved) __asm__("WinHttpConnect");',
  'void *io_http_request(void *connect, const uint16_t *verb, const uint16_t *object, const uint16_t *version, const uint16_t *referrer, const uint16_t **accept, uint32_t flags) __asm__("WinHttpOpenRequest");',
  'int io_http_timeouts(void *h, int resolve, int connect, int send, int receive) __asm__("WinHttpSetTimeouts");',
  'int io_http_send(void *request, const uint16_t *headers, uint32_t headers_length, void *optional, uint32_t optional_length, uint32_t total_length, uintptr_t context) __asm__("WinHttpSendRequest");',
  'int io_http_write(void *request, const void *buffer, uint32_t length, uint32_t *written) __asm__("WinHttpWriteData");',
  'int io_http_receive(void *request, void *reserved) __asm__("WinHttpReceiveResponse");',
  'int io_http_query(void *request, uint32_t level, const uint16_t *name, void *buffer, uint32_t *length, uint32_t *index) __asm__("WinHttpQueryHeaders");',
  'int io_http_available(void *request, uint32_t *bytes) __asm__("WinHttpQueryDataAvailable");',
  'int io_http_read(void *request, void *buffer, uint32_t length, uint32_t *read) __asm__("WinHttpReadData");',
  'int io_http_close(void *h) __asm__("WinHttpCloseHandle");',
  'void *io_http_callback(void *h, void *callback, uint32_t flags, uintptr_t reserved) __asm__("WinHttpSetStatusCallback");',
  'void *io_module(const char *name) __asm__("GetModuleHandleA");','void *io_proc(void *module, const char *name) __asm__("GetProcAddress");'})do pcall(ffi.cdef,d)end
 local ok,L=pcall(ffi.load,"winhttp");if not ok or not L or not pcall(function()return L.io_http_open and L.io_http_write and L.io_http_close end)then return nil end
 local function wide(s)local b=ffi.new("uint16_t[?]",#s+1);for i=1,#s do b[i-1]=s:byte(i)end;return b end
 local h={}
 -- Off the frame on Windows: WinHTTP works on its own threads once it has a callback, and Lua may not be called from them, so the callback
 -- is a Windows function that ignores what it is handed, and each step is asked again a frame later until WinHTTP takes it. Under Wine,
 -- where this is untried, and where any of it is missing, the calls wait in the frame as before
 local idle
 pcall(function()local K=ffi.load("kernel32");if L.io_http_callback and K.io_proc(K.io_module("ntdll.dll"),"wine_get_version")==nil then idle=K.io_proc(K.io_module("kernel32.dll"),"GetTickCount")end end)
 if idle==nil or R.WINHTTP_WAITS then idle=nil end
 -- what WinHTTP's threads may still write to is kept in keep until the next send, as they can outlast this table
 keep=keep or R
 local function close(r)for _,k in ipairs({"request","connect","session"})do if r[k]~=nil then L.io_http_close(r[k]);r[k]=nil end end end
 h.close=close
 -- asks until it is taken or the seconds run out, a frame between
 local function taken(wait,secs,ask)local t=os.time();while not ask()do if not wait or os.time()-t>secs then return false end;wait()end;return true end
 -- opened and the headers sent with the body's length, short timeouts so a lost server holds the game only briefly
 function h.begin(o)
  local r={};r.session=L.io_http_open(wide("InformationOverload"),0,nil,nil,idle and 0x10000000 or 0);if r.session==nil then return nil end
  L.io_http_timeouts(r.session,3000,3000,5000,8000)
  if idle then if ffi.cast("intptr_t",L.io_http_callback(r.session,idle,0xFFFFFFFF,0))==-1 then close(r);return nil end;r.off=true;keep.held=r end
  r.connect=L.io_http_connect(r.session,wide(o.host),o.port,0);if r.connect==nil then close(r);return nil end
  r.request=L.io_http_request(r.connect,wide("POST"),wide(o.path),nil,nil,nil,o.secure and 0x00800000 or 0);if r.request==nil then close(r);return nil end
  if L.io_http_send(r.request,wide(o.headers),0xFFFFFFFF,nil,0,o.size,0)==0 then close(r);return nil end
  return r
 end
 -- wait, where given, lets a frame pass
 function h.write(r,s,i,j,wait)local p=ffi.cast("const char *",s)+(i-1);local n=j-i+1
  -- taken whole once the connection and the slice before it are done
  if r.off then r.body=s;return taken(wait,12,function()return L.io_http_write(r.request,p,n,nil)~=0 end)end
  local w=ffi.new("uint32_t[1]")
  while n>0 do if L.io_http_write(r.request,p,n,w)==0 or w[0]==0 then return false end;p=p+w[0];n=n-w[0]end;return true end
 function h.finish(r,wait)
  local code,len=ffi.new("uint32_t[1]"),ffi.new("uint32_t[1]",4)
  if r.off then
   if not taken(wait,12,function()return L.io_http_receive(r.request,nil)~=0 end)then return nil end
   if not taken(wait,10,function()len[0]=4;return L.io_http_query(r.request,0x20000013,nil,code,len,nil)~=0 and code[0]>=100 end)then return nil end
   r.body=nil
   -- the reply is short text: read a part at a time into an empty buffer, each part in when the text has grown, until it is as long as
   -- the server said or, with no length given, its object closes
   local buf,size=ffi.new("char[4097]"),ffi.new("uint32_t[1]");r.buf=buf;len[0]=4
   local want=L.io_http_query(r.request,0x20000005,nil,size,len,nil)~=0 and math.min(4096,tonumber(size[0]))or nil
   local n=0
   while n<4096 and not (want and n>=want)do
    if not taken(wait,3,function()return L.io_http_read(r.request,buf+n,4096-n,nil)~=0 end)then break end
    if not taken(wait,want and 3 or 1,function()return #ffi.string(buf)>n end)then break end
    n=#ffi.string(buf);if not want and ffi.string(buf):find("}%s*$")then break end
   end
   return tonumber(code[0]),ffi.string(buf)
  end
  if L.io_http_receive(r.request,nil)==0 then return nil end
  if L.io_http_query(r.request,0x20000013,nil,code,len,nil)==0 then return nil end
  local parts,got,avail,buf=0,{},ffi.new("uint32_t[1]"),ffi.new("char[4096]")
  local read=ffi.new("uint32_t[1]")
  while parts<4096 and L.io_http_available(r.request,avail)~=0 and avail[0]>0 do
   if L.io_http_read(r.request,buf,math.min(4096,avail[0]),read)==0 or read[0]==0 then break end
   got[#got+1]=ffi.string(buf,read[0]);parts=parts+read[0]
  end
  return tonumber(code[0]),table.concat(got)
 end
 return h
end
function R.shell(ffi)
 if not ffi then return nil end
 pcall(ffi.cdef,'void *io_shell_execute(void *hwnd, const char *operation, const char *file, const char *parameters, const char *directory, int show) __asm__("ShellExecuteA");')
 local ok,L=pcall(ffi.load,"shell32");if not ok or not L or not pcall(function()return L.io_shell_execute end)then return nil end
 -- the report picked out in its folder, the folder alone, or a web address in the browser
 return function(path,pick,web)if web then L.io_shell_execute(nil,"open",path,nil,nil,1);return end;L.io_shell_execute(nil,"open","explorer.exe",pick and '/select,"'..path..'"'or '"'..path..'"',nil,1)end
end
-- Windows' own curl, run as a process with no window, so a report goes up while the game draws on: the game only asks each frame whether it
-- has finished. Nil where curl or the calls are missing, as under Proton, and WinHTTP sends instead.
function R.curl(ffi,root)
 if not ffi or type(root)~="string"or root==""then return nil end
 local exe=root:gsub("[/\\]+$","").."\\System32\\curl.exe";local f=open(exe,"rb");if not f then return nil end;f:close()
 for _,s in ipairs({'typedef struct { uint32_t cb; char *reserved; char *desktop; char *title; uint32_t x, y, w, h, cw, ch, fill, flags; uint16_t show, reserved2; uint8_t *reserved3; void *input, *output, *error; } io_startup_info;',
  'typedef struct { void *process; void *thread; uint32_t pid; uint32_t tid; } io_process_info;',
  'int io_create_process(const char *app, char *cmd, void *pa, void *ta, int inherit, uint32_t flags, void *env, const char *cwd, io_startup_info *si, io_process_info *pi) __asm__("CreateProcessA");',
  'uint32_t io_wait(void *h, uint32_t ms) __asm__("WaitForSingleObject");',
  'int io_exit_code(void *h, uint32_t *code) __asm__("GetExitCodeProcess");',
  'int io_terminate(void *h, uint32_t code) __asm__("TerminateProcess");',
  'int io_close_handle(void *h) __asm__("CloseHandle");'})do pcall(ffi.cdef,s)end
 local ok,K=pcall(ffi.load,"kernel32");if not ok or not K or not pcall(function()return K.io_create_process and K.io_wait and K.io_close_handle end)then return nil end
 local c={}
 -- o: url, zip, head and body paths, headers as "Name: value" lines; every value is plain, a note URL-encoded, so none holds a quote
 function c.start(o)
  local args={'"'..exe..'"',"-s","-S","--ssl-revoke-best-effort","--max-time","600","-X","POST"}
  for _,h in ipairs(o.headers)do args[#args+1]='-H "'..h..'"'end
  for _,a in ipairs({'--data-binary "@'..o.zip..'"','-D "'..o.head..'"','-o "'..o.body..'"','"'..o.url..'"'})do args[#args+1]=a end
  local line=table.concat(args," ");local buf=ffi.new("char[?]",#line+1);ffi.copy(buf,line)
  local si=ffi.new("io_startup_info");si.cb=ffi.sizeof(si);local pi=ffi.new("io_process_info")
  if K.io_create_process(nil,buf,nil,nil,0,0x08000000,nil,nil,si,pi)==0 then return nil end
  K.io_close_handle(pi.thread);return {h=pi.process}
 end
 function c.done(p)return p.h==nil or K.io_wait(p.h,0)==0 end
 function c.exit(p)if not p.h then return nil end;local n=ffi.new("uint32_t[1]");if K.io_exit_code(p.h,n)==0 then return nil end;return tonumber(n[0])end
 function c.close(p)if p.h then if K.io_wait(p.h,0)~=0 then K.io_terminate(p.h,1)end;K.io_close_handle(p.h);p.h=nil end end
 return c
end
-- the status of the last response curl wrote to its header file, past any 100 Continue
function R.status_of(head)local code;for n in tostring(head or ""):gmatch("HTTP/[%d%.]+ (%d%d%d)")do code=tonumber(n)end;return code end
local function enabled_mods()
 local ok,list=pcall(function()local dmf=get_mod and get_mod("DMF");local t={}
  for name,m in pairs(dmf and type(dmf.mods)=="table"and dmf.mods or {})do local on=true;if type(m)=="table"and m.is_enabled then on=m:is_enabled()end;if on then t[#t+1]=tostring(name)end end
  table.sort(t);return t end)
 return ok and list or {}
end
function R.new(d)
 local lua=Mods and Mods.lua;local ffi=lua and lua.ffi
 local now=d.now or os.clock;local mods=d.mods or enabled_mods
 local st,job,t0,conn={stage="idle"}
 -- once a report is made the Reports folder is there to open, whatever becomes of the report
 local folder=false
 -- the zip being written, closed and removed when its job dies or is stopped part way
 local held={}
 local function drop()local f,p=held.open,held.path;held.open,held.path=nil,nil;if f then pcall(f.close,f);if p then remove(p)end end end
 local api={}
 local function pause(force)if force or now()-t0>R.BUDGET then coroutine.yield()end end
 local function said(text)st.said=text;if d.notify then d.notify(text)end end
 local function a()return d.adapter()end
 -- the newest matches I/O saved, the last in the catalog, which is in the order they were played, as an imported one's number is not; read as they were saved; one that will not read or decode is passed over,
 -- as the names in it could not be taken out, and an older one is taken in its place
 local function last_matches()
  local ad=a();local people,starts=nil,{}
  local list={};for _,desc in ipairs(d.catalog and d.catalog()or {})do if type(desc)=="table"and type(desc.file)=="string"and not desc.file:lower():match("^import/")then list[#list+1]=desc end end
  local out={};for i=#list,math.max(1,#list-R.MATCHES-2),-1 do if #out>=R.MATCHES then break end;local bytes=ad.read(list[i].file)
   if bytes then local ok,v=pcall(ad.json.decode,bytes)
    if ok and type(v)=="table"and type(v.context)=="table"then people=R.people(v,people);starts[#starts+1]=v.started_at;out[#out+1]={bytes=bytes,desc=list[i],at=v.started_at}end;pause(true)end end
  return out,people,starts
 end
 local function make(note)
  local ad=a()
  local found,people,starts=last_matches();pause(true);people=people or {names={},accounts={},steams={}}
  local logs,why=R.session_logs(ad.list_logs and ad.list_logs()or {},starts);pause(true)
  local raw={};for i,name in ipairs(logs)do raw[i]={ad.read_log(name,R.LOG_CAP)};if raw[i][1]then R.own(raw[i][1],people)end;pause(true)end
  local skip={};for _,m in ipairs(found)do if m.desc.id~=nil then skip[m.desc.id]=true end end
  R.more_people(d.history and d.history()or {},logs[1]and log_key(logs[#logs]),people,skip,pause)
  ;(d.live or R.live)(people)
  local scrub=R.scrubber(people);local entries={}
  -- a part at a time, cut where no id or name can run across: at a line's end in a log, and before a quote that follows a comma in the match,
  -- which inside a string would be escaped
  local function scrubbed(bytes,json)local out,i,cut={},1,json and ',"'or "\n"
   while i<=#bytes do local j=bytes:find(cut,i+R.SCRUB,true)or #bytes;out[#out+1]=scrub.text(bytes:sub(i,j),json);i=j+1;pause()end;return table.concat(out)end
  for _,m in ipairs(found)do entries[#entries+1]={name="matches/match-"..tostring(m.desc.id)..".json",data=scrubbed(m.bytes,true),match=m};m.bytes=nil;pause(true)end
  local broken=d.broken and d.broken();local catalog
  if broken then local raw=ad.read and ad.read("index.json")
   if raw and #raw<=R.CATALOG_CAP then entries[#entries+1]={name="save/index.json",data=scrubbed(raw,true)};catalog="save/index.json"
   elseif raw then catalog="left out, "..#raw.." bytes"else catalog="not found"end;pause(true)
  end
  local trimmed={}
  for i,name in ipairs(logs)do local bytes,size=raw[i][1],raw[i][2];raw[i]=nil
   if bytes then local cut;bytes,cut=R.trim(bytes,size);if cut then trimmed[#trimmed+1]=R.log_entry(name)end
    entries[#entries+1]={name=R.log_entry(name),data=scrubbed(bytes),log=true,extra=why[name]=="extra"}end;pause(true)
  end
  local dropped;entries,dropped=R.fit(entries,R.CAP,8192)
  local n,kept=0,{};for _,e in ipairs(entries)do if e.log then n=n+1 elseif e.match then kept[#kept+1]=e end end
  local info={"Information Overload report","I/O version: "..tostring(d.version and d.version()or "?"),"Game version: "..tostring(d.game and d.game()or "?"),"Made: "..os.date("%Y-%m-%d %H:%M"),
   "Matches: "..(#kept>0 and #kept or "none found")}
  for _,e in ipairs(kept)do info[#info+1]=e.name..": match "..tostring(e.match.desc.id)..", patch "..tostring(e.match.desc.patch)..", started "..tostring(e.match.at or "?")end
  info[#info+1]="Game logs: "..n..", from the sessions those matches were played in and the newest sessions."
  if broken then info[#info+1]="Saving is off: "..broken;info[#info+1]="Save catalog: "..catalog end
  local left=d.left_out and d.left_out();if left and #left>0 then info[#info+1]="Left out on load, missing or unreadable ("..#left.."):";for _,f in ipairs(left)do info[#info+1]=tostring(f)end end
  info[#info+1]=note and "Note: note.txt"or "Note: none written."
  for _,f in ipairs(trimmed)do info[#info+1]="Kept the last 2 MB of "..f.."."end
  for _,f in ipairs(dropped)do info[#info+1]="Left out to fit 9 MB: "..f.."."end
  info[#info+1]=#found>0 and "Names, account ids and Steam ids are replaced. You is the player who made the report, Player1 on are teammates. The game logs may still name players who are in none of your saved matches."
   or "Your own names, account ids and Steam ids are replaced. With no saved match to take other players' names from, the game logs may still hold some. You is the player who made the report."
  local list=mods();info[#info+1]="Enabled mods ("..#list.."):";for _,m in ipairs(list)do info[#info+1]=m end
  local said_note=note and scrub.text(note)
  if note then table.insert(entries,1,{name="note.txt",data=said_note.."\r\n"})end
  table.insert(entries,1,{name="info.txt",data=table.concat(info,"\r\n").."\r\n"})
  local bytes=R.zip(entries,os.date("*t"),pause);entries=nil;pause(true)
  local name="IO-Report-"..os.date("%Y-%m-%d-%H%M")..".zip";local path="Reports/"..name
  local wrote;if ad.write_parts then wrote=ad.write_parts(path,bytes,pause,held)else wrote=ad.write(path,bytes)end
  if not wrote then st={stage="failed"};return said("Could not make the report.")end
  st={stage="made",report={name=name,path=path,size=#bytes,logs=n,matches=#kept,note=note~=nil,note_text=said_note,catalog=catalog=="save/index.json"}};folder=true
  if d.notify then d.notify("Report made.")end
 end
 local function send()
  local rep=st.report;local ad=a()
  local clean=function(s)return (tostring(s or "?"):gsub("[^%w%._%-]",""))end
  local headers={"Content-Type: application/zip","X-IO-Version: "..clean(d.version and d.version()),"X-IO-Game: "..clean(d.game and d.game())}
  if rep.note_text then headers[#headers+1]="X-IO-Note: "..R.url_encode(rep.note_text)end
  local code,body
  local curl=d.curl or not d.http and R.curl(ffi,d.system_root or lua and lua.os and lua.os.getenv and lua.os.getenv("SystemRoot"))
  local p
  if curl and ad.path_of and (not ad.exists or ad.exists(rep.path))then
   local head,out=ad.path_of("Reports/send-head.txt"),ad.path_of("Reports/send-body.txt");remove(head);remove(out)
   p=curl.start({url=(R.SECURE and "https://"or "http://")..R.HOST..":"..R.PORT..R.PATH,zip=ad.path_of(rep.path),head=head,body=out,headers=headers})
   if p then conn={curl,p}
    -- asked once a frame, given up a little after curl's own ten minutes
    local began=os.time();while not curl.done(p)do if os.time()-began>620 then break end;pause(true)end
    local exit=curl.done(p)and curl.exit(p);conn=nil;curl.close(p)
    local function read(path)local f=open(path,"rb");if not f then return nil end;local s=f:read("*a");f:close();return s end
    if exit==0 then code=R.status_of(read(head));body=read(out)end
    remove(head);remove(out)
    -- curl that sent nothing, the host not found or not reached or its own TLS refused, leaves the send to WinHTTP; so does one that
    -- stopped before it connected: an option an older curl does not know (2), an address it could not read (3), a zip it could not open (26).
    -- Any other failure may have come after the server had the report, so it is not sent again
    if exit==6 or exit==7 or exit==35 or exit==60 or exit==2 or exit==3 or exit==26 then p=nil end
   end
  end
  if not p then
   local bytes=ad.read(rep.path)
   if not bytes then st={stage="failed"};return said("The report is gone. Make a new one.")end
   local http=d.http or R.winhttp(ffi,d.keep);if not http then st.stage="made";return said("Could not reach the report server.")end
   local h=http.begin({host=R.HOST,port=R.PORT,secure=R.SECURE,path=R.PATH,size=#bytes,headers=table.concat(headers,"\r\n")})
   if not h then st.stage="made";return said(R.said(nil))end
   conn={http,h};pause(true)
   local function wait()pause(true)end
   for i=1,#bytes,R.SLICE do if not http.write(h,bytes,i,math.min(#bytes,i+R.SLICE-1),wait)then conn=nil;http.close(h);st.stage="made";return said(R.said(nil))end;pause(true)end
   code,body=http.finish(h,wait);conn=nil;http.close(h)
  end
  local text,ok=R.said(code,body);st.stage="made";st.sent=ok or nil
  -- a sent report's code goes to chat, to be copied or read back later, rather than the side notification; a failure is said there
  if ok and d.chat then st.said=text;d.chat("I/O "..text:sub(1,1):lower()..text:sub(2))else said(text)end
 end
 function api.status()return st end
 api.describe=R.describe
 function api.busy()return job~=nil end
 -- note: what the player typed, kept to 500 characters' worth of bytes at most
 function api.make(note)
  if job then return false,"A report is being made or sent."end
  if type(note)=="string"then note=note:gsub("^%s+",""):gsub("%s+$",""):sub(1,2000);if note==""then note=nil end else note=nil end
  st={stage="make",said=nil};job=coroutine.create(function()make(note)end);return true
 end
 -- called only from the confirmed popup
 function api.send()
  if job or not st.report then return false end
  st.stage="send";st.said=nil;st.sent=nil;job=coroutine.create(send);return true
 end
 -- a report deleted from its folder is let go, so Send has nothing to send and the part says none is made
 function api.check()
  local ad=a();if job or not st.report or not ad.exists then return end
  if not ad.exists(st.report.path)then st={stage="idle"}end
 end
 function api.folder()return folder or st.report~=nil end
 -- the I/O Discord, in the player's own browser
 function api.discord()local open=d.shell or R.shell(ffi);if not open then return false end;open(R.DISCORD,false,true);return true end
 -- the I/O wiki, the player manual
 function api.wiki()local open=d.shell or R.shell(ffi);if not open then return false end;open(R.WIKI,false,true);return true end
 function api.open()
  local ad=a();if not ad.path_of or not api.folder()then return false end
  local open=d.shell or R.shell(ffi);if not open then return false end
  api.check();local rep=st.report
  if rep then open(ad.path_of(rep.path),true)else open(ad.path_of("Reports"),false)end;return true
 end
 function api.step()
  if not job then return end
  t0=now();local ok,err=coroutine.resume(job)
  if not ok then job=nil;drop();if conn then pcall(conn[1].close,conn[2]);conn=nil end;local was=st.stage;st={stage="failed",report=was=="send"and st.report or nil}
   if d.info then d.info("I/O report: %s",tostring(err))end;said(was=="send"and "Could not reach the report server."or "Could not make the report.")
  elseif coroutine.status(job)=="dead"then job=nil end
 end
 function api.stop()job=nil;drop();if conn then pcall(conn[1].close,conn[2]);conn=nil end end
 return api
end
return R
