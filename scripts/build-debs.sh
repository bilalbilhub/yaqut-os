#!/usr/bin/env bash
# ============================================================
#  Yaqut OS — بناء حزم الهوية (.deb) ومستودع محلي
#  لا يحتاج sudo. المخرجات: yaqut/dist/
# ============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/config.env"

DEB_VERSION="${VERSION}.0-1yaqut1"
MAINTAINER="Yaqut OS <maintainer@yaqut-os.org>"
HOMEPAGE="https://github.com/${REPO_OWNER:-yaqut}/yaqut-linux"

BUILD="$ROOT/build/debs"
DIST="$ROOT/dist"
OUT="$DIST/packages"
REPO="$DIST/repo"
SUITE="stable"

rm -rf "$BUILD" "$OUT" "$REPO"
mkdir -p "$BUILD" "$OUT" \
         "$REPO/pool/main/y" \
         "$REPO/dists/$SUITE/main/binary-amd64"

log()  { printf '\033[1;33m==>\033[0m %s\n' "$*"; }
ok()   { printf '    \033[1;32m✓\033[0m %s\n' "$*"; }

# ---------- أدوات التجهيز ----------
PKG=""; DIR=""; DEPENDS=""; DESC=""; SECTION="misc"; RECOMMENDS=""; CONFFILES=""

pkg_begin() {
  PKG="$1"
  DIR="$BUILD/$PKG"
  DEPENDS=""; DESC=""; SECTION="misc"; RECOMMENDS=""; CONFFILES=""
  rm -rf "$DIR"
  mkdir -p "$DIR/DEBIAN" "$DIR/usr/share/doc/$PKG"
}

pkg_meta() {
  DEPENDS="$1"; DESC="$2"; SECTION="${3:-misc}"; RECOMMENDS="${4:-}"
}

put() { # put <mode> <path>  (content from stdin)
  local mode="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  cat > "$dest"
  chmod "$mode" "$dest"
}

add_conffile() { CONFFILES="${CONFFILES}${1}"$'\n'; }

pkg_end() {
  local size
  size=$(du -sk --exclude=DEBIAN "$DIR" | cut -f1)
  python3 - "$DIR" <<'PY'
import sys, os, hashlib
root = sys.argv[1]
rows = []
for dp, dns, fns in os.walk(root):
    dns[:] = [d for d in dns if d != "DEBIAN"]
    for f in fns:
        p = os.path.join(dp, f)
        rel = os.path.relpath(p, root)
        with open(p, "rb") as fh:
            rows.append((rel, hashlib.md5(fh.read()).hexdigest()))
with open(os.path.join(root, "DEBIAN", "md5sums"), "w", encoding="utf-8") as fh:
    for rel, h in sorted(rows):
        fh.write(f"{h}  {rel}\n")
PY
  {
    echo "Package: $PKG"
    echo "Version: $DEB_VERSION"
    echo "Architecture: all"
    echo "Maintainer: $MAINTAINER"
    echo "Section: $SECTION"
    echo "Priority: optional"
    if [ -n "$DEPENDS" ];    then echo "Depends: $DEPENDS"; fi
    if [ -n "$RECOMMENDS" ]; then echo "Recommends: $RECOMMENDS"; fi
    echo "Installed-Size: $size"
    echo "Homepage: $HOMEPAGE"
    printf 'Description: %s\n' "$DESC"
  } > "$DIR/DEBIAN/control"

  if [ -n "$CONFFILES" ]; then
    printf '%s' "$CONFFILES" > "$DIR/DEBIAN/conffiles"
  fi

  chmod 0755 "$DIR/DEBIAN"
  chmod 0644 "$DIR/DEBIAN/control" "$DIR/DEBIAN/md5sums"
  if [ -f "$DIR/DEBIAN/conffiles" ]; then
    chmod 0644 "$DIR/DEBIAN/conffiles"
  fi

  for s in preinst postinst prerm postrm; do
    if [ -f "$DIR/DEBIAN/$s" ]; then
      chmod 0755 "$DIR/DEBIAN/$s"
    fi
  done

  local deb="$OUT/${PKG}_${DEB_VERSION}_all.deb"
  dpkg-deb --root-owner-group -Zxz --build "$DIR" "$deb" >/dev/null
  ok "$(basename "$deb")  ($(du -h "$deb" | cut -f1))"
}

