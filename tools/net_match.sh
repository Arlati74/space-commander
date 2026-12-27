#!/bin/bash
# Plays networked matches between separate copies of the game on this machine.
# usage: net_match.sh GODOT PICTURE_FOLDER   (needs xvfb-run)
# BLIND=1 net_match.sh ... draws nothing, which is faster and takes no pictures
# MAP=dome net_match.sh ... picks the map
# MODE=brawl KILLS=5 net_match.sh ... is a free for all
# MODE=mission net_match.sh ... hunts the Leviathan, or with MAP=carrier the alien carrier, or MAP=jupiter the keys (DOOMED=1 to lose)
# MODE=race MAP=mesa GAP=10000 net_match.sh ... races in low flying
# MOST=150 net_match.sh ... gives them longer than 110 seconds
cd "$(dirname "$0")/.."
G=$1; OUT=$2
QUIET="timeout ${MOST:-110} $G --headless --path . -s tests/play_net.gd --"
[ -n "$BLIND" ] && SEEN=$QUIET || SEEN="timeout ${MOST:-110} xvfb-run -a $G --path . --resolution 1280x720 -s tests/play_net.gd --"
L=$(mktemp -d)
python3 tools/bad_network.py 48000 47820 10 10 3 & P=$!
JOBS=()
$SEEN host Ana 4 pilot 4 "$OUT" > $L/ana.log 2>&1 & JOBS+=($!)
$SEEN join Ben 47820 "$OUT" > $L/ben.log 2>&1 & JOBS+=($!)
$QUIET join Cy 48000 > $L/cy.log 2>&1 & JOBS+=($!)
$QUIET join Dee 48000 > $L/dee.log 2>&1 & JOBS+=($!)
wait "${JOBS[@]}"
kill $P
grep -hE 'SCENE|FIGHT|RESULT|RACE|MISSION|BRAWL|CHASE|BACK|SCRIPT|at:.*gd' $L/*.log
