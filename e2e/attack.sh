#!/usr/bin/env bash
# Runs inside the compose network (the "attacker" service). Timestamps are in ms from the Docker
# host's clock, the same clock the detector stamps detections with, so the phases can be subtracted.
set -u
G=http://gateway:8080
now(){ date +%s%3N; }
ev(){ curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' \
        -d "{\"source\":\"$1\",\"type\":\"process_start\"}" "$G/events"; }
for _ in $(seq 1 120); do curl -fs "$G/healthz" >/dev/null && break; sleep 1; done

# 1. Canary: a flood from a throwaway source proves the whole loop is live (and warms the JVM and the
#    consumer group) before anything is timed. Its numbers are not reported.
c0=$(now); n=0; code=202
while [ "$code" != 403 ]; do
  code=$(ev canary); n=$((n+1))
  [ $n -ge 60 ] && sleep 0.2
  [ $(( $(now) - c0 )) -gt 180000 ] && { echo "RESULT FAIL canary was never contained in 180 s (is the detector running?)"; exit 1; }
done
echo "canary contained after $n events, $(( $(now) - c0 )) ms (warm-up, not reported)"
sleep 2

# 2. The timed attack: sensor edr-9 floods valid events as fast as one client can send them.
t0=$(now); n=0; t50=0; tblock=0
while :; do
  code=$(ev edr-9); n=$((n+1)); t=$(now)
  [ $n -eq 50 ] && t50=$t
  [ "$code" = 403 ] && { tblock=$t; break; }
  [ $((t - t0)) -gt 60000 ] && break
done
[ "$tblock" = 0 ] && { echo "RESULT FAIL edr-9 not contained within 60 s ($n events)"; exit 1; }
accepted=$((n-1))
leaked=0; for _ in $(seq 1 200); do [ "$(ev edr-9)" = 403 ] || leaked=$((leaked+1)); done
healthy=$(ev edr-1)
echo "RESULT T0=$t0 T50=$t50 TBLOCK=$tblock ACCEPTED=$accepted LEAKED=$leaked HEALTHY=$healthy"
