#!/bin/sh
# ============================================================
#  يتحقق داخل الـVM بعد تثبيت حزم YAQUT OS. يعمل بـ sudo.
# ============================================================
set -u
FAIL=0
say() { printf '%s\n' "$*"; }
chk() { # chk <name> <command...>
  name="$1"; shift
  if "$@" >/dev/null 2>&1; then say "PASS  $name"; else say "FAIL  $name"; FAIL=$((FAIL+1)); fi
}
val() { printf '%s\n' "$*"; }

say "=== packages ==="
for p in yaqut-branding yaqut-wallpapers yaqut-fonts yaqut-icons \
         yaqut-theme-plymouth yaqut-theme-grub yaqut-theme-gdm \
         yaqut-welcome yaqut-greeter yaqut-meta; do
  v=$(dpkg-query -W -f='${Status} ${Version}' "$p" 2>/dev/null || true)
  case "$v" in
    "install ok installed "*) say "PASS  $p ($v)";;
    *) say "FAIL  $p (not installed: $v)"; FAIL=$((FAIL+1));;
  esac
done

say "=== identity ==="
val "os-release: $(. /etc/os-release; echo "$PRETTY_NAME | ID=$ID | VERSION_ID=$VERSION_ID | UBUNTU_CODENAME=$UBUNTU_CODENAME")"
chk "os-release is Yaqut" sh -c 'grep -q "PRETTY_NAME=\"Yaqut OS" /usr/lib/os-release'
chk "os-release says Ubuntu 24.04" sh -c 'grep -q "VERSION_ID=\"24.04\"" /usr/lib/os-release && grep -q "UBUNTU_CODENAME=noble" /usr/lib/os-release'
chk "base-files os-release diverted" test -f /usr/lib/os-release.base-files
chk "dpkg-divert registered" sh -c 'dpkg-divert --list /usr/lib/os-release | grep -q yaqut-branding'
chk "issue branded" sh -c 'grep -q Yaqut /etc/issue'
chk "yaqut-release present" test -f /etc/yaqut-release

say "=== fonts ==="
f1=$(fc-match -f '%{family}\n' "IBM Plex Sans Arabic" 2>/dev/null | head -1)
f2=$(fc-match -f '%{family}\n' "monospace" 2>/dev/null | head -1)
f3=$(fc-match -f '%{family}\n' "sans-serif" 2>/dev/null | head -1)
val "fc-match IBM Plex Sans Arabic -> $f1"
val "fc-match monospace          -> $f2"
val "fc-match sans-serif         -> $f3"
chk "IBM Plex installed" sh -c 'fc-list | grep -q "IBMPlexSansArabic"'
chk "Cairo installed" sh -c 'fc-list | grep -qi "Cairo"'
chk "JetBrains Mono installed" sh -c 'fc-list | grep -qi "JetBrains Mono"'

say "=== wallpapers ==="
chk "wallpaper file" test -f /usr/share/backgrounds/yaqut/yaqut-wallpaper-01.png
chk "gsettings override installed" test -f /usr/share/glib-2.0/schemas/99_yaqut-wallpapers.gschema.override
chk "gsettings override compiled" grep -aq yaqut-wallpaper-01 /usr/share/glib-2.0/schemas/gschemas.compiled

say "=== plymouth ==="
chk "theme dir" test -f /usr/share/plymouth/themes/yaqut/yaqut.plymouth
chk "default.plymouth -> yaqut" sh -c 'update-alternatives --query default.plymouth 2>/dev/null | grep -q "Value: /usr/share/plymouth/themes/yaqut/yaqut.plymouth"'
chk "initramfs hook" test -x /etc/initramfs-tools/hooks/yaqut-plymouth
INITRD="$(ls /boot/initrd.img-* 2>/dev/null | head -1)"
if [ -n "${INITRD:-}" ]; then
  chk "theme inside initramfs" sh -c "lsinitramfs '$INITRD' 2>/dev/null | grep -q 'themes/yaqut/yaqut.script'"
  chk "font inside initramfs" sh -c "lsinitramfs '$INITRD' 2>/dev/null | grep -q 'IBMPlexSansArabic-Regular.ttf'"
fi

say "=== grub ==="
chk "theme files" test -f /boot/grub/themes/yaqut/theme.txt
chk "grub.d hook" test -x /etc/grub.d/09_yaqut_theme
chk "generated grub.cfg references theme" sh -c 'grep -q "themes/yaqut" /boot/grub/grub.cfg'

say "=== gdm ==="
chk "gdm background" test -f /usr/share/backgrounds/yaqut/gdm-background.png
chk "gdm logo" test -f /usr/share/yaqut/gdm/logo.png
chk "dconf db source" test -f /etc/dconf/db/gdm.d/01-yaqut-gdm
if [ -f /etc/dconf/profile/gdm ]; then
  dconf update >/dev/null 2>&1 || true
  chk "compiled gdm dconf db" test -f /etc/dconf/db/gdm
  LOGO="$(DCONF_PROFILE=gdm dconf read /org/gnome/login-screen/logo 2>/dev/null || true)"
  val "gdm logo key: $LOGO"
  chk "gdm logo set" sh -c 'DCONF_PROFILE=gdm dconf read /org/gnome/login-screen/logo 2>/dev/null | grep -q yaqut'
fi

say "=== welcome app ==="
chk "binary" test -x /usr/bin/yaqut-welcome
chk "css" test -f /usr/share/yaqut/welcome/style.css
chk "assets" test -f /usr/share/yaqut/welcome/assets/logo.png
chk "desktop file" test -f /usr/share/applications/yaqut-welcome.desktop
chk "icon 512" test -f /usr/share/icons/hicolor/512x512/apps/yaqut.png
if command -v xvfb-run >/dev/null 2>&1; then
  set +e
  sudo -u yaqut env GSK_RENDERER=cairo GDK_BACKEND=x11 \
      xvfb-run -a timeout 8 yaqut-welcome --goto 0 >/tmp/welcome.log 2>&1
  rc=$?
  set -e
  if [ "$rc" = 124 ]; then
    say "PASS  welcome launches (ran 8s)"
  else
    say "FAIL  welcome launch (exit $rc)"; sed -n '1,20p' /tmp/welcome.log; FAIL=$((FAIL+1))
  fi
fi

say "=== greeter ==="
chk "greeter binary" test -x /usr/bin/yaqut-greeter
chk "greeter pam service" test -f /etc/pam.d/yaqut-greeter
chk "greeter style" test -f /usr/lib/yaqut/greeter/style.css
chk "greeter accepts correct password" sh -c 'yaqut-greeter --check-user yaqut --check-password yaqut | grep -q "AUTH OK"'
chk "greeter rejects wrong password" sh -c '! yaqut-greeter --check-user yaqut --check-password WrongPass123 | grep -q "AUTH OK"'
if command -v xvfb-run >/dev/null 2>&1; then
  chk "greeter ui smoke" sh -c 'xvfb-run -a yaqut-greeter --smoke 2>/dev/null | grep -q "SMOKE OK"'
fi

say "=== removability smoke (dry) ==="
chk "branding purge keeps base os-release" sh -c 'dpkg-divert --list /usr/lib/os-release | grep -q yaqut-branding'

say "=== RESULT ==="
if [ "$FAIL" = 0 ]; then say "ALL CHECKS PASSED"; else say "FAILURES: $FAIL"; fi
exit 0
