#!/usr/bin/env bash
# ============================================================
#  YAQUT OS — بناء ISO كاملة (يحتاج sudo)
#  المصدر: filesystem.squashfs من فلاشة USB + حزم YAQUT
#  المخرج: dist/iso/yaqut-<version>-amd64.iso
#
#  الاستخدام:
#    sudo bash yaqut/scripts/build-iso.sh
# ============================================================
set -euo pipefail

if [ "${EUID:-$(id -u)}" -ne 0 ]; then
  echo "هذا السكربت يحتاج sudo. شغّله كالتالي:" >&2
  echo "  sudo bash yaqut/scripts/build-iso.sh" >&2
  exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/config.env"

USB="${SOURCE_USB:-/media/blal/USBFLASH}"
WORK="$ROOT/build/iso"
CHROOT="$WORK/chroot"
ISO_TREE="$WORK/iso-tree"
OUT="$ROOT/dist/iso"
STAMP="$(date +%Y%m%d-%H%M)"
ISO_OUT="$OUT/${NAME,,}-${VERSION}-${ARCH}-${STAMP}.iso"

log() { printf '\n\033[1;33m[iso]\033[0m %s\n' "$*"; }
die() { printf '\n\033[1;31m[iso] ERROR:\033[0m %s\n' "$*" >&2; exit 1; }

need() { command -v "$1" >/dev/null 2>&1 || die "الأداة المطلوبة غير موجودة: $1"; }
for t in unsquashfs mksquashfs xorriso rsync; do need "$t"; done

[ -f "$USB/casper/filesystem.squashfs" ] || die "لم أجد المصدر: $USB/casper/filesystem.squashfs"
[ -d "$ROOT/dist/packages" ] || die "لم أجد حزم dist/packages — شغّل scripts/build-debs.sh أولاً"
ls "$ROOT"/dist/packages/yaqut-*.deb >/dev/null 2>&1 || die "لا توجد حزم yaqut في dist/packages"

log "المصدر: $USB"
log "المخرج: $ISO_OUT"
log "مساحة العمل: $WORK"

mkdir -p "$WORK" "$OUT"

# ---------- 1) نسخ شجرة الـISO (بدون squashfs) ----------
log "1/8 نسخ شجرة ISO من الفلاشة"
rm -rf "$ISO_TREE"
mkdir -p "$ISO_TREE"
rsync -a --info=progress2 \
  --exclude='casper/filesystem.squashfs' \
  "$USB"/ "$ISO_TREE"/
mkdir -p "$ISO_TREE/casper" "$ISO_TREE/boot/grub"

# ---------- 2) تفريغ squashfs ----------
log "2/8 تفريغ filesystem.squashfs (قد يستغرق دقائق)"
rm -rf "$CHROOT"
unsquashfs -d "$CHROOT" "$USB/casper/filesystem.squashfs"

# ---------- 3) إعداد chroot ----------
log "3/8 تهيئة chroot"
# نسخ الحزم والسكربت
mkdir -p "$CHROOT/tmp/yaqut-debs"
cp "$ROOT"/dist/packages/yaqut-*.deb "$CHROOT/tmp/yaqut-debs/"
cp "$ROOT/scripts/chroot-setup.sh" "$CHROOT/tmp/chroot-setup.sh"
chmod +x "$CHROOT/tmp/chroot-setup.sh"

# DNS
cp /etc/resolv.conf "$CHROOT/etc/resolv.conf" 2>/dev/null || true

mountpoint_q() { mountpoint -q "$1" 2>/dev/null; }
cleanup_mounts() {
  for m in "$CHROOT/run" "$CHROOT/sys" "$CHROOT/dev/pts" "$CHROOT/dev" "$CHROOT/proc"; do
    if mountpoint_q "$m"; then umount -lf "$m" || true; fi
  done
}
trap cleanup_mounts EXIT

mount --bind /dev "$CHROOT/dev"
mount --bind /dev/pts "$CHROOT/dev/pts"
mount -t proc proc "$CHROOT/proc"
mount -t sysfs sys "$CHROOT/sys"
mount --bind /run "$CHROOT/run"

# ---------- 4) تشغيل الإعداد داخل chroot ----------
log "4/8 تشغيل إعداد YAQUT OS داخل chroot"
chroot "$CHROOT" /bin/bash /tmp/chroot-setup.sh

