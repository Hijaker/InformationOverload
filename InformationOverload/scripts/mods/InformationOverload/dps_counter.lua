local D={}
function D.new()return {version=1,timeout=5}end
-- a pause of the timeout starts a new burst: the damage and hits add up in all_total and all_hits.
-- The rate while hitting is taken burst by burst. A burst of n hits spans n-1 gaps between them, so its time is its span and one gap more,
-- span*n/(n-1), and a burst of one hit has no gap to time: its damage stays out of the rate, as its time does. timed_span and timed_total
-- hold the bursts that ended, burst_hits and burst_total the one still open; all_span is the bare gaps, as older saves have them
function D.hit(s,t,total)
 if not total or total<=0 then return end
 if s.last and t-s.last>=s.timeout then
  local span,n=s.last-(s.first or s.last),s.burst_hits or 0
  s.all_span=(s.all_span or 0)+span
  if n>1 then s.timed_span=(s.timed_span or 0)+span*n/(n-1);s.timed_total=(s.timed_total or 0)+(s.burst_total or 0)end
  s.first=nil;s.burst_hits=0;s.burst_total=0
 end
 s.all_total=(s.all_total or 0)+total;s.all_hits=(s.all_hits or 0)+1;s.first=s.first or t;s.last=t
 s.burst_hits=(s.burst_hits or 0)+1;s.burst_total=(s.burst_total or 0)+total
end
return D
