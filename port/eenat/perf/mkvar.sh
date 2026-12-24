#!/bin/bash
# mkvar.sh <variant> <lot file>: a bench variant dir from master's dry.h + RealEnv and one lot file
M="/c/Users/lovas/Claude/God Of War II"; P=${EPERF_VARS_WIN:?set EPERF_VARS_WIN (Git Bash path of the variants dir)}; V=$P/$1; mkdir -p $V
cp "$M/port/eenat/dry.h" $V/eenat_dry.h; cp "$2" $V/l08.inc
a=$(grep -n "// ---- memory access of the native functions" "$M/port/ee1/gow2_ee_native.cpp" | cut -d: -f1); b=$(grep -n "^#undef EE1_SLOW" "$M/port/ee1/gow2_ee_native.cpp" | cut -d: -f1)
{ echo '#pragma once'; echo 'namespace ee1 {'; sed -n "${a},${b}p" "$M/port/ee1/gow2_ee_native.cpp"; echo '}'; } > $V/realenv.h
