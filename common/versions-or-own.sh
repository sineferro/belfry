# shellcheck shell=bash
# Sourced: the images of common/versions.env as variables, each unless the shell has another, as compose has it
while IFS='=' read -r name image; do
  [[ $name != [A-Z]* || -n ${!name:-} ]] || printf -v "$name" %s "$image"
done < "$(dirname "${BASH_SOURCE[0]}")/versions.env"
unset name image
