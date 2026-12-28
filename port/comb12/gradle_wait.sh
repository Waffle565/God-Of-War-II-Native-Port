#!/bin/bash
# comb12: wait while a Gradle build runs (the user's "claude app android" builds: a gradle client = GradleWrapperMain /
# gradle launcher process is alive only during a build; idle daemons do not count). usage: source port/comb12/gradle_wait.sh; gradle_wait
gradle_wait() {
  local n
  while :; do
    n=$(powershell -NoProfile -c "@(Get-CimInstance Win32_Process -Filter \"Name='java.exe'\" | Where-Object { \$_.CommandLine -match 'GradleWrapperMain|org.gradle.launcher.GradleMain' }).Count" | tr -d '\r')
    [ "${n:-0}" = 0 ] && return 0
    echo "gradle_wait $(date +%T): $n gradle build client(s) alive: wait 2 min"; sleep 120
  done
}