# ---------- 5) تنظيف داخل chroot قبل الإغلاق ----------
log "5/8 تنظيف chroot"
rm -f "$CHROOT/tmp/chroot-setup.sh"
rm -rf "$CHROOT/tmp/yaqut-debs"
rm -f "$CHROOT/etc/resolv.conf"
# إعادة resolv.conf كرمز (سيُنشئه النظام)
ln -sf /run/systemd/resolve/stub-resolv.conf "$CHROOT/etc/resolv.conf" 2>/dev/null || true

cleanup_mounts
trap - EXIT

# ---------- 6) تحديث manifest والحجم ----------
log "6/8 تحديث manifest والحجم"
chroot "$CHROOT" dpkg-query -W --showformat='${Package} ${Version}\n' > "$ISO_TREE/casper/filesystem.manifest" 2>/dev/null || \
  cp "$USB/casper/filesystem.manifest" "$ISO_TREE/casper/filesystem.manifest"
# manifest-remove: أبقِ نفس الأصلي إن وجد
if [ -f "$USB/casper/filesystem.manifest-remove" ]; then
  cp "$USB/casper/filesystem.manifest-remove" "$ISO_TREE/casper/filesystem.manifest-remove"
fi
printf '%s\n' "$(du -sx --block-size=1 "$CHROOT" | cut -f1)" > "$ISO_TREE/casper/filesystem.size"

# ---------- 7) نسخ kernel/initrd وثيم GRUB ----------
log "7/8 نسخ kernel/initrd وثيم GRUB"
VMLINUZ="$(ls -1 "$CHROOT/boot/vmlinuz-"* 2>/dev/null | sort -V | tail -1 || true)"
INITRD="$(ls -1 "$CHROOT/boot/initrd.img-"* 2>/dev/null | sort -V | tail -1 || true)"
if [ -n "$VMLINUZ" ] && [ -n "$INITRD" ]; then
  cp "$VMLINUZ" "$ISO_TREE/casper/vmlinuz"
  cp "$INITRD"  "$ISO_TREE/casper/initrd"
  log "kernel: $(basename "$VMLINUZ")"
else
  log "تحذير: لم أجد kernel/initrd في chroot، سأبقي الملفات الأصلية"
fi

# GRUB theme (نسخ ثيمنا فوق iso-tree)
mkdir -p "$ISO_TREE/boot/grub/themes/yaqut"
cp -a "$ROOT/design/grub/theme/." "$ISO_TREE/boot/grub/themes/yaqut/"
cat > "$ISO_TREE/boot/grub/grub.cfg" <<'GRUB'
function load_video {
	if [ x$feature_all_video_module = xy ]
	then
		insmod all_video
	else
		insmod video_bochs
		insmod video_cirrus
		if test "${grub_platform}" == "efi"
		then
			insmod efi_gop
			insmod efi_uga
		elif test "${grub_platform}" == "pc"
		then
			insmod vbe
			insmod vga
		fi
	fi
}

if loadfont /boot/grub/themes/yaqut/fonts/noto-sans-22.pf2
then
	loadfont /boot/grub/themes/yaqut/fonts/noto-sans-16.pf2
	set gfxmode=auto
	export gfxmode
	load_video
	insmod gfxterm
	terminal_output gfxterm
	insmod gfxmenu
	insmod png
	set theme=/boot/grub/themes/yaqut/theme.txt
	export theme
fi

set color_normal=white/black
set color_highlight=black/light-gray
set timeout=10
set timeout_style=menu

menuentry "Try or install YAQUT OS" --class yaqut {
	set gfxpayload=keep
	linux	/casper/vmlinuz maybe-ubiquity quiet splash ---
	initrd	/casper/initrd
}
menuentry "Try or install YAQUT OS (safe graphics)" --class display {
	set gfxpayload=keep
	linux	/casper/vmlinuz maybe-ubiquity quiet splash nomodeset ---
	initrd	/casper/initrd
}
if [ "$grub_platform" = "efi" ]; then
menuentry 'UEFI Firmware Settings' --class settings {
	fwsetup
}
fi
menuentry "Power Off" --class poweroff {
	halt
}
GRUB