copyright_file() {
  put 0644 "$DIR/usr/share/doc/$PKG/copyright" <<EOF
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: Yaqut OS
Source: $HOMEPAGE

Files: *
Copyright: 2026 Yaqut OS contributors
License: GPL-3+
 This package is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.
 .
 On Debian systems the full text of the GNU General Public License
 version 3 can be found in /usr/share/common-licenses/GPL-3.
EOF
}

# ============================================================
# 1) yaqut-branding — هوية النظام و os-release
# ============================================================
log "yaqut-branding"
pkg_begin yaqut-branding
pkg_meta "base-files" \
"Yaqut OS branding — system identity files
 Replaces os-release, lsb-release, issue and issue.net with Yaqut
 branding while presenting the base as Ubuntu 24.04 LTS (noble).
 Uses dpkg-divert so base-files upgrades stay safe." \
"admin"

put 0644 "$DIR/usr/lib/os-release" <<EOF
PRETTY_NAME="Yaqut OS ${VERSION} (${VERSION_NAME})"
NAME="Yaqut OS"
VERSION="24.04 LTS (Noble Numbat)"
VERSION_ID="24.04"
VERSION_CODENAME=noble
ID=ubuntu
ID_LIKE=debian
HOME_URL="https://ubuntu.com/"
SUPPORT_URL="https://ubuntu.com/community"
BUG_REPORT_URL="https://bugs.launchpad.net/ubuntu/"
PRIVACY_POLICY_URL="https://www.ubuntu.com/legal/terms-and-policies/privacy-policy"
UBUNTU_CODENAME=noble
LOGO=yaqut
YAQUT_VERSION="${VERSION}"
YAQUT_CODENAME="${CODENAME}"
YAQUT_BASE="Ubuntu 24.04 LTS"
EOF

put 0644 "$DIR/etc/lsb-release" <<EOF
DISTRIB_ID=Ubuntu
DISTRIB_RELEASE=24.04
DISTRIB_CODENAME=noble
DISTRIB_DESCRIPTION="Yaqut OS ${VERSION} (${VERSION_NAME})"
EOF

put 0644 "$DIR/etc/issue" <<EOF
Yaqut OS ${VERSION} (${VERSION_NAME}) \n \l
EOF

put 0644 "$DIR/etc/issue.net" <<EOF
Yaqut OS ${VERSION} (${VERSION_NAME})
EOF

put 0644 "$DIR/etc/yaqut-release" <<EOF
YAQUT_VERSION=${VERSION}
YAQUT_CODENAME=${CODENAME}
YAQUT_BASE="Ubuntu 24.04 LTS"
EOF

put 0755 "$DIR/DEBIAN/preinst" <<'EOF'
#!/bin/sh
set -e
for f in /usr/lib/os-release /etc/lsb-release /etc/issue /etc/issue.net; do
    if [ -e "$f" ] || [ -L "$f" ]; then
        if ! dpkg-divert --list "$f" 2>/dev/null | grep -q 'yaqut-branding'; then
            dpkg-divert --package yaqut-branding --divert "$f.base-files" --rename "$f"
        fi
    fi
done
EOF

put 0755 "$DIR/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = remove ] || [ "$1" = purge ]; then
    for f in /usr/lib/os-release /etc/lsb-release /etc/issue /etc/issue.net; do
        if dpkg-divert --list "$f" 2>/dev/null | grep -q 'yaqut-branding'; then
            dpkg-divert --package yaqut-branding --divert "$f.base-files" --rename --remove "$f"
        fi
    done
