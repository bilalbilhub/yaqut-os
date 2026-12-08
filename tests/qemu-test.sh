#!/usr/bin/env bash
# ============================================================
#  Yaqut OS — اختبار تثبيت الحزم في QEMU (Ubuntu 24.04 cloud image)
#  لا يلمس نظامك: قرص overlay داخل build/qemu-test فقط.
#
#  الاستخدام:
#     yaqut/tests/qemu-test.sh            # تثبيت + تحقق + لقطات إقلاع
#     GRAB_FRAMES=0 yaqut/tests/qemu-test.sh   # بدون إعادة تشغيل/لقطات
# ============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$ROOT/build/qemu-test"
CACHE="${QEMU_CACHE:-/tmp/opencode/qemu}"
BASE="$CACHE/noble-server-cloudimg-amd64.img"
BASE_URL="https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
DEBS="$ROOT/dist/packages"
SSH_PORT="${SSH_PORT:-2222}"
GRAB_FRAMES="${GRAB_FRAMES:-1}"
QEMU_MEM="${QEMU_MEM:-5120}"
QEMU_CPUS="${QEMU_CPUS:-4}"
WATCH="${WATCH:-0}"
SKIP_INSTALL="${SKIP_INSTALL:-0}"

DISK="$WORK/disk.qcow2"
SEED="$WORK/seed.iso"
KEY="$WORK/id_ed25519"
CONSOLE="$WORK/console.log"
PIDF="$WORK/qemu.pid"
MON="$WORK/mon.sock"

