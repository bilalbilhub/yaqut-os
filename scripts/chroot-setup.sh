#!/usr/bin/env bash
# ============================================================
#  YAQUT OS — إعداد النظام داخل chroot (يُستدعى من build-iso.sh)
#  لا تشغّله يدوياً إلا داخل chroot.
# ============================================================
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8

log() { printf '\n\033[1;33m[yaqut-setup]\033[0m %s\n' "$*"; }

log "1) تهيئة APT"
apt-get update -y

log "2) تثبيت حزم YAQUT OS المحلية"
# حزم الهوية من /tmp/yaqut-debs
shopt -s nullglob
debs=(/tmp/yaqut-debs/*.deb)
if [ ${#debs[@]} -eq 0 ]; then
  echo "ERROR: no debs in /tmp/yaqut-debs" >&2; exit 1
fi
apt-get install -y --no-install-recommends "${debs[@]}" || {
  apt-get -f install -y --no-install-recommends
  apt-get install -y --no-install-recommends "${debs[@]}"
}

log "3) التطبيقات المطلوبة"
install_pkgs() {
  for pkg in "$@"; do
    [ -n "$pkg" ] || continue
    apt-get install -y --no-install-recommends "$pkg" || echo "WARN: تعذر تثبيت $pkg"
  done
}

install_pkgs \
  brave-browser vlc gimp timeshift \
  git curl wget build-essential python3-pip python3-venv \
  gnome-tweaks gnome-shell-extension-prefs \
  gnome-shell-extension-dash-to-panel \
  gnome-shell-extension-appindicator \
  gnome-shell-extension-desktop-icons-ng \
  xserver-xorg xserver-xorg-input-all xinit openbox dbus-x11 x11-xserver-utils \
  locales language-pack-ar language-pack-ar-base language-pack-gnome-ar language-pack-gnome-ar-base \
  fonts-noto-core fonts-noto-ui-core \
  pciutils usbutils unzip p7zip-full network-manager network-manager-gnome \
  os-prober grub-pc-bin grub-efi-amd64-bin grub-efi-amd64-signed shim-signed \
  yaru-theme-gnome-shell yaru-theme-gtk yaru-theme-icon \
  neovim ripgrep fd-find htop ca-certificates gnupg lsb-release software-properties-common

# تأكيد brave كافتراضي على مستوى النظام (بديل x-www-browser)
if command -v brave-browser >/dev/null 2>&1; then
  update-alternatives --set x-www-browser /usr/bin/brave-browser 2>/dev/null || true
  update-alternatives --set gnome-www-browser /usr/bin/brave-browser 2>/dev/null || true
fi

log "4) إزالة حزم التعريف/الهوية غير المرغوبة (zorin branding)"
PURGE=(
  zorin-os-artwork zorin-os-wallpapers zorin-os-wallpapers-18 zorin-os-wallpapers-solid
  zorin-icon-themes zorin-desktop-themes
  zorin-os-default-settings zorin-os-docs zorin-os-tour-video zorin-os-file-templates
  zorin-os-upgrader zorin-os-census zorin-os-census-live zorin-os-printer-test-page
  zorin-os-www-browser zorin-gnome-tour-autostart
  zorin-appearance zorin-appearance-layouts-shell-core zorin-appearance-layouts-support
  zorin-connect gnome-shell-extension-zorin-connect gnome-shell-extension-zorin-connect-browsers
  zorin-exec-guard zorin-exec-guard-app-db
  zorin-windows-app-support-installation-shortcut
  zorin-os-overlay
  ubiquity-slideshow-zorin-os
  appstream-data-zorin-os appstream-data-zorin-os-icons appstream-data-zorin-os-icons-hidpi
  zorin-os-keyring
)
# احذف فقط ما هو مثبّت فعلاً
TO_REMOVE=()
for p in "${PURGE[@]}"; do
  if dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed"; then
    TO_REMOVE+=("$p")
  fi
done
if [ ${#TO_REMOVE[@]} -gt 0 ]; then
  apt-get purge -y "${TO_REMOVE[@]}" || true
fi

# إزالة امتدادات Zorin Shell (نبقي gnome-shell نفسه)
ZORIN_EXT=(
  gnome-shell-extension-zorin-menu gnome-shell-extension-zorin-taskbar
  gnome-shell-extension-zorin-desktop-icons gnome-shell-extension-zorin-appindicator
  gnome-shell-extension-zorin-desktop-cube gnome-shell-extension-zorin-magic-lamp-effect
  gnome-shell-extension-zorin-printers gnome-shell-extension-zorin-screen-keyboard-button
  gnome-shell-extension-zorin-spatial-window-switcher gnome-shell-extension-zorin-tiling-shell
  gnome-shell-extension-zorin-window-move-effect gnome-shell-extension-zorin-touchpad-gestures
  gnome-shell-extension-zorin-dash gnome-shell-extension-zorin-panel
  zorin-desktop-session gnome-shell-extensions-zorin-desktop
)
TO_REMOVE=()
for p in "${ZORIN_EXT[@]}"; do
  if dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed"; then
    TO_REMOVE+=("$p")
  fi
done
if [ ${#TO_REMOVE[@]} -gt 0 ]; then
  apt-get purge -y "${TO_REMOVE[@]}" || true
fi

# إزالة حزم تعريفية/غير ضرورية ثقيلة (اختياري آمن)
OPTIONAL_PURGE=(
  gnome-mines gnome-mahjongg gnome-sudoku aisleriot quadrapassel
  rhythmbox transmission-gtk thunderbird
  zorin-os-upgrader zorin-os-census
)
TO_REMOVE=()
for p in "${OPTIONAL_PURGE[@]}"; do
  if dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed"; then
    TO_REMOVE+=("$p")
  fi
done
if [ ${#TO_REMOVE[@]} -gt 0 ]; then
  apt-get purge -y "${TO_REMOVE[@]}" || true
fi

apt-get -y autoremove --purge || true

log "5) اللغة والمنطقة واللوحة (افتراضي عربي أولاً)"
locale-gen ar_SA.UTF-8 en_US.UTF-8 || true
update-locale LANG=ar_SA.UTF-8 LANGUAGE=ar:en_US:en LC_MESSAGES=ar_SA.UTF-8 || true
cat > /etc/default/locale <<'EOF'
LANG=ar_SA.UTF-8
LANGUAGE=ar:en_US:en
LC_MESSAGES=ar_SA.UTF-8
EOF

# لوحة المفاتيح الافتراضية (XKB) + تبديل Alt+Shift
mkdir -p /etc/default
cat > /etc/default/keyboard <<'EOF'
XKBMODEL="pc105"
XKBLAYOUT="us,ar"
XKBVARIANT=","
XKBOPTIONS="grp:alt_shift_toggle"
BACKSPACE="guess"
EOF

# تعريب أسماء مجلدات المستخدم الجديدة (مع بقاء الإنجليزية خياراً)
mkdir -p /etc/xdg
cat > /etc/xdg/user-dirs.defaults <<'EOF'
DESKTOP=Desktop
DOWNLOAD=Downloads
TEMPLATES=Templates
PUBLICSHARE=Public
DOCUMENTS=Documents
MUSIC=Music
PICTURES=Pictures
VIDEOS=Videos
EOF

# ضبط المنطقة الزمنية (قابلة للتغيير لاحقاً من المثبّت)
ln -sf /usr/share/zoneinfo/Asia/Riyadh /etc/localtime || true
echo "Asia/Riyadh" > /etc/timezone || true

log "6) شاشة دخول YAQUT OS + إعداد أول تشغيل"
# السماح بـ Xorg على tty (مطلوب لـ startx من خدمة systemd)
mkdir -p /etc/X11
cat > /etc/X11/Xwrapper.config <<'EOF'
allowed_users=anybody
needs_root_rights=yes
EOF

# سكربت جلسة الإعداد الأول (واي فاي إجباري ثم مثبت/جلسة حية)
cat > /usr/lib/yaqut/setup/firstboot.sh <<'FB'
#!/usr/bin/env bash
set -euo pipefail
export DISPLAY=:0
STATE=/var/lib/yaqut/setup-done
mkdir -p /var/lib/yaqut

# شغّل NetworkManager للواي فاي
systemctl start NetworkManager.service 2>/dev/null || true

if [ ! -f "$STATE" ]; then
  # واجهة الإعداد (ترحيب + واي فاي) على X بسيط
  /usr/bin/yaqut-setup --force || true
  touch "$STATE"
fi

# بعد الاتصال: شغّل المثبّت (Ubiquity) إن وُجد في وضع اللايف، وإلا جلسة عادية
if command -v ubiquity >/dev/null 2>&1 && [ -d /cdrom/casper ]; then
  exec ubiquity gtk_ui
fi

exec /usr/bin/yaqut-greeter --session-cmd gnome-session
FB
chmod +x /usr/lib/yaqut/setup/firstboot.sh

# خدمة أول تشغيل على tty1
cat > /etc/systemd/system/yaqut-firstboot.service <<'EOF'
[Unit]
Description=YAQUT OS First Boot Setup
After=systemd-user-sessions.service plymouth-quit-wait.service NetworkManager.service getty@tty1.service
Conflicts=getty@tty1.service
Wants=NetworkManager.service

[Service]
Type=simple
TTYPath=/dev/tty1
TTYReset=yes
TTYVHangup=yes
TTYVTDisallocate=yes
ExecStartPre=/bin/chvt 1
ExecStart=/usr/bin/startx /usr/lib/yaqut/setup/firstboot.sh -- :0 vt1 -nolisten tcp -ac
Restart=on-failure
RestartSec=2
UtmpIdentifier=tty1
UtmpMode=user

[Install]
WantedBy=graphical.target
EOF

# جلسة GNOME افتراضية
mkdir -p /var/lib/AccountsService/users
# تعطيل GDM وتفعيل firstboot
systemctl disable gdm3 2>/dev/null || systemctl disable gdm 2>/dev/null || true
systemctl disable yaqut-greeter.service 2>/dev/null || true
systemctl enable NetworkManager.service 2>/dev/null || true
systemctl enable yaqut-firstboot.service 2>/dev/null || true
systemctl set-default graphical.target 2>/dev/null || true

log "7) سطح مكتب شبه ويندوز (gsettings overrides)"
mkdir -p /usr/share/glib-2.0/schemas
cat > /usr/share/glib-2.0/schemas/90-yaqut-desktop.gschema.override <<'EOF'
[org.gnome.desktop.interface]
font-name='IBM Plex Sans Arabic 11'
document-font-name='IBM Plex Sans Arabic 11'
monospace-font-name='JetBrains Mono 11'
gtk-theme='Yaru-dark'
icon-theme='Yaru'
color-scheme='prefer-dark'
clock-show-weekday=true
enable-hot-corners=false

[org.gnome.desktop.wm.preferences]
titlebar-font='Cairo Bold 11'
button-layout=':minimize,maximize,close'

[org.gnome.desktop.background]
picture-uri='file:///usr/share/backgrounds/yaqut/yaqut-wallpaper-01.png'
picture-uri-dark='file:///usr/share/backgrounds/yaqut/yaqut-wallpaper-01.png'
picture-options='zoomed'

[org.gnome.desktop.screensaver]
picture-uri='file:///usr/share/backgrounds/yaqut/yaqut-wallpaper-01.png'
picture-options='zoomed'

[org.gnome.desktop.input-sources]
sources=[('xkb','us'),('xkb','ar')]
xkb-options=['grp:alt_shift_toggle']

[org.gnome.shell]
favorite-apps=['brave-browser.desktop','org.gnome.Nautilus.desktop','org.gnome.Terminal.desktop','org.gnome.Settings.desktop','yaqut-welcome.desktop']
enabled-extensions=['dash-to-panel@jderose9.github.com','ding@rastersoft.com','ubuntu-appindicators@ubuntu.com']

[org.gnome.shell.extensions.dash-to-panel]
panel-position='BOTTOM'
panel-size=48
appicon-margin=4
trans-use-custom-opacity=true
trans-panel-opacity=0.85
show-apps-icon-file='/usr/share/icons/hicolor/512x512/apps/yaqut.png'
show-favorites=true
group-apps=true
dot-style-focused='SOLID'
dot-style-unfocused='DOTS'
animate-appicon-hover=true

[org.gnome.desktop.peripherals.touchpad]
tap-to-click=true
EOF
glib-compile-schemas /usr/share/glib-2.0/schemas/ 2>/dev/null || true

log "8) المتصفح الافتراضي Brave"
if command -v xdg-settings >/dev/null 2>&1; then
  : # سيُضبط على مستوى المستخدم عبر override أدناه
fi
mkdir -p /etc/xdg
cat > /etc/xdg/yaqut-browser-defaults.list <<'EOF'
text/html=brave-browser.desktop
x-scheme-handler/http=brave-browser.desktop
x-scheme-handler/https=brave-browser.desktop
x-scheme-handler/about=brave-browser.desktop
x-scheme-handler/unknown=brave-browser.desktop
EOF
# إجبار الافتراضي عبر mimeapps
cat > /usr/share/applications/yaqut-mimeapps.list <<'EOF'
[Default Applications]
text/html=brave-browser.desktop
x-scheme-handler/http=brave-browser.desktop
x-scheme-handler/https=brave-browser.desktop
x-scheme-handler/about=brave-browser.desktop
application/xhtml+xml=brave-browser.desktop
EOF
mkdir -p /etc/skel/.config
cp /usr/share/applications/yaqut-mimeapps.list /etc/skel/.config/mimeapps.list || true

log "9) هوية النظام النهائية (لا ذكر لتوزيعة أخرى)"
# yaqt-branding يثبّت os-release بالفعل؛ نعيد التأكيد
for f in /usr/lib/os-release /etc/os-release; do
  if [ -f "$f" ]; then
    sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="Yaqut OS 0.1 (Aqeeq)"/' "$f" || true
    sed -i 's/^NAME=.*/NAME="Yaqut OS"/' "$f" || true
    sed -i 's/^HOME_URL=.*/HOME_URL="https:\/\/yaqut-os.org\/"/' "$f" || true
  fi
done
printf 'Yaqut OS 0.1 \\n \\l\n\n' > /etc/issue
printf 'Yaqut OS 0.1\n' > /etc/issue.net

# Plymouth افتراضي
if command -v update-alternatives >/dev/null 2>&1; then
  update-alternatives --set default.plymouth /usr/share/plymouth/themes/yaqut/yaqut.plymouth 2>/dev/null || true
fi
if command -v plymouth-set-default-theme >/dev/null 2>&1; then
  plymouth-set-default-theme -R yaqut 2>/dev/null || true
fi

# تمكين اكتشاف Windows/أنظمة أخرى (Dual boot)
mkdir -p /etc/default/grub.d
cat > /etc/default/grub.d/50-yaqut-dualboot.cfg <<'G'
GRUB_DISABLE_OS_PROBER=false
G
# تأكد من تفعيل os-prober
if [ -f /etc/default/grub ]; then
  sed -i 's/^#\?GRUB_DISABLE_OS_PROBER=.*/GRUB_DISABLE_OS_PROBER=false/' /etc/default/grub || true
fi

log "10) تحديث initramfs و GRUB"
update-initramfs -u -k all 2>/dev/null || update-initramfs -u || true
update-grub 2>/dev/null || true

log "11) تنظيف"
apt-get clean
rm -rf /tmp/* /var/tmp/* /var/lib/apt/lists/* /var/cache/apt/archives/*.deb
# الحفاظ على بعض القوائم ليس ضرورياً للصورة الحية
rm -f /etc/machine-id /var/lib/dbus/machine-id
touch /etc/machine-id

log "اكتمل إعداد YAQUT OS داخل chroot"
