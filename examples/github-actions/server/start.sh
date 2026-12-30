#!/usr/bin/env bash
# Starts the machine of compose.yaml, and says by the step's outputs how to reach it
set -euo pipefail
belfry=$(cd "$(dirname "$0")/../../.." && pwd)
fail() { echo "::error::$*"; exit 1; }

command -v docker > /dev/null || fail "this needs docker, which the runner does not have"
for port in "$INPUT_REDFISH_PORT" "$INPUT_IPMI_PORT"; do
  [[ $port =~ ^[1-9][0-9]{0,4}$ ]] || fail "'$port' is not a port"
done
roost=$belfry/roost
if [[ -n $INPUT_ROOST ]]; then
  cd "$GITHUB_WORKSPACE"
  roost=$(cd "$INPUT_ROOST" 2> /dev/null && pwd) || fail "roost: there is no directory '$INPUT_ROOST'"
fi
[[ $INPUT_MACHINE =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ && -d $roost/platforms/$INPUT_MACHINE ]] ||
  fail "machine: '$INPUT_MACHINE' is none of $(cd "$roost" && printf '%s ' platforms/*/ | sed 's#platforms/##g; s#/##g')"

# one file for all that needs the same settings later: docker compose here, act, and the end of the job
project=belfry-server-$INPUT_REDFISH_PORT
settings=$RUNNER_TEMP/$project
printf 'export %s=%q\n' COMPOSE_PROJECT_NAME "$project" COMPOSE_FILE "$belfry/compose.yaml" MACHINE "$INPUT_MACHINE" \
  ROOST_DIR "$roost" REDFISH_PORT "$INPUT_REDFISH_PORT" IPMI_PORT "$INPUT_IPMI_PORT" > "$settings.env"
{
  echo '#!/usr/bin/env bash'
  cat "$settings.env"
  echo 'exec docker compose exec -T machine act "$@" < /dev/null'
} > "$settings.act"
chmod +x "$settings.act"
echo "settings=$settings.env" >> "$GITHUB_STATE"
# shellcheck source=/dev/null
. "$settings.env"
docker compose up -d --wait || { docker compose logs --no-color; fail "the machine did not start"; }
cat >> "$GITHUB_OUTPUT" <<END
redfish=https://127.0.0.1:$REDFISH_PORT
address=127.0.0.1
redfish_port=$REDFISH_PORT
ipmi_port=$IPMI_PORT
username=admin
password=example-password
act=$settings.act
END
echo "$MACHINE answers Redfish at https://127.0.0.1:$REDFISH_PORT and IPMI at UDP port $IPMI_PORT of 127.0.0.1"