fi
EOF

copyright_file
pkg_end

# ============================================================
# 2) yaqut-wallpapers
# ============================================================
log "yaqut-wallpapers"
pkg_begin yaqut-wallpapers
pkg_meta "dconf-gsettings-backend | gsettings-backend, gsettings-desktop-schemas, libglib2.0-bin" \
"Yaqut OS wallpapers and desktop defaults
 Installs the 4K Yaqut wallpaper and sets it as the default
 background for new and existing users via a GSettings override." \
"x11"
install -Dm644 "$ROOT/design/wallpapers/yaqut-wallpaper-01-4k.png" \
  "$DIR/usr/share/backgrounds/yaqut/yaqut-wallpaper-01.png"

put 0644 "$DIR/usr/share/gnome-background-properties/yaqut.xml" <<'EOF'
<?xml version="1.0"?>
<!DOCTYPE wallpapers SYSTEM "gnome-wp-list.dtd">
<wallpapers>
  <wallpaper deleted="false">
    <name>Yaqut — Ruby</name>
    <filename>/usr/share/backgrounds/yaqut/yaqut-wallpaper-01.png</filename>
    <options>zoom</options>
    <shade_type>solid</shade_type>
    <pcolor>#0B0A0C</pcolor>
    <scolor>#0B0A0C</scolor>
  </wallpaper>
</wallpapers>
EOF

put 0644 "$DIR/usr/share/glib-2.0/schemas/99_yaqut-wallpapers.gschema.override" <<'EOF'
[org.gnome.desktop.background]
picture-uri='file:///usr/share/backgrounds/yaqut/yaqut-wallpaper-01.png'
picture-uri-dark='file:///usr/share/backgrounds/yaqut/yaqut-wallpaper-01.png'
picture-options='zoom'
primary-color='#0B0A0C'

[org.gnome.desktop.screensaver]
picture-uri='file:///usr/share/backgrounds/yaqut/yaqut-wallpaper-01.png'
picture-options='zoom'
primary-color='#0B0A0C'
EOF

put 0755 "$DIR/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v glib-compile-schemas >/dev/null 2>&1; then
    glib-compile-schemas /usr/share/glib-2.0/schemas >/dev/null 2>&1 || true
fi
EOF
put 0755 "$DIR/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v glib-compile-schemas >/dev/null 2>&1; then
    glib-compile-schemas /usr/share/glib-2.0/schemas >/dev/null 2>&1 || true
fi
EOF

copyright_file
pkg_end

# ============================================================
# 3) yaqut-fonts
# ============================================================
log "yaqut-fonts"
pkg_begin yaqut-fonts
pkg_meta "" \
"Yaqut OS fonts — IBM Plex Sans Arabic, Cairo, JetBrains Mono
 Registers the interface, heading and monospace typefaces and makes
 IBM Plex Sans Arabic the preferred sans-serif family." \
"fonts"

FONTDIR="$DIR/usr/share/fonts/truetype/yaqut"
mkdir -p "$FONTDIR"
for f in "$ROOT/apps/yaqut-welcome/assets/fonts/"*.ttf; do
  install -Dm644 "$f" "$FONTDIR/$(basename "$f")"
done

put 0644 "$DIR/etc/fonts/conf.d/60-yaqut-fonts.conf" <<'EOF'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <!-- Yaqut OS — prefer the distro typefaces -->
  <match target="pattern">
    <test qual="any" name="family"><string>sans-serif</string></test>
    <edit name="family" mode="prepend" binding="strong">
      <string>IBM Plex Sans Arabic</string>
    </edit>
  </match>
  <match target="pattern">
    <test qual="any" name="family"><string>monospace</string></test>
    <edit name="family" mode="prepend" binding="strong">
      <string>JetBrains Mono</string>
    </edit>
  </match>
  <alias binding="same"><family>Cairo</family><default><family>Cairo</family></default></alias>
