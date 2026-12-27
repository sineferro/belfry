# shellcheck shell=bash
# What the make.sh of each dump does the same way. It is sourced at the root of belfry, once NAME, HERE (the directory of the
# make.sh) and FAMILY are set. The dump goes to $work/src and the roost of the work is $work/roost
work=$(mktemp -d)
bmc=
end() {
  [[ -z $bmc ]] || kill "$bmc" 2> /dev/null || true
  rm -rf "$work"
}
trap end EXIT
mkdir "$work/src"
# The key is no secret, so that each run draws the same names in place of the real ones. The dump is public as it is
printf belfry | openssl dgst -sha256 -binary > "$work/pseudonyms"
chmod 0600 "$work/pseudonyms"

# replay PATH...: answers as the BMC did, but for what begins with a PATH, and captures that with roost
replay() {
  local port=${PORT:-18444}
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj /CN=127.0.0.1 \
    -keyout "$work/key" -out "$work/cert" 2> /dev/null
  python3 -I third-party/serve.py "$work/src" "$work/cert" "$work/key" "$port" "$@" &
  bmc=$!
  until curl -sk -o /dev/null "https://127.0.0.1:$port/redfish/v1"; do kill -0 "$bmc"; sleep 0.1; done

  roost init "$work/roost" > /dev/null
  [[ $FAMILY == dmtf ]] || cp "roost/families/$FAMILY.yaml" "$work/roost/families/"
  mkdir -p "$work/roost/captures/raw"
  printf 'interval: 1ms\nlog-pages: 100\nlog-entries: 2000\nmax-members: 20000\n' > "$work/capture.yaml"
  ROOST_USER=x ROOST_PASSWORD=not-a-secret roost capture --raw --out "$work/roost/captures/raw/$NAME" \
    --target "https://127.0.0.1:$port" --insecure --auth basic --label "$NAME" --config "$work/capture.yaml" --no-probes \
    --pass2 none 2> "$work/log" || { cat "$work/log" >&2; exit 1; }
}

# scaffold: sanitizes the capture and has roost write a machine of it. The first run may report what is no secret. A waive.py in
# HERE lets that pass and nothing else
scaffold() {
  local raw=$work/roost/captures/raw/$NAME waivers=$work/roost/waivers/$NAME.jsonl
  if ! sanitize "$raw"; then
    [[ -f $HERE/waive.py ]] || { cat "$work/log" >&2; exit 1; }
    mkdir -p "$work/roost/waivers"
    python3 -I "$HERE/waive.py" "$raw.sanitized" > "$waivers"
    rm -r "$raw.sanitized" "$raw.sanitized.sanitize-report.json"
    echo "waivers: $waivers" > "$work/sanitize.yaml"
    sanitize "$raw" --config "$work/sanitize.yaml" || { cat "$work/log" >&2; exit 1; }
  fi
  roost capture tag --in "$work/roost/captures/sanitized/$NAME" --family "$FAMILY"
  roost scaffold --roost "$work/roost" --capture "$NAME" --platform "$NAME" --machine "$NAME" > /dev/null
}
sanitize() {
  local raw=$1; shift
  roost capture sanitize --roost "$work/roost" --in "$raw" --key "$work/pseudonyms" "$@" 2> "$work/log"
}

# publish LICENCE COPYRIGHT: writes the machine with its notice
publish() {
  {
    echo "# SPDX-License-Identifier: $1"
    echo "# Copyright (c) $2. Changed: converted by third-party/$(basename "$HERE")/make.sh"
    cat "$work/roost/machines/$NAME.yaml"
  } > "roost/machines/$NAME.yaml"
  chmod 0644 "roost/machines/$NAME.yaml"
}
