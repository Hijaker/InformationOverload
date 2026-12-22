-- Diagnostic timing only. Never reads history, collects garbage, or changes a save.
local T={}
function T.new(mod,context)
 local now,label
 local ffi=Mods and Mods.lua and Mods.lua.ffi
 if ffi then
  pcall(ffi.cdef,"int QueryPerformanceCounter(int64_t *c); int QueryPerformanceFrequency(int64_t *f);")
  local ok,clock=pcall(function()
   local frequency,counter=ffi.new("int64_t[1]"),ffi.new("int64_t[1]")
   assert(ffi.C.QueryPerformanceFrequency(frequency)~=0 and tonumber(frequency[0])>0)
   local scale=1000/tonumber(frequency[0])
   -- the counter is read as its two 32-bit halves, which are plain numbers: reading it whole makes a boxed 64-bit value every time
   local half,read=ffi.cast("uint32_t *",counter),ffi.C.QueryPerformanceCounter
   assert(read(counter)~=0 and half[1]*4294967296+half[0]==tonumber(counter[0]))
   return function()read(counter);return (half[1]*4294967296+half[0])*scale end
  end)
  if ok then now,label=clock,"wall"end
 end
 -- with no clock at all nothing is timed
 if not now then local system=Mods and Mods.lua and Mods.lua.os or rawget(_G,"os");now=function()local clock=system and system.clock;if clock then return clock()*1000 end end;label="clock-fallback"end
 local last={};local trace={}
 trace.start=now
 local function report(tag,ms,ended)
   local name=tag
   if type(tag)=="function"then local info=debug.getinfo(tag,"S");name=tostring(info.short_src or info.source)..":"..tostring(info.linedefined)end
   if last[name]and ended-last[name]<1000 then return end;last[name]=ended
   if mod.info then mod:info("I/O slow %s: %.1f ms (%s), heap %.1f MB; %s",tostring(name),ms,label,collectgarbage("count")/1024,context and context()or "")end
 end
 function trace.finish(tag,began)
  if not began then return end
  local ended=now();if not ended then return end
  local ms=ended-began;if ms<50 then return end
  -- A diagnostic failure must not escape into the callback being measured.
  pcall(report,tag,ms,ended)
 end
 return trace
end
return T
