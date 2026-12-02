#!/usr/bin/env bash
# Prints, as a JSON array, the CurseForge game version IDs matching the .toc
# interface (16001 -> "1.60.1", Forever). Needs CF_API_KEY, curl and jq.
# Fails when the token is refused or CurseForge has no such game version.
set -euo pipefail

iface=$(sed -n 's/^## Interface: *//p' ThreatIndicator.toc | tr -d '\r')
gv="$((iface / 10000)).$((iface / 100 % 100)).$((iface % 100))"
versions=$(curl -sS -w '\n%{http_code}' -H "X-Api-Token: $CF_API_KEY" https://wow.curseforge.com/api/game/versions)
code=${versions##*$'\n'}
if [ "$code" != "200" ]; then
    echo "CurseForge refused the request (HTTP $code): check the CF_API_KEY secret" >&2
    exit 1
fi
ids=$(printf '%s' "${versions%$'\n'*}" | jq -c --arg n "$gv" '[.[] | select(.name == $n) | .id]')
if [ "$ids" = "[]" ]; then
    echo "CurseForge has no game version $gv (interface $iface)" >&2
    exit 1
fi
echo "game version $gv (interface $iface): ids $ids" >&2
# Show which flavor each match belongs to, so the log proves it is Forever.
types=$(curl -sSf -H "X-Api-Token: $CF_API_KEY" https://wow.curseforge.com/api/game/version-types || echo '[]')
printf '%s' "${versions%$'\n'*}" | jq -r --arg n "$gv" --argjson t "$types" \
    '.[] | select(.name == $n) | .gameVersionTypeID as $tid
     | "  id \(.id): \(.name), flavor: \(([$t[] | select(.id == $tid) | .name] | first) // $tid)"' >&2
echo "$ids"