log() { printf '\033[1;33m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

SSH=(ssh -p "$SSH_PORT" -i "$KEY"
     -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
     -o LogLevel=ERROR -o BatchMode=yes -o ConnectTimeout=6)
SCP=(scp -P "$SSH_PORT" -i "$KEY"
     -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR)

cleanup() {
  if [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null; then
    kill "$(cat "$PIDF")" 2>/dev/null || true
  fi
}
trap cleanup EXIT

mkdir -p "$WORK" "$CACHE"

# ---------- 1) الصورة ----------
if [ ! -f "$BASE" ]; then
  log "downloading Ubuntu 24.04 cloud image (~600 MB)"
  curl -fL --retry 3 -C - -o "$BASE" "$BASE_URL"
fi
log "base image: $(du -h "$BASE" | cut -f1)"

# ---------- 2) المفتاح + cloud-init ----------
if [ ! -f "$KEY" ]; then
  ssh-keygen -q -t ed25519 -N '' -C yaqut-test -f "$KEY"
fi
PUB="$(cat "$KEY.pub")"

cat > "$WORK/user-data" <<EOF
#cloud-config
users:
  - name: yaqut
    groups: [sudo]
    sudo: "ALL=(ALL) NOPASSWD:ALL"
    shell: /bin/bash
    plain_text_passwd: yaqut
    lock_passwd: false
    ssh_authorized_keys:
      - $PUB
ssh_pwauth: true
package_update: false
package_upgrade: false
growpart:
  mode: auto
  devices: ['/']
resize_rootfs: true
runcmd:
  - [ sh, -c, "touch /var/lib/cloud/instance/yaqut-ready" ]
EOF

cat > "$WORK/meta-data" <<EOF
instance-id: yaqut-test-001
local-hostname: yaqut-test
EOF

rm -f "$SEED"
genisoimage -quiet -output "$SEED" -volid cidata -joliet -rock \
  "$WORK/user-data" "$WORK/meta-data" >/dev/null

# ---------- 3) قرص overlay ----------
if [ "$SKIP_INSTALL" = 1 ] && [ -f "$DISK" ]; then
  log "SKIP_INSTALL=1 — إعادة استخدام القرص الموجود (الحزم مثبّتة مسبقاً)"
else
  rm -f "$DISK"
  qemu-img create -q -f qcow2 -F qcow2 -b "$BASE" "$DISK" 20G
fi

# ---------- 4) تشغيل ----------
rm -f "$CONSOLE" "$MON" "$PIDF"
log "booting VM (KVM, ${QEMU_CPUS} vCPU, $((QEMU_MEM/1024)) GiB)"
if [ "$WATCH" = 1 ]; then
  log "WATCH=1 — نافذة QEMU على الشاشة، وVNC على 127.0.0.1:1"
  DISPLAY_ARGS=(-display gtk,gl=off,show-cursor=on,window-close=off -vnc 127.0.0.1:1)
else
  DISPLAY_ARGS=(-display none -daemonize)
fi
qemu-system-x86_64 \
  -name yaqut-test \
  -machine q35,accel=kvm \
  -cpu host -smp "$QEMU_CPUS" -m "$QEMU_MEM" \
  -drive file="$DISK",if=virtio,cache=writeback,discard=unmap \
  -drive file="$SEED",media=cdrom,readonly=on \
  -netdev user,id=n0,hostfwd=tcp:127.0.0.1:${SSH_PORT}-:22 \
  -device virtio-net-pci,netdev=n0 \
  -vga std \
  -monitor "unix:$MON,server=on,wait=off" \
  -serial "file:$CONSOLE" \
  "${DISPLAY_ARGS[@]}" -pidfile "$PIDF" &
QEMU_PID=$!
echo "$QEMU_PID" > "$PIDF"

if [ "$WATCH" = 1 ]; then
  sleep 1
  if ! kill -0 "$QEMU_PID" 2>/dev/null; then
    tail -20 "$CONSOLE" 2>/dev/null || true
    die "QEMU exited immediately (display?)"
  fi
fi

log "waiting for SSH"
ok=0
for _ in $(seq 1 150); do
  if ! kill -0 "$QEMU_PID" 2>/dev/null; then
    tail -30 "$CONSOLE" 2>/dev/null || true
    die "QEMU توقف أثناء انتظار SSH (هل أُغلقت النافذة؟)"
  fi
  if "${SSH[@]}" yaqut@127.0.0.1 true 2>/dev/null; then ok=1; break; fi
  sleep 2
done
[ "$ok" = 1 ] || { tail -30 "$CONSOLE"; die "SSH did not come up"; }
log "SSH up"

# كلمة مرور الكونسول: cloud-init يعطّلها افتراضياً، فنضبطها في كل تشغيل
"${SSH[@]}" yaqut@127.0.0.1 \
  'echo "yaqut:yaqut" | sudo chpasswd && sudo usermod -U yaqut 2>/dev/null; sudo passwd -S yaqut' \
  >/dev/null 2>&1 || true

# ---------- 5) نسخ الحزم ----------
"${SCP[@]}" "$ROOT/tests/verify-in-vm.sh" yaqut@127.0.0.1:/tmp/verify-in-vm.sh

if [ "$SKIP_INSTALL" != 1 ]; then
  log "copying packages"
  "${SSH[@]}" yaqut@127.0.0.1 'rm -rf /tmp/yaqut-debs && mkdir -p /tmp/yaqut-debs'
  "${SCP[@]}" "$DEBS"/*.deb yaqut@127.0.0.1:/tmp/yaqut-debs/

  # ---------- 6) التثبيت ----------
  log "apt-get update + install"
  "${SSH[@]}" yaqut@127.0.0.1 'sudo apt-get update -qq -o Acquire::Retries=3' || true
  if ! "${SSH[@]}" yaqut@127.0.0.1 \
      'sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends /tmp/yaqut-debs/*.deb' ; then
    log "apt local install failed, falling back to dpkg + apt -f"
    "${SSH[@]}" yaqut@127.0.0.1 'sudo dpkg -i /tmp/yaqut-debs/*.deb || true'
    "${SSH[@]}" yaqut@127.0.0.1 \
      'sudo DEBIAN_FRONTEND=noninteractive apt-get -f install -y -qq --no-install-recommends'
  fi
else
  log "SKIP_INSTALL=1 — تخطي نسخ وتثبيت الحزم"
fi

log "installing test helpers (xvfb)"
"${SSH[@]}" yaqut@127.0.0.1 'sudo dpkg --configure -a >/dev/null 2>&1 || true'
"${SSH[@]}" yaqut@127.0.0.1 \
  'sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends xvfb xauth' || true

# ---------- 7) التحقق ----------
log "running verification"
mkdir -p "$ROOT/dist/qemu"
"${SSH[@]}" yaqut@127.0.0.1 'sudo bash /tmp/verify-in-vm.sh' | tee "$ROOT/dist/qemu/verify-report.txt"

# ---------- 8) لقطات الإقلاع (GRUB + Plymouth) ----------
if [ "$GRAB_FRAMES" = 1 ]; then
  log "configuring graphical GRUB for screenshots"
  "${SSH[@]}" yaqut@127.0.0.1 'sudo sh -s' <<'EOF'
set -e
rm -f /etc/default/grub.d/*cloudimg*.cfg /etc/default/grub.d/*.cfg 2>/dev/null || true
cat > /etc/default/grub <<'G'
GRUB_DEFAULT=0
GRUB_TIMEOUT=14
GRUB_TIMEOUT_STYLE=menu
GRUB_RECORDFAIL_TIMEOUT=14
GRUB_DISTRIBUTOR="Yaqut OS"
GRUB_CMDLINE_LINUX_DEFAULT="console=tty1 quiet splash"
GRUB_CMDLINE_LINUX=""
GRUB_TERMINAL=gfxterm
GRUB_GFXMODE=1024x768
GRUB_GFXPAYLOAD_LINUX=keep
GRUB_DISABLE_OS_PROBER=true
G
update-grub >/dev/null 2>&1 || true
update-initramfs -u >/dev/null 2>&1 || true
EOF

  FRAMES="/tmp/opencode/qemu/frames"
  rm -rf "$FRAMES"; mkdir -p "$FRAMES"
  log "rebooting and capturing frames"
  "${SSH[@]}" yaqut@127.0.0.1 'sudo systemctl reboot' >/dev/null 2>&1 || true
  sleep 1
  python3 - "$MON" "$FRAMES" <<'PY'
import socket, sys, time, os
mon, outdir = sys.argv[1], sys.argv[2]
frames, delay = 70, 0.65
for i in range(frames):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        s.connect(mon); s.settimeout(1.0)
        path = os.path.join(outdir, "frame-%03d.ppm" % i)
        s.sendall(("screendump %s\n" % path).encode())
        time.sleep(0.12)
        try: s.recv(8192)
        except Exception: pass
    finally:
        s.close()
    time.sleep(delay)
PY

  log "analysing frames"
  python3 - "$FRAMES" "$ROOT/dist/qemu" <<'PY'
import sys, os, glob, cairo
frames, outdir = sys.argv[1], sys.argv[2]
os.makedirs(outdir, exist_ok=True)

def read_ppm(path):
    with open(path, "rb") as f:
        data = f.read()
    if not data.startswith(b"P6"):
        return None
    # strip comments
    i = 2; fields = []
    while len(fields) < 3:
        while i < len(data) and data[i:i+1].isspace(): i += 1
        if data[i:i+1] == b"#":
            while i < len(data) and data[i:i+1] != b"\n": i += 1
            continue
        j = i
        while j < len(data) and not data[j:j+1].isspace(): j += 1
        fields.append(int(data[i:j])); i = j
    while i < len(data) and data[i:i+1].isspace(): i += 1
    w, h, mx = fields
    pix = data[i:i + w*h*3]
    if len(pix) < w*h*3:
        return None
    return w, h, pix

def stats(path):
    r = read_ppm(path)
    if not r: return None
    w, h, pix = r
    gold = ruby = dark = tot = 0
    step = max(1, (w*h)//40000)
    for idx in range(0, w*h, step):
        rr, gg, bb = pix[idx*3], pix[idx*3+1], pix[idx*3+2]
        tot += 1
        if rr > 175 and gg > 135 and bb < 150: gold += 1
        if rr > 90 and gg < 75 and bb < 85: ruby += 1
        if rr + gg + bb < 120: dark += 1
    return dict(path=path, w=w, h=h, gold=gold/tot, ruby=ruby/tot, dark=dark/tot, pix=pix)

best = []
for p in sorted(glob.glob(os.path.join(frames, "*.ppm"))):
    st = stats(p)
    if st: best.append(st)

def save(st, name):
    w, h, pix = st["w"], st["h"], st["pix"]
    buf = bytearray(w*h*4)
    for i in range(w*h):
        buf[i*4+0] = pix[i*3+2]  # B
        buf[i*4+1] = pix[i*3+1]  # G
        buf[i*4+2] = pix[i*3+0]  # R
        buf[i*4+3] = 0xFF
    surf = cairo.ImageSurface.create_for_data(buf, cairo.FORMAT_RGB24, w, h, w*4)
    surf.write_to_png(os.path.join(outdir, name))
    print("saved", name, w, "x", h, "gold=%.2f%% ruby=%.2f%%" % (st["gold"]*100, st["ruby"]*100))

grub = max(best, key=lambda s: s["gold"] + s["ruby"]*0.3) if best else None
ply  = max(best, key=lambda s: s["ruby"]*1.0 + s["gold"]*0.6) if best else None
if grub and grub["gold"] > 0.0005:
    save(grub, "grub-menu.png")
if ply and ply["ruby"] > 0.0003:
    save(ply, "plymouth-boot.png")
if best:
    save(best[len(best)//2], "frame-mid.png")
    print("frames:", len(best))
PY

  log "waiting for VM to come back"
  ok=0
  for _ in $(seq 1 120); do
    if "${SSH[@]}" yaqut@127.0.0.1 true 2>/dev/null; then ok=1; break; fi
    sleep 2
  done
  [ "$ok" = 1 ] || log "VM did not return (screenshots kept)"
  if [ "$ok" = 1 ]; then
    "${SSH[@]}" yaqut@127.0.0.1 'sudo poweroff' >/dev/null 2>&1 || true
  fi
else
  "${SSH[@]}" yaqut@127.0.0.1 'sudo poweroff' >/dev/null 2>&1 || true
fi

sleep 2
log "done"
printf '\nreport: %s\nscreens: %s\n' \
  "$ROOT/dist/qemu/verify-report.txt" "$ROOT/dist/qemu"
ls -lh "$ROOT/dist/qemu" 2>/dev/null || true