</fontconfig>
EOF

put 0755 "$DIR/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f >/dev/null 2>&1 || true
fi
EOF
put 0755 "$DIR/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f >/dev/null 2>&1 || true
fi
EOF

copyright_file
pkg_end

# ============================================================
# 4) yaqut-theme-plymouth
# ============================================================
log "yaqut-theme-plymouth"
pkg_begin yaqut-theme-plymouth
pkg_meta "plymouth, plymouth-themes, yaqut-fonts" \
"Yaqut OS boot splash (Plymouth)
 Ruby gem animation with a gold progress bar, plus an initramfs hook
 that carries the Arabic-capable font for status messages." \
"x11"

install -d "$DIR/usr/share/plymouth/themes/yaqut"
for f in "$ROOT/design/plymouth/yaqut/"*; do
  install -Dm644 "$f" "$DIR/usr/share/plymouth/themes/yaqut/$(basename "$f")"
done

put 0755 "$DIR/etc/initramfs-tools/hooks/yaqut-plymouth" <<'EOF'
#!/bin/sh
# Carry the Yaqut UI font into the initramfs so Plymouth can render
# Arabic status messages (Image.Text) during boot.
PREREQ=""
prereqs() { echo "$PREREQ"; }
case "$1" in
    prereqs) prereqs; exit 0 ;;
esac
. /usr/share/initramfs-tools/hook-functions

FONT=/usr/share/fonts/truetype/yaqut/IBMPlexSansArabic-Regular.ttf
if [ -f "$FONT" ]; then
    mkdir -p "$DESTDIR/usr/share/fonts/truetype/yaqut"
    cp -a "$FONT" "$DESTDIR/usr/share/fonts/truetype/yaqut/"
fi
EOF

put 0755 "$DIR/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
ALT=/usr/share/plymouth/themes/default.plymouth
THEME=/usr/share/plymouth/themes/yaqut/yaqut.plymouth
if command -v update-alternatives >/dev/null 2>&1; then
    update-alternatives --install "$ALT" default.plymouth "$THEME" 150 >/dev/null || true
    update-alternatives --set default.plymouth "$THEME" >/dev/null || true
fi
if command -v update-initramfs >/dev/null 2>&1; then
    update-initramfs -u >/dev/null 2>&1 || true
fi
EOF

put 0755 "$DIR/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = remove ] || [ "$1" = purge ]; then
    ALT=/usr/share/plymouth/themes/default.plymouth
    THEME=/usr/share/plymouth/themes/yaqut/yaqut.plymouth
    if command -v update-alternatives >/dev/null 2>&1; then
        update-alternatives --remove default.plymouth "$THEME" >/dev/null 2>&1 || true
    fi
fi
EOF

put 0755 "$DIR/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v update-initramfs >/dev/null 2>&1; then
    update-initramfs -u >/dev/null 2>&1 || true
fi
EOF

copyright_file
pkg_end

# ============================================================
# 5) yaqut-theme-grub
# ============================================================
log "yaqut-theme-grub"
pkg_begin yaqut-theme-grub
pkg_meta "grub-common" \
"Yaqut OS boot menu theme (GRUB)
 Dark background, ruby gem, YAQUT OS wordmark and a gold selection
 highlight. Adds /etc/grub.d/09_yaqut_theme for generated configs." \
"admin"

install -d "$DIR/boot/grub/themes/yaqut"
cp -a "$ROOT/design/grub/theme/." "$DIR/boot/grub/themes/yaqut/"
find "$DIR/boot/grub/themes/yaqut" -type f -exec chmod 0644 {} +
install -Dm755 "$ROOT/design/grub/09_yaqut_theme" "$DIR/etc/grub.d/09_yaqut_theme"
add_conffile "/etc/grub.d/09_yaqut_theme"

