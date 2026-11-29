#!/bin/bash
# Whole-laptop backup (Moosa, 2026-11-29: "I don't want just my home folder but any and all things done on the laptop
# to be backed up"). Runs as root from pc-backup-system.timer, after pc-backup.sh (user) has refreshed package lists
# and game saves. One Kopia snapshot of / to the homelab repo (/mnt/data/kopia-laptop), zstd, 3 latest / 3 daily.
# Skips only what is rebuilt on its own: /proc /sys /dev /run /tmp, caches, swap, Docker images, the homelab's
# copies in ~/homelab-offsite, plus everything in ~/.kopiaignore. See RESTORE.md.
set -euo pipefail
K=/home/moosa/.local/bin/kopia
export KOPIA_CONFIG_PATH=/root/.config/kopia/repository.config KOPIA_CACHE_DIRECTORY=/var/cache/kopia
fail() { echo "$1" >&2; runuser -u moosa -- env XDG_RUNTIME_DIR=/run/user/1000 /home/moosa/.local/bin/notify "Laptop full backup FAILED" "$1" high backup >/dev/null 2>&1 || true; exit 1; }
"$K" repository status >/dev/null 2>&1 || fail "Kopia (root) is not connected to the homelab repository"
"$K" snapshot create / || fail "kopia snapshot create / failed"
newest=$("$K" snapshot list / --json | python3 -c 'import json,sys; s=json.load(sys.stdin); print(max(x["startTime"] for x in s) if s else "")')
[ -n "$newest" ] || fail "no snapshot of / exists"
age=$(( $(date +%s) - $(date -d "$newest" +%s) ))
[ "$age" -lt 7200 ] || fail "newest snapshot of / is $((age/3600)) h old"
echo "Kopia snapshot of / taken at $newest"
runuser -u moosa -- env XDG_RUNTIME_DIR=/run/user/1000 /home/moosa/.local/bin/notify "Laptop full backup OK" "snapshot of / at $newest" low backup >/dev/null 2>&1 || true
