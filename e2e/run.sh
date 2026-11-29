#!/usr/bin/env bash
# Aegis end to end: time to detect and time to contain, measured on the real pipeline.
#   gateway (Kafka build) -> Redpanda -> detector (Java) -> Redpanda -> rpk | responder -> gateway block
# Builds everything, warms it up with a canary attack, runs one timed attack, prints and saves a
# Markdown table, then tears everything down. Needs Docker; first run downloads images (~2 GB).
# Usage (Git Bash):  bash e2e/run.sh        Results: e2e/results/e2e-<time>.md
set -u
cd "$(dirname "$0")" || exit 1
export MSYS_NO_PATHCONV=1
C=(docker compose -f docker-compose.e2e.yml)
STAMP=$(date -u +%Y%m%dT%H%M%SZ); mkdir -p results; OUT="results/e2e-$STAMP.md"
cleanup(){ "${C[@]}" down -v >/dev/null 2>&1; }
trap cleanup EXIT
cleanup
echo "Building and starting the pipeline (the first run takes several minutes)..."
"${C[@]}" up -d --build redpanda topics gateway detector bridge || { echo "Stack failed to start"; exit 1; }
echo "Warming up with a canary attack, then timing the real one..."
A=$("${C[@]}" run --rm attacker 2>&1); echo "$A" | grep -v '^RESULT'
R=$(echo "$A" | grep '^RESULT ')
case "$R" in "RESULT T0="*) ;; *) echo "$R"; "${C[@]}" logs --no-color detector bridge | tail -30; exit 1;; esac
eval "$(echo "${R#RESULT }" | tr ' ' '\n' | sed 's/^/export /')"
DET=$(timeout 30 "${C[@]}" exec -T redpanda rpk topic consume detections -X brokers=redpanda:9092 -o start -n 2 -f '%v\n' 2>/dev/null | tr -d '\r' | grep '"group_key":"edr-9"' | head -1)
DAT=$(echo "$DET" | sed -E 's/.*"detected_at":"([^"]+)".*/\1/'); TD=$(date -u -d "$DAT" +%s%3N 2>/dev/null || echo 0)
TOOK=$("${C[@]}" logs --no-color bridge 2>/dev/null | tr -d '\r' | grep 'key="source:edr-9"' | tail -1 | sed -E 's/.* in ([^ ]+)$/\1/')
{
echo "## Aegis end to end: detect and contain ($STAMP)"
echo
echo "Real pipeline in Docker on one machine: gateway (Kafka build) -> Redpanda -> detector -> Redpanda -> responder -> gateway block."
echo "Rule \`sensor-flood\`: 50 events from one source within 10 s. One client floods as fast as it can."
echo
echo "| Measure | Value |"
echo "|---|--:|"
echo "| Threshold crossed (50th event) to detection published (**time to detect**) | $((TD - T50)) ms |"
echo "| Detection published to first refusal (**time to contain**) | $((TBLOCK - TD)) ms |"
echo "| Threshold crossed to first refusal (detect + contain) | $((TBLOCK - T50)) ms |"
echo "| Attack start to first refusal (includes sending the 50 events the rule needs) | $((TBLOCK - T0)) ms |"
echo "| Hostile events accepted before containment (50 were needed to trigger the rule) | $ACCEPTED |"
echo "| Hostile events accepted after containment | $LEAKED of 200 |"
echo "| Healthy sensor after containment | HTTP $HEALTHY |"
echo "| Responder's own block call (from its log) | ${TOOK:-n/a} |"
echo
echo "Clocks: the attack and the detection timestamps come from the same Docker host clock."
[ "$TD" = 0 ] && echo "Note: the detection timestamp could not be read; the detect/contain split is missing."
} | tee "$OUT"
[ "$LEAKED" = 0 ] && [ "$HEALTHY" = 202 ] && echo "**Contained.** Saved to e2e/$OUT" || { echo "**CONTAINMENT INCOMPLETE**"; exit 1; }
