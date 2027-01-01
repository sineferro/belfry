#!/usr/bin/env bash
# An MPI job adds up numbers between two machines over simulated InfiniBand, and cables come out under it. Ends with 0 only if the
# job is right, if it finds the other way when a cable between switches is out, and if it ends when a card has no cable any more
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"
LOG=$(mktemp)
cleanup() { rm -f "$LOG"; }
PORT='/sys/class/infiniband/*/ports/1'

soon() { # soon SECONDS COMMAND...: until it is so
  local end=$((SECONDS + $1)); shift
  until "$@"; do
    ((SECONDS < end)) || { echo "still not so: $*" >&2; [[ ! -s $LOG ]] || tail -n 20 "$LOG" >&2; return 1; }
    sleep 0.2
  done
}
cable() { # cable NAME true|false: whether it is out
  api facts/path -d "{\"path\": \"$1\", \"out\": $2}" > /dev/null
  echo "cable $1 is out: $2"
}
active() { [[ $(guest "$1" "cat $PORT/state") == "4: ACTIVE" ]]; }

prepared() {
  local n
  for n in 1 2; do GUEST_TIMEOUT=600 guest "$n" 'cloud-init status --wait > /dev/null'; done
}
ports() { # both are up, and are those that parliament says
  local n guid
  for n in 1 2; do
    soon 60 active "$n"
    guid=$(api status | jq -r ".networks.ib.infiniband.guids[\"server-$n/hca0\"] | \"0x\" + gsub(\":\"; \"\")")
    # ibstat has no colons in it
    guest "$n" ibstat | tee "$LOG" | grep -e State: -e 'Base lid' -e 'Port GUID' -e 'Link layer'
    grep -q "Port GUID: $guid" "$LOG"
  done
}
# shellcheck disable=SC2016 # it is the machine that expands it
program() { # each machine has built it, and may log in to the other, as mpirun does
  local n
  for n in 1 2; do guest "$n" 'test -x beat && command -v job && ssh -o BatchMode=yes "$(tail -n 1 hosts)" hostname'; done
}

begin() { # the job runs, and its lines go to LOG
  : > "$LOG"
  guest 1 'job; echo "the job ended with $?"' > "$LOG" &
  soon 60 beats 4
}
lines() { grep -c 'allreduces/s' "$LOG" || true; }
beats() { (($(lines) >= $1)); }
longest() { # longest FROM: the longest allreduce of the lines after the first FROM, in ms
  awk -v from="$1" '/allreduces\/s/ && ++n > from && $(NF - 1) > most {most = $(NF - 1)} END {print most + 0}' "$LOG"
}
finish() { # somebody ends the job, which was right to the end
  guest 1 'touch /tmp/stop'
  wait
  grep -v INFO "$LOG"
  grep -q '^all sums were right, with 2 ranks$' "$LOG" && grep -q '^the job ended with 0$' "$LOG"
}
runs() {
  begin
  finish
  local way
  way=$(grep -o 'inter-node .*' "$LOG" | sort -u)
  echo "between the machines UCX took: $way"
  # by the card's own transport, and by nothing else
  [[ $way == *rc_mlx5/* && $way != *tcp* && $way != *verbs* ]]
}

spine() { # the one that packets from machine 1 to machine 2 go by, by the tables of the switches
  local from to
  from=$(guest 1 "cat $PORT/lid") to=$(guest 2 "cat $PORT/lid")
  guest 1 "ibtracert $((from)) $((to))" | grep -o 'spine-[12]'
}
other_way() {
  local way now before after pulled
  begin
  way=$(spine)
  pulled=$(lines)
  before=$(longest 0)
  cable "leaf-1-$way" true
  # with the cable still out
  soon 60 beats $((pulled + 8))
  now=$(spine)
  after=$(longest "$pulled")
  cable "leaf-1-$way" false
  finish
  echo "the way was by $way, and then by $now"
  echo "the longest allreduce took $before ms before, and $after ms when the cable went out"
  [[ $now != "$way" ]] && ((before < 1000 && after >= 1000))
}

ended() { grep -q '^the job ended with ' "$LOG"; }
nothing_left() { guest "$1" '! pgrep -x "mpirun|prterun|prted|beat"'; }
no_way() {
  local n
  begin
  cable server-1-cable true
  soon 120 ended
  wait
  grep -e 'allreduces/s' -e 'retry count' -e '^the job ended' "$LOG" | cut -c 1-130
  grep -q 'Transport retry count exceeded' "$LOG"
  if grep -q -e '^the job ended with 0$' -e '^all sums were right' "$LOG"; then return 1; fi
  for n in 1 2; do soon 30 nothing_left "$n"; done
}
again() {
  cable server-1-cable false
  soon 60 active 1
  begin
  finish
}

step "the machines have started, and have their packages" prepared
step "OpenSM has brought up the port of each card" ports
step "both have built the program, and may log in to each other" program
step "the job runs over InfiniBand, and its sums are right" runs
step "a cable between two switches comes out, and the job goes on by the other spine" other_way
step "the card of server-1 loses its cable, and the job ends" no_way
step "the cable is back, and a new job runs" again
