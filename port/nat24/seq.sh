#!/bin/bash
# gow2-nat24: candidate check of update_nat24b (gow2-nat24 on e5e488d) with paired fights vs the default, order alternated
cd "/c/Users/lovas/Claude/God Of War II/port/nat24" || exit 1
until [ ! -f "../switch/console.lock" ]; do sleep 30; done
UPD=update_nat24b bash runcon.sh con1 "Pb 1b M 1 2 3"
UPD=update_nat24b bash runcon.sh con2 "1b Pb"
UPD=update_nat24b bash runcon.sh con3 "Pb 1b"
UPD=update_nat24b bash runcon.sh con4 "1b Pb"
echo SEQ_DONE