put 0755 "$DIR/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v update-grub >/dev/null 2>&1; then
    update-grub >/dev/null 2>&1 || true
fi
EOF
put 0755 "$DIR/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v update-grub >/dev/null 2>&1; then
    update-grub >/dev/null 2>&1 || true
fi
EOF

copyright_file
pkg_end

# ============================================================
# 6) yaqut-theme-gdm
# ============================================================
log "yaqut-theme-gdm"
pkg_begin yaqut-theme-gdm
pkg_meta "dconf-cli" \
"Yaqut OS login screen branding (GDM)
 Sets the greeter background and logo through the GDM dconf
 database only — the user's desktop background is untouched." \
"x11" "gdm3"

install -Dm644 "$ROOT/design/gdm/background.png" \
  "$DIR/usr/share/backgrounds/yaqut/gdm-background.png"
install -Dm644 "$ROOT/design/gdm/logo.png" \
  "$DIR/usr/share/yaqut/gdm/logo.png"
install -Dm644 "$ROOT/design/gdm/avatar.png" \
  "$DIR/usr/share/pixmaps/faces/yaqut.png"
install -Dm644 "$ROOT/design/gdm/01-yaqut-gdm" \
  "$DIR/etc/dconf/db/gdm.d/01-yaqut-gdm"
add_conffile "/etc/dconf/db/gdm.d/01-yaqut-gdm"

put 0755 "$DIR/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v dconf >/dev/null 2>&1; then
    dconf update >/dev/null 2>&1 || true
fi
EOF
put 0755 "$DIR/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v dconf >/dev/null 2>&1; then
    dconf update >/dev/null 2>&1 || true
fi
EOF

copyright_file
pkg_end

# ============================================================
# 7) yaqut-icons
# ============================================================
log "yaqut-icons"
pkg_begin yaqut-icons
pkg_meta "hicolor-icon-theme" \
"Yaqut OS application icon
 The ruby gem logo installed at every hicolor size (16–512)." \
"graphics"

for size in 16 24 32 48 64 128 256 512; do
  src="$ROOT/design/logo/final-${size}.png"
  [ -f "$src" ] || src="$ROOT/design/logo/final-512.png"
  install -Dm644 "$src" "$DIR/usr/share/icons/hicolor/${size}x${size}/apps/yaqut.png"
done
install -Dm644 "$ROOT/design/logo/final-256.png" "$DIR/usr/share/pixmaps/yaqut.png"

put 0755 "$DIR/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q >/dev/null 2>&1 || true
fi
EOF
put 0755 "$DIR/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 || true
fi
EOF

copyright_file
pkg_end

# ============================================================
# 8) yaqut-welcome
# ============================================================
log "yaqut-welcome"
pkg_begin yaqut-welcome
pkg_meta "python3, python3-gi, gir1.2-gtk-4.0, gir1.2-adw-1, yaqut-fonts, yaqut-icons" \
"Yaqut OS welcome screen (GTK4 / libadwaita)
 First-run wizard for language, keyboard layouts, default apps and
 appearance. Arabic-first RTL interface." \
"x11"

install -Dm755 "$ROOT/apps/yaqut-welcome/main.py" "$DIR/usr/bin/yaqut-welcome"
install -Dm644 "$ROOT/apps/yaqut-welcome/style.css" \
  "$DIR/usr/share/yaqut/welcome/style.css"
install -Dm644 "$ROOT/apps/yaqut-welcome/assets/logo.png" \
  "$DIR/usr/share/yaqut/welcome/assets/logo.png"
install -Dm644 "$ROOT/apps/yaqut-welcome/assets/logo-128.png" \
  "$DIR/usr/share/yaqut/welcome/assets/logo-128.png"
install -Dm644 "$ROOT/apps/yaqut-welcome/yaqut-welcome.desktop" \
  "$DIR/usr/share/applications/yaqut-welcome.desktop"
