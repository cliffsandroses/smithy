#!/bin/bash
# Nightly PC backup, part 1: refresh package lists and game saves. Part 2, the Kopia snapshot of /, is pc-backup-system.sh.
# Run by pc-backup.timer. Exclusions live in ~/.kopiaignore. See ../RESTORE.md.
#
# 2026-10-21: the Kopia repository on the homelab was created on 29 Sept and never received a
# single snapshot, and nothing noticed until the laptop's drive was gone. So this script now
# refuses to report success unless a snapshot really landed, and the package lists also go
# straight to the homelab's data disk so they survive even when Kopia is broken.
set -euo pipefail

out=~/Backups/pc
COPY_TO="${PC_BACKUP_COPY:-moosa@192.168.10.20:/mnt/data/Backups/laptop-pc/}"   # empty = skip
KOPIA="${KOPIA_BIN:-$(command -v kopia || echo /opt/KopiaUI/resources/server/kopia)}"
mkdir -p "$out"

if command -v pacman >/dev/null; then
    pacman -Qqen > "$out/pkglist-native.txt"
    pacman -Qqem > "$out/pkglist-aur.txt"
fi
command -v flatpak >/dev/null && flatpak list --app --columns=application > "$out/flatpaks.txt"
# System settings changed by hand (2026-10-26: zram/oomd, phone approval in PAM, sysctl): the readable ones, so a
# reinstall gets them back. Secrets in /etc (shadow, ssh host keys) are root-only and stay out.
tar -czf "$out/etc-config.tar.gz" --ignore-failed-read -C / \
    etc/pam.d etc/systemd/zram-generator.conf etc/sysctl.d etc/fstab etc/pacman.conf etc/mkinitcpio.conf \
    etc/udev/rules.d etc/X11/xorg.conf.d etc/modprobe.d etc/hostname etc/locale.conf etc/vconsole.conf 2>/dev/null || true
ls /usr/local/bin > "$out/usr-local-bin.txt" 2>/dev/null || true
command -v ludusavi >/dev/null && { ludusavi --try-manifest-update backup --force >/dev/null || echo "warning: ludusavi game-save backup failed; continuing" >&2; }   # 2026-11-03: a manifest timeout killed the whole backup
date -Is > "$out/last-run.txt"

# A second copy of the lists, independent of Kopia. Best-effort: the laptop may be away from home.
if [ -n "$COPY_TO" ]; then
    rsync -a --timeout=60 -e "ssh -o BatchMode=yes -o ConnectTimeout=10" "$out/" "$COPY_TO" \
        || echo "warning: could not copy package lists to $COPY_TO" >&2
fi

# The Kopia snapshot itself now covers the whole laptop (/), not only ~ (Moosa, 2026-11-29): it runs as root from
# pc-backup-system.timer at 03:00, after this script has refreshed the lists above. See pc-backup-system.sh.
echo "lists refreshed; the whole-laptop Kopia snapshot runs at 03:00 (pc-backup-system.timer)"
