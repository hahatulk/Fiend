set -euo pipefail
umask 077

keys=$(mktemp -d)
trap 'rm -rf "$keys"' EXIT
printf '%s\n' "$DEPLOY_SSH_KEY" | tr -d '\r' > "$keys/id"

ssh -T -F /dev/null -i "$keys/id" -o BatchMode=yes -o IdentitiesOnly=yes \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o GlobalKnownHostsFile=/dev/null -- "$DEPLOY_TARGET" '
    set -eu
    umask 077
    mkdir -p "$HOME/fiend"
    cd "$HOME/fiend"
    next=$(mktemp .compose.XXXXXXXX)
    trap '\''rm -f "$next"'\'' EXIT
    cat > "$next"
    docker compose -p fiend -f "$next" pull --policy always
    mv -f "$next" compose.yaml
    docker compose -p fiend -f compose.yaml up -d --force-recreate --no-build --pull never node panel
' < target/server/compose.yaml