# لو كان هناك isolinux (BIOS legacy) حدّث branding بسيط
if [ -f "$ISO_TREE/isolinux/isolinux.cfg" ] || [ -f "$ISO_TREE/isolinux/txt.cfg" ]; then
  for cfg in "$ISO_TREE"/isolinux/*.cfg "$ISO_TREE"/isolinux/*.txt; do
    [ -f "$cfg" ] || continue
    sed -i 's/Zorin OS/YAQUT OS/g; s/Zorin/YAQUT OS/g' "$cfg" 2>/dev/null || true
  done
fi

# تحديث معلومات القرص
printf '%s\n' "YAQUT OS ${VERSION} \"${VERSION_NAME}\" - ${ARCH} ($(date +%Y%m%d))" > "$ISO_TREE/.disk/info" 2>/dev/null || true
echo "https://yaqut-os.org" > "$ISO_TREE/.disk/release_notes_url" 2>/dev/null || true

# ---------- 8) إعادة بناء squashfs و ISO ----------
log "8/8 بناء squashfs (الأطول) ثم ISO"
rm -f "$ISO_TREE/casper/filesystem.squashfs"
mksquashfs "$CHROOT" "$ISO_TREE/casper/filesystem.squashfs" \
  -noappend -comp xz -b 1M -Xbcj x86 -e boot

# checksum (اختياري لكنه مفيد)
( cd "$ISO_TREE" && find . -type f -not -path './md5sum.txt' -print0 | sort -z | xargs -0 md5sum > md5sum.txt ) || true

# بناء ISO هجين BIOS+UEFI
# نستخدم ملفات efi.img/grub الموجودة في شجرة الفلاشة إن وُجدت
ISO_NAME_OUT="$(basename "$ISO_OUT")"
XORRISO_ARGS=(
  -as mkisofs
  -iso-level 3
  -full-iso9660-filenames
  -volid "${ISO_LABEL:-YAQUT_OS}"
  -appid "YAQUT OS"
  -publisher "YAQUT OS"
  -preparer "build-iso.sh"
  -output "$ISO_OUT"
)

# BIOS boot (isolinux)
if [ -f "$ISO_TREE/isolinux/isolinux.bin" ]; then
  XORRISO_ARGS+=( -eltorito-boot isolinux/isolinux.bin
    -eltorito-catalog isolinux/boot.cat
    -no-emul-boot -boot-load-size 4 -boot-info-table )
fi

# UEFI boot
if [ -f "$ISO_TREE/boot/grub/efi.img" ]; then
  XORRISO_ARGS+=( -eltorito-alt-boot
    -e boot/grub/efi.img
    -no-emul-boot -isohybrid-gpt-basdat )
elif [ -f "$ISO_TREE/efi/boot/bootx64.efi" ]; then
  # إنشاء صورة efi صغيرة إن لم توجد
  EFI_IMG="$WORK/efi.img"
  dd if=/dev/zero of="$EFI_IMG" bs=1M count=10 status=none
  mkfs.vfat "$EFI_IMG" >/dev/null
  mmd -i "$EFI_IMG" ::/EFI ::/EFI/boot
  mcopy -i "$EFI_IMG" "$ISO_TREE/efi/boot/bootx64.efi" ::/EFI/boot/
  if [ -f "$ISO_TREE/efi/boot/grubx64.efi" ]; then
    mcopy -i "$EFI_IMG" "$ISO_TREE/efi/boot/grubx64.efi" ::/EFI/boot/
  fi
  cp "$EFI_IMG" "$ISO_TREE/boot/grub/efi.img"
  XORRISO_ARGS+=( -eltorito-alt-boot -e boot/grub/efi.img -no-emul-boot -isohybrid-gpt-basdat )
fi

# hybrid MBR for legacy USB boot when isohdpfx exists
if [ -f "$ISO_TREE/isolinux/isohdpfx.bin" ]; then
  XORRISO_ARGS+=( -isohybrid-mbr "$ISO_TREE/isolinux/isohdpfx.bin" )
fi

XORRISO_ARGS+=( "$ISO_TREE" )
xorriso "${XORRISO_ARGS[@]}"

log "تم بناء ISO:"
ls -lh "$ISO_OUT"
sha256sum "$ISO_OUT" | tee "$ISO_OUT.sha256"
echo
echo "الملف جاهز: $ISO_OUT"
