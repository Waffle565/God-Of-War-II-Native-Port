#!/bin/bash
# sw-cpu2ab (2026-12-25), level walk: one driving step during walk_stay.sh (run dir from port/cpu2ab/walk.dir).
# Tokens: L<x>,<y>,<s> = hold the left stick (x / y in -1..1, up = +y) for s seconds; R<x>,<y>,<s> = right stick
# (camera); w<s> = sleep; any other token = a click (A B X Y DUP DDOWN DLEFT DRIGHT ZR ZL R L ...; never HOME / PLUS
# here). Refuses to press anything unless GoW II is the running title. Ends with a shot <dir>/drive/d<k>.jpg and a 640 px copy s<k>.jpg.
G2="/c/Users/lovas/Claude/God Of War II"; O="$G2/port/cpu2ab"; TID=0100D0D0600C0000
S=$(cat "$O/walk.dir" 2>/dev/null) || { echo "no walk in progress"; exit 1; }
D="$S/drive"; mkdir -p "$D"
Bt() { bash "$G2/port/clk1/bot.sh" "$@" 2>/dev/null; }
t=$(Bt title | tr -d '\r\n '); [ "$t" = "$TID" ] || { echo "game not running (title ${t:-none}): nothing pressed"; exit 1; }
hx() { python -c "import sys; v=max(-1.0,min(1.0,float(sys.argv[1]))); print(int(v*0x7FFF))" "$1"; }
for tok in "$@"; do
  case $tok in
    HOME|PLUS|CAPTURE) echo "refused: $tok"; continue ;;
    [LR]*,*,*) side=LEFT; [ "${tok:0:1}" = R ] && side=RIGHT; IFS=, read -r x y s <<< "${tok:1}"
      Bt cmd setStick $side $(hx "$x") $(hx "$y") >/dev/null; sleep "$s"; Bt cmd setStick $side 0 0 >/dev/null ;;
    w*) sleep "${tok#w}" ;;
    *) Bt click "$tok" >/dev/null; sleep 0.4 ;;
  esac
done
k=$(ls "$D"/d*.jpg 2>/dev/null | wc -l); k=$((k + 1))
Bt shot "$D/d$k.jpg" >/dev/null
python -c "import sys; from PIL import Image; Image.open(sys.argv[1]).resize((640,360)).save(sys.argv[2], quality=70)" "$D/d$k.jpg" "$D/s$k.jpg" && echo "$D/s$k.jpg"
