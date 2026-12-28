#!/bin/bash
# perf-comb11 s6 (night 2026-12-28): long sessions of update_comb11 with all four flags (sess_walk_w.sh arm Z, group h:
# phase 1 New Game arena fight kept going by checkpoint restarts, power meter + thermal stop 48): HSECS 1500 (25 min),
# post-check, HSECS 3600 (60 min), post-check. Test card in claude's folder (CARD_PATH / MIG_PATH), never a user save.
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; C=port/comb11; O=port/cpu2ab
UIDD=$(grep -a '^GOW_MC0=' $O/r54_w_X/run3/env.txt | sed 's#.*/switch/gow2/users/##; s#/.*##'); [ ${#UIDD} = 32 ] || exit 1
export MIG_PATH=switch/gow2/users/$UIDD/hw_mig.mcd CARD_PATH=switch/gow2/users/$UIDD/hw_test.mcd USERCHK=1
for h in ${HLIST:-1500 3600}; do
  HSECS=$h EST=$((h + 900)) CAP=$((h + 1800)) MAXW=3600 bash $O/sess_walk_w.sh h Z > $C/sess_s6_$h.out 2>&1
  echo "h $h done $(date +%T)"; bash $C/pcheck.sh $C/post_s6_$h.out || { echo "POSTCHECK not OK: stop"; exit 3; }
  # (2026-12-28: skip the "run rNN ... env '...GOW_THERM_STOP_C=48...'" description line: it matched STOP and ended
  # the chain after a clean 1500 s session; real stops print ": STOP" / "stopping" / a thermal-stop line)
  rd=$(sed -n 's/^ACCEPT ok (\(.*\))$/\1/p' $C/sess_s6_$h.out | tail -1)
  [ -n "$rd" ] && grep -aq "\[switch-therm\] STOP" "$rd/log.txt" && { echo "session $h: thermal stop in the game log: no further session"; exit 5; }
  grep -v "^[0-9:]* run r[0-9]" $C/sess_s6_$h.out | grep -q "STOP\|stopping" && { echo "session $h reported a stop: no further session"; exit 4; }
done
echo CHAIN_DONE