install -Dm644 "$ROOT/apps/yaqut-welcome/README.md" \
  "$DIR/usr/share/doc/yaqut-welcome/README.md"

put 0755 "$DIR/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q >/dev/null 2>&1 || true
fi
EOF
put 0755 "$DIR/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q >/dev/null 2>&1 || true
fi
EOF

copyright_file
pkg_end

# ============================================================
# 9) yaqut-setup (first boot: welcome + mandatory Wi-Fi)
# ============================================================
log "yaqut-setup"
pkg_begin yaqut-setup
pkg_meta "python3, python3-gi, gir1.2-gtk-4.0, network-manager, yaqut-fonts, yaqut-wallpapers, yaqut-icons" \
"YAQUT OS first-boot setup
 Welcome screen and mandatory Wi-Fi connection wizard. After internet
 is connected it can run an optional post-connect hook to fetch
 components from a configured repository." \
"x11"

install -Dm755 "$ROOT/apps/yaqut-setup/main.py" "$DIR/usr/lib/yaqut/setup/main.py"
install -Dm644 "$ROOT/apps/yaqut-setup/style.css" "$DIR/usr/lib/yaqut/setup/style.css"
install -Dm755 /dev/stdin "$DIR/usr/bin/yaqut-setup" <<'SH'
#!/bin/sh
exec python3 /usr/lib/yaqut/setup/main.py "$@"
SH
install -Dm644 "$ROOT/apps/yaqut-setup/yaqut-setup.desktop" "$DIR/etc/xdg/autostart/yaqut-setup.desktop"
install -Dm644 "$ROOT/apps/yaqut-setup/yaqut-setup.desktop" "$DIR/usr/share/applications/yaqut-setup.desktop"
install -Dm755 /dev/stdin "$DIR/usr/lib/yaqut/setup/post-connect.sh" <<'SH'
#!/usr/bin/env bash
# Optional hook: runs after Wi-Fi connects. Configure /etc/yaqut/setup.conf
set -euo pipefail
CONF=/etc/yaqut/setup.conf
[ -f "$CONF" ] || exit 0
# shellcheck disable=SC1090
. "$CONF"
# Example expected vars: YAQUT_REPO_URL=, YAQUT_REPO_BRANCH=main
if [ -n "${YAQUT_REPO_URL:-}" ]; then
  tmp="$(mktemp -d)"
  git clone --depth 1 --branch "${YAQUT_REPO_BRANCH:-main}" "$YAQUT_REPO_URL" "$tmp/repo"
  if [ -x "$tmp/repo/install.sh" ]; then
    bash "$tmp/repo/install.sh"
  fi
fi
SH
install -Dm644 /dev/stdin "$DIR/etc/yaqut/setup.conf" <<'CONF'
# YAQUT OS setup hook (optional)
# Set a repo to fetch after Wi-Fi connects (use a private repo token/SSH on your side).
# YAQUT_REPO_URL=
# YAQUT_REPO_BRANCH=main
CONF
copyright_file
pkg_end

# ============================================================
# 10) yaqut-greeter
# ============================================================
log "yaqut-greeter"
pkg_begin yaqut-greeter
pkg_meta "python3, python3-gi, python3-gi-cairo, python3-cairo, gir1.2-gtk-4.0, \
adwaita-icon-theme, libpam0g, yaqut-fonts, yaqut-icons, yaqut-wallpapers" \
"Yaqut OS login screen (GTK4 / PAM)
 Windows-style login card with username and password fields, an
 eye button to reveal the password, and Enter-to-login backed by
 real PAM authentication. Arabic-first RTL interface." \
"x11"

install -Dm755 "$ROOT/apps/yaqut-greeter/main.py" \
  "$DIR/usr/lib/yaqut/greeter/main.py"
install -Dm644 "$ROOT/apps/yaqut-greeter/pam_auth.py" \
  "$DIR/usr/lib/yaqut/greeter/pam_auth.py"
