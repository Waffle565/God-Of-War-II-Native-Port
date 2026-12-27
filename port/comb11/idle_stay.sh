#!/bin/bash
# perf-comb11: STAY_CMD that presses nothing: a shot at the title menu after IDLE_S s (default 60). usage: idle_stay.sh <run dir>
sleep ${IDLE_S:-60}; bash "/c/Users/lovas/Claude/God Of War II/port/clk1/bot.sh" shot "$1/idle_end.jpg" >/dev/null
