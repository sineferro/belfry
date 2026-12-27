#!/usr/bin/env bash
# Traffic runs between two servers with two network cards each, while a cable comes out, a switch loses its power, and cables are
# swapped, and last one loses frames. Ends with 0 only if LLDP finds the cabling of site.yaml, and what is wrong with it while two
# are swapped, and if the traffic goes on each time
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"
FIRST=enp1s0np0 SECOND=enp2s0np0 # the cards in slot 1 and 2, as Linux names them. The site file has the same names
LOG=$(mktemp)
cleanup() { rm -f "$LOG"; }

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
feed() { # feed NAME true|false: whether it is on
  api facts/feed -d "{\"feed\": \"$1\", \"on\": $2}" > /dev/null
  echo "power by $1 is on: $2"
}
link() { # link NAME MEMBER VALUE: another fact of a cable, by the card that it is at
  api facts/link -d "{\"link\": \"$1\", \"$2\": $3}" > /dev/null
  echo "cable of $1: $2 is $3"
}

prepared() {
  local n
  for n in 1 2; do GUEST_TIMEOUT=600 guest "$n" 'cloud-init status --wait > /dev/null'; done
}

planned() { # each card with its port at a switch, as site.yaml has them
  api status | jq -r '.facts.links[] | select(.a | startswith("server-")) | "\(.a) \(.b)"' | sort
}
heard() { # the same by what lldpd in the machines hears, where `nothing` is a card that hears no switch
  local n
  for n in 1 2; do
    guest "$n" 'lldpcli -f json0 show neighbors' | jq -r --arg n "$n" '
      ([.lldp[].interface[]? | {key: .name, value: "\(.chassis[0].name[0].value)/\(.port[0].id[0].value)"}] | from_entries) as $at
      | $ARGS.positional[] | "server-\($n)/\(.) \($at[.] // "nothing")"' --args "$FIRST" "$SECOND"
  done | sort
}
cabling() { # a line for each card, and 0 if all four are where they should be
  local card want is right=0
  while read -r card want is; do
    if [[ $is == "$want" ]]; then echo "$card is at $is"; right=$((right + 1))
    else echo "$card is at $is, and should be at $want"; fi
  done < <(join <(planned) <(heard))
  ((right == 4))
}
as_planned() { soon 60 cabling > /dev/null; cabling; }

active() { guest "$1" 'cat /sys/class/net/bond0/bonding/active_slave'; }
is_active() { [[ $(active "$1") == "$2" ]]; }
has_link() { [[ $(guest "$1" "cat /sys/class/net/$2/carrier") == "$3" ]]; } # has_link N CARD 1|0

begin() { # server-2 sends to server-1 until finish. A line for each tenth of a second, of what arrived, goes to LOG
  guest 2 'iperf3 -s -1 -D && until ss -Hltn sport = :5201 | grep -q .; do sleep 0.1; done'
  : > "$LOG"
  guest 1 'iperf3 -c 10.80.0.2 -B 10.80.0.1 -R -b 50M -t 600 -i 0.1 -f m --forceflush 2>&1 || true' > "$LOG" &
  soon 30 arrived 10
}
tenths() { awk '$1 == "[" && $4 == "sec" && !/sender|receiver/ {print $5}' "$LOG"; } # what arrived in each
arrived() { (($(tenths | awk '$1 > 0' | wc -l) >= $1)); } # at least so many had something
stood() { # the longest time in which nothing arrived
  tenths | awk '{n = $1 > 0 ? 0 : n + 1; if (n > most) most = n} END {printf "%.1f s\n", most / 10}'
}
goes_on() { # with whatever is wrong now
  soon 30 arrived $(($(tenths | awk '$1 > 0' | wc -l) + 20))
  echo "traffic goes on, at server-1 by $(active 1) and at server-2 by $(active 2)"
}
finish() { # one connection held from begin to here, as iperf3 ends for no other reason than that it is told to
  guest 1 'pkill -INT -x iperf3'
  wait
  guest 2 'while pgrep -x iperf3; do sleep 0.1; done > /dev/null'
  grep -e receiver -e '^iperf3: ' "$LOG"
  [[ $(grep '^iperf3: ' "$LOG") == 'iperf3: interrupt - the client has terminated' ]]
  echo "the longest time in which nothing arrived: $(stood)"
}
bytes() { guest 1 "cat /sys/class/net/$1/statistics/rx_bytes"; }

runs() {
  local n before after
  for n in 1 2; do soon 30 is_active "$n" "$FIRST"; done
  before=$(bytes "$FIRST")
  begin
  goes_on
  finish
  after=$(bytes "$FIRST")
  echo "bytes that came in by $FIRST of server-1: $((after - before))"
  # in 3 s of 50 Mbit/s are 18 MB
  ((after - before > 10000000))
}

pulled() {
  begin
  cable server-1-cable-1 true
  soon 10 has_link 1 "$FIRST" 0
  soon 10 is_active 1 "$SECOND"
  is_active 2 "$FIRST"
  goes_on
  cable server-1-cable-1 false
  soon 10 has_link 1 "$FIRST" 1
  soon 10 is_active 1 "$FIRST"
  goes_on
  finish
}

dark() {
  local n
  begin
  feed feed-1 false
  for n in 1 2; do soon 10 has_link "$n" "$FIRST" 0; soon 10 is_active "$n" "$SECOND"; done
  goes_on
  feed feed-1 true
  for n in 1 2; do soon 30 has_link "$n" "$FIRST" 1; soon 10 is_active "$n" "$FIRST"; done
  goes_on
  finish
  as_planned
}

swapped() { [[ $(heard) == *"server-1/$SECOND leaf-1/swp2"*"server-2/$FIRST leaf-2/swp1"* ]]; }
swap() { # the cables of server-1/$SECOND and server-2/$FIRST, so that each server has both cards at one leaf
  begin
  link "server-1/$SECOND" to '"leaf-1/swp2"'
  soon 40 swapped
  goes_on
  if cabling; then return 1; fi
  link "server-1/$SECOND" to '"leaf-2/swp1"'
  as_planned
  finish
}

echoes() { # how many of 200 echoes to server-2 came back
  guest 1 'ping -q -i 0.01 -c 200 -W 1 -I 10.80.0.1 10.80.0.2 || true' | awk '/transmitted/ {print $4}'
}
losing() {
  local by_first by_second
  link "server-1/$FIRST" loss 0.1
  by_first=$(echoes)
  has_link 1 "$FIRST" 1
  is_active 1 "$FIRST"
  echo "server-1 still goes by $FIRST, whose link is up. Of 200 echoes came back: $by_first"
  guest 1 "ip link set bond0 type bond active_slave $SECOND"
  by_second=$(echoes)
  echo "by $SECOND: $by_second"
  link "server-1/$FIRST" loss 0
  guest 1 "ip link set bond0 type bond active_slave $FIRST"
  ((by_first > 0 && by_first < 200 && by_second == 200))
}

step "the machines have started, and have their packages" prepared
step "LLDP finds each card at the port that the site file says" as_planned
step "traffic runs from server-2 to server-1 by the bonds" runs
step "the first cable of server-1 comes out, and goes back in" pulled
step "a feed of the rack fails, and leaf-1 with it, and comes back" dark
step "two cables are swapped: the traffic goes on, and LLDP finds it. Then they are put right" swap
step "a cable loses frames, which the bond does not see, until somebody takes the other card" losing
