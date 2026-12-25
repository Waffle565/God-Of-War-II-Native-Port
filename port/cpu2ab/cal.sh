#!/bin/bash
# sw-cpu2ab: calibration step during long run part 2: <tokens...> then a small shot cal/<k>.jpg (480 px)
G2="/c/Users/lovas/Claude/God Of War II"; D="$G2/port/cpu2ab/r16_r17_A/run3/cal"
Bt() { bash "$G2/port/clk1/bot.sh" "$@" >/dev/null 2>&1; }
for t in "$@"; do case $t in w*) sleep "${t#w}";; SDOWN) Bt cmd setStick LEFT 0 -0x7FFF; sleep 0.25; Bt cmd setStick LEFT 0 0; sleep 0.8;;
  [MN][0-3]) yn=""; [ "${t:0:1}" = N ] && yn=yn; for i in 1 2 3 4 5 6 7 8; do Bt shot "$D/nav.jpg"; r=$(python "$G2/port/cpu2ab/menu_sel.py" "$D/nav.jpg" $yn) || { echo "nav: not the menu ($r)"; break; }
    r=${r%% *}; [ "$r" = "${t:1}" ] && break; if [ "$r" -lt "${t:1}" ]; then d=-0x7FFF; else d=0x7FFF; fi
    Bt cmd setStick LEFT 0 $d; sleep 0.2; Bt cmd setStick LEFT 0 0; sleep 0.8; done; rm -f "$D/nav.jpg";;
  SUP) Bt cmd setStick LEFT 0 0x7FFF; sleep 0.25; Bt cmd setStick LEFT 0 0; sleep 0.8;; *) Bt click "$t"; sleep 0.6;; esac; done
k=$(ls "$D" | wc -l); k=$((k + 1)); Bt shot "$D/c$k.jpg"
python -c "import sys; from PIL import Image; Image.open(sys.argv[1]).resize((480,270)).save(sys.argv[2], quality=70)" "$D/c$k.jpg" "$D/s$k.jpg"
echo "$D/s$k.jpg"
