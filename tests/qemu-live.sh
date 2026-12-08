#!/usr/bin/env bash
# ============================================================
#  Yaqut OS — تشغيل القرص المثبَّت للاستخدام اليدوي (بدون اختبار)
#  يفتح نافذة QEMU ويتركها تعمل حتى تُغلقه بـ Ctrl+C
#  المستخدم: yaqut   كلمة المرور: yaqut
#  VNC احتياطي: 127.0.0.1:5901
# ============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$ROOT/build/qemu-test"
DISK="$WORK/disk.qcow2"
SEED="$WORK/seed.iso"
KEY="$WORK/id_ed25519"
CONSOLE="$WORK/console-live.log"
PIDF="$WORK/qemu-live.pid"
MON="$WORK/mon-live.sock"
SSH_PORT="${SSH_PORT:-2222}"

log() { printf '\033[1;33m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

[ -f "$DISK" ] || die "لا يوجد قرص مثبَّت: $DISK — شغّل tests/qemu-test.sh أولاً"
[ -f "$SEED" ] || die "لا يوجد seed.iso — شغّل tests/qemu-test.sh أولاً"

SSH=(ssh -p "$SSH_PORT" -i "$KEY"
     -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
     -o LogLevel=ERROR -o BatchMode=yes -o ConnectTimeout=6)

cleanup() {
  if [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null; then
    log "إيقاف QEMU"
    kill "$(cat "$PIDF")" 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

if [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null; then
  die "الجهاز يعمل بالفعل (PID $(cat "$PIDF"))"
fi

rm -f "$CONSOLE" "$MON" "$PIDF"
log "تشغيل القرص الموجود (KVM, 4 vCPU, 5 GiB)"
qemu-system-x86_64 \
  -name yaqut-live \
  -machine q35,accel=kvm \
  -cpu host -smp 4 -m 5120 \
  -drive file="$DISK",if=virtio,cache=writeback,discard=unmap \
  -drive file="$SEED",media=cdrom,readonly=on \
  -netdev user,id=n0,hostfwd=tcp:127.0.0.1:${SSH_PORT}-:22 \
  -device virtio-net-pci,netdev=n0 \
  -vga std \
  -monitor "unix:$MON,server=on,wait=off" \
  -serial "file:$CONSOLE" \
  -display gtk,gl=off,show-cursor=on,window-close=off \
  -vnc 127.0.0.1:1 \
  -pidfile "$PIDF" &
QEMU_PID=$!

log "انتظار SSH"
ok=0
for _ in $(seq 1 120); do
  kill -0 "$QEMU_PID" 2>/dev/null || die "توقف QEMU — راجع $CONSOLE"
  if "${SSH[@]}" yaqut@127.0.0.1 true 2>/dev/null; then ok=1; break; fi
  sleep 2
done
if [ "$ok" = 1 ]; then
  "${SSH[@]}" yaqut@127.0.0.1 \
    'echo "yaqut:yaqut" | sudo chpasswd; sudo usermod -U yaqut 2>/dev/null; sudo passwd -S yaqut' \
    2>/dev/null | sed 's/^/    passwd: /' || true
else
  log "SSH لم يستجب بعد (قد يكون الإقلاع بطيئاً) — النافذة مفتوحة على أي حال"
fi

printf '\n  الدخول من نافذة QEMU:\n'
printf '    المستخدم:  yaqut\n'
printf '    كلمة السر: yaqut\n'
printf '  VNC: remmina -c vnc://127.0.0.1:5901\n'
printf '  للإيقاف: Ctrl+C في هذه الطرفية\n\n'

wait "$QEMU_PID"