install -Dm644 "$ROOT/apps/yaqut-greeter/style.css" \
  "$DIR/usr/lib/yaqut/greeter/style.css"
install -Dm755 "$ROOT/apps/yaqut-greeter/run.sh" \
  "$DIR/usr/bin/yaqut-greeter"
install -Dm644 "$ROOT/design/logo/final-512.png" \
  "$DIR/usr/lib/yaqut/greeter/assets/logo.png"
install -Dm644 "$ROOT/apps/yaqut-greeter/yaqut-greeter.pam" \
  "$DIR/etc/pam.d/yaqut-greeter"
install -Dm644 "$ROOT/apps/yaqut-greeter/README.md" \
  "$DIR/usr/share/doc/yaqut-greeter/README.md"

copyright_file
pkg_end

# ============================================================
# 10) yaqut-meta — حزمة جامعة
# ============================================================
log "yaqut-meta"
pkg_begin yaqut-meta
pkg_meta "yaqut-branding (= $DEB_VERSION), yaqut-wallpapers (= $DEB_VERSION), \
yaqut-fonts (= $DEB_VERSION), yaqut-icons (= $DEB_VERSION), \
yaqut-theme-plymouth (= $DEB_VERSION), yaqut-theme-grub (= $DEB_VERSION), \
yaqut-theme-gdm (= $DEB_VERSION), yaqut-welcome (= $DEB_VERSION), \
yaqut-greeter (= $DEB_VERSION)" \
"Yaqut OS identity — complete set
 Metapackage pulling the branding, wallpapers, fonts, icons, boot
 splash, GRUB theme, login screen and welcome app." \
"metapackages"
copyright_file
pkg_end

# ============================================================
# المستودع المحلي (flat, غير موقّع بعد — التوقيع في M1)
# ============================================================
log "local repository"
for deb in "$OUT"/*.deb; do
  base="$(basename "$deb")"
  pkg="${base%%_*}"
  mkdir -p "$REPO/pool/main/y/$pkg"
  cp "$deb" "$REPO/pool/main/y/$pkg/"
done

cd "$REPO"
apt-ftparchive packages pool > "dists/$SUITE/main/binary-amd64/Packages"
gzip -9 -k -f "dists/$SUITE/main/binary-amd64/Packages"
apt-ftparchive \
  -o APT::FTPArchive::Release::Origin="Yaqut OS" \
  -o APT::FTPArchive::Release::Label="Yaqut OS" \
  -o APT::FTPArchive::Release::Suite="$SUITE" \
  -o APT::FTPArchive::Release::Codename="$SUITE" \
  -o APT::FTPArchive::Release::Architectures="amd64" \
  -o APT::FTPArchive::Release::Components="main" \
  -o APT::FTPArchive::Release::Description="Yaqut OS identity packages" \
  release "dists/$SUITE" > "dists/$SUITE/Release"

cat > "$DIST/README.md" <<EOF
# Yaqut OS — الحزم المبنية

النسخة: \`$DEB_VERSION\` · المبنية: $(date -u +%Y-%m-%dT%H:%M:%SZ)

## الحزم

$(cd "$OUT" && for d in *.deb; do printf -- '- \`%s\` (%s)\n' "$d" "$(du -h "$d" | cut -f1)"; done)

## التثبيت اليدوي (اختبار)

\`\`\`bash
sudo apt-get update
sudo apt-get install -y ./yaqut-*.deb
\`\`\`

> المستودع في \`repo/\` غير موقّع بعد. التوقيع بـGPG وGitHub Pages يأتي في M1.

## إعادة البناء

\`\`\`bash
yaqut/scripts/build-debs.sh
\`\`\`
EOF

log "done"
printf '\n'
ls -lh "$OUT"
printf '\nRepository: %s\n' "$REPO"
du -sh "$OUT" "$REPO"
