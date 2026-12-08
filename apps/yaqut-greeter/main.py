#!/usr/bin/env python3
# ============================================================
#  Yaqut OS — شاشة الدخول (Yaqut Greeter)
#  GTK4 · RTL · تصميم مستوحى من ويندوز: اسم + كلمة مرور + عين
#  مصادقة حقيقية عبر PAM (libpam مباشرة، بلا اعتماديات إضافية)
# ============================================================
import argparse
import json
import os
import shlex
import shutil
import subprocess
import sys
import threading

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")

from gi.repository import Gdk, GLib, Gtk  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
DATA_DIR = os.environ.get("YAQUT_GREETER_DATA", HERE if os.path.isdir(HERE) else "/usr/lib/yaqut/greeter")
ASSETS = os.path.join(DATA_DIR, "assets")
PAM_SERVICE = os.environ.get("YAQUT_GREETER_PAM_SERVICE", "yaqut-greeter")

DEFAULT_USER = os.environ.get("YAQUT_GREETER_USER", "yaqut")
DEFAULT_SESSION = os.environ.get("YAQUT_GREETER_SESSION", "")

# ألوان الهوية
RUBY = "#9B111E"
GOLD = "#D4AF37"


# ============================================================
#  المصادقة — PAM عبر ctypes
# ============================================================
sys.path.insert(0, DATA_DIR)
try:
    from pam_auth import authenticate as pam_authenticate  # noqa: E402
except Exception:  # pragma: no cover - تتوفر في الحزمة دائماً
    pam_authenticate = None


def check_credentials(user, password):
    """يرجع (True, "") أو (False, رسالة)."""
    if not user or not password:
        return False, "empty"
    if pam_authenticate is None:
        return False, "pam module missing"
    try:
        return pam_authenticate(user, password, PAM_SERVICE)
    except Exception as exc:  # noqa: BLE001
        return False, f"pam error: {exc}"


# ============================================================
#  أدوات واجهة
# ============================================================
def pick_icon(*names):
    theme = Gtk.IconTheme.get_for_display(Gdk.Display.get_default())
    for name in names:
        if theme.has_icon(name):
            return name
    return names[-1]


class GreeterWindow(Gtk.ApplicationWindow):
    def __init__(self, app, user="", session_cmd="", exit_after_login=False,
                 width=1600, height=900):
        super().__init__(application=app)
        self.set_title("Yaqut OS")
        self.set_decorated(False)
        self.set_default_size(width, height)
        self.session_cmd = session_cmd
        self.exit_after_login = exit_after_login
        self.user_name = user or DEFAULT_USER
        self.busy = False
        self.revealed = False
        self.logged_in = False
        self.session_started = False

        self.set_child(self._build_root())

        css = Gtk.CssProvider()
        css.load_from_path(os.path.join(DATA_DIR, "style.css"))
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

        controller = Gtk.EventControllerKey()
        controller.connect("key-pressed", self._on_key)
        self.add_controller(controller)

    # ---------- البناء ----------
    def _build_root(self):
        overlay = Gtk.Overlay()

        wallpaper = os.path.join(DATA_DIR, "assets", "background.png")
        if not os.path.exists(wallpaper):
            wallpaper = "/usr/share/backgrounds/yaqut/yaqut-wallpaper-01.png"
        if os.path.exists(wallpaper):
            pic = Gtk.Picture.new_for_filename(wallpaper)
            pic.set_content_fit(Gtk.ContentFit.COVER)
            pic.set_can_shrink(True)
            pic.add_css_class("wallpaper")
            overlay.set_child(pic)
        else:
            bg = Gtk.Box()
            bg.add_css_class("wallpaper-fallback")
            overlay.set_child(bg)

        scrim = Gtk.Box()
        scrim.add_css_class("scrim")
        overlay.add_overlay(scrim)

        content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        content.set_halign(Gtk.Align.CENTER)
        content.set_valign(Gtk.Align.CENTER)
        content.add_css_class("content")

        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        card.add_css_class("card")
        card.set_size_request(420, -1)

        if os.path.exists(os.path.join(ASSETS, "logo.png")):
            logo = Gtk.Image.new_from_file(os.path.join(ASSETS, "logo.png"))
            logo.set_pixel_size(58)
            logo.add_css_class("logo")
            card.append(logo)

        title = Gtk.Label(label="Yaqut")
        title.add_css_class("brand-title")
        card.append(title)

        subtitle = Gtk.Label(label="YAQUT OS")
        subtitle.add_css_class("brand-sub")
        card.append(subtitle)

        # دائرة الصورة الرمزية (كما في ويندوز)
        avatar_box = Gtk.Box()
        avatar_box.set_halign(Gtk.Align.CENTER)
        avatar_box.add_css_class("avatar-ring")
        avatar = Gtk.Image.new_from_icon_name(
            pick_icon("avatar-default-symbolic", "user-info-symbolic", "system-users-symbolic")
        )
        avatar.set_pixel_size(46)
        avatar.add_css_class("avatar-icon")
        avatar_box.append(avatar)
        card.append(avatar_box)

        # المكدّس: نموذج الدخول / نجاح
        self.stack = Gtk.Stack()
        self.stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE)
        self.stack.set_transition_duration(220)
        self.stack.add_named(self._build_form(), "form")
        self.stack.add_named(self._build_success(), "success")
        card.append(self.stack)

        content.append(card)

        hint = Gtk.Label(label="Press Enter ↵ to sign in")
        hint.add_css_class("hint")
        content.append(hint)

        overlay.add_overlay(content)
        return overlay

    def _build_form(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)

        self.user_entry = Gtk.Entry()
        self.user_entry.set_placeholder_text("Username")
        self.user_entry.set_text(self.user_name)
        self.user_entry.set_icon_from_icon_name(
            Gtk.EntryIconPosition.PRIMARY,
            pick_icon("avatar-default-symbolic", "user-info-symbolic"),
        )
        self.user_entry.add_css_class("login-entry")
        self.user_entry.connect("activate", self._on_user_activate)
        box.append(self.user_entry)

        self.pass_entry = Gtk.Entry()
        self.pass_entry.set_placeholder_text("Password")
        self.pass_entry.set_visibility(False)
        self.pass_entry.set_input_purpose(Gtk.InputPurpose.PASSWORD)
        self.pass_entry.set_icon_from_icon_name(
            Gtk.EntryIconPosition.PRIMARY,
            pick_icon("changes-prevent-symbolic", "system-lock-screen-symbolic", "lock-symbolic"),
        )
        self.eye_closed = pick_icon(
            "view-reveal-symbolic", "eye-open-negative-filled-symbolic", "eye-symbolic"
        )
        self.eye_open = pick_icon(
            "view-conceal-symbolic", "eye-closed-negative-filled-symbolic", "eye-symbolic"
        )
        self.pass_entry.set_icon_from_icon_name(Gtk.EntryIconPosition.SECONDARY, self.eye_closed)
        self.pass_entry.set_icon_tooltip_text(Gtk.EntryIconPosition.SECONDARY, "Show password")
        self.pass_entry.add_css_class("login-entry")
        self.pass_entry.connect("icon-press", self._on_eye_press)
        self.pass_entry.connect("activate", lambda *_: self.submit())
        box.append(self.pass_entry)

        self.error_label = Gtk.Label(label="")
        self.error_label.add_css_class("error-label")
        self.error_label.set_xalign(0.0)
        box.append(self.error_label)

        self.login_btn = Gtk.Button(label="Sign In")
        self.login_btn.add_css_class("login-button")
        self.login_btn.set_size_request(-1, 46)
        self.login_btn.connect("clicked", lambda *_: self.submit())
        box.append(self.login_btn)
        self.set_default_widget(self.login_btn)

        return box

    def _build_success(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        box.set_valign(Gtk.Align.CENTER)

        check = Gtk.Image.new_from_icon_name(
            pick_icon("object-select-symbolic", "emblem-ok-symbolic", "checkmark-symbolic")
        )
        check.set_pixel_size(56)
        check.add_css_class("success-icon")
        box.append(check)

        self.welcome = Gtk.Label(label="Welcome")
        self.welcome.add_css_class("success-title")
        box.append(self.welcome)

        self.welcome_sub = Gtk.Label(label="Starting your session…")
        self.welcome_sub.add_css_class("success-sub")
        box.append(self.welcome_sub)

        return box

    # ---------- السلوك ----------
    def _on_key(self, controller, keyval, keycode, state):
        if keyval in (Gdk.KEY_Return, Gdk.KEY_KP_Enter, Gdk.KEY_ISO_Enter):
            if self.stack.get_visible_child_name() == "form":
                self.submit()
                return True
        return False

    def _on_user_activate(self, _entry):
        if self.pass_entry.get_text():
            self.submit()
        else:
            self.pass_entry.grab_focus()

    def _on_eye_press(self, entry, icon_pos):
        if icon_pos != Gtk.EntryIconPosition.SECONDARY:
            return
        self.revealed = not self.revealed
        entry.set_visibility(self.revealed)
        entry.set_icon_from_icon_name(
            Gtk.EntryIconPosition.SECONDARY, self.eye_open if self.revealed else self.eye_closed
        )
        entry.set_icon_tooltip_text(
            Gtk.EntryIconPosition.SECONDARY,
            "Hide password" if self.revealed else "Show password",
        )
        entry.set_position(-1)
        entry.grab_focus()

    def _clear_error(self):
        self.error_label.set_text("")
        self.pass_entry.remove_css_class("error")
        self.user_entry.remove_css_class("error")

    def _show_error(self, message):
        self.error_label.set_text(message)
        self.pass_entry.add_css_class("error")
        self.user_entry.add_css_class("error")

    def submit(self):
        if self.busy or self.stack.get_visible_child_name() != "form":
            return
        user = self.user_entry.get_text().strip()
        password = self.pass_entry.get_text()
        self._clear_error()

        if not user:
            self._show_error("Enter your username")
            self.user_entry.grab_focus()
            return
        if not password:
            self._show_error("Enter your password")
            self.pass_entry.grab_focus()
            return

        self._set_busy(True)
        threading.Thread(target=self._auth_worker, args=(user, password), daemon=True).start()

    def _auth_worker(self, user, password):
        ok, message = check_credentials(user, password)
        GLib.idle_add(self._on_auth_done, user, ok, message)

    def _set_busy(self, busy):
        self.busy = busy
        for widget in (self.user_entry, self.pass_entry, self.login_btn):
            widget.set_sensitive(not busy)
        if busy:
            self.login_btn.set_label("Signing in…")
        else:
            self.login_btn.set_label("Sign In")

    def _on_auth_done(self, user, ok, message):
        self._set_busy(False)
        if not ok:
            self.pass_entry.set_text("")
            self._show_error("Incorrect username or password")
            self.pass_entry.grab_focus()
            return False

        # نجاح
        self.user_name = user
        self.logged_in = True
        self.welcome.set_text(f"Welcome, {user}")
        self.stack.set_visible_child_name("success")
        if not self.session_cmd:
            self.welcome_sub.set_text("Signed in successfully")
            print(json.dumps({"event": "login-ok", "user": user}, ensure_ascii=False), flush=True)
        GLib.timeout_add(700, self._after_login)
        return False

    def _after_login(self):
        if self.exit_after_login:
            self.get_application().quit()
            return False
        if self.session_cmd:
            self._launch_session()
        return False

    def _launch_session(self):
        if self.session_started:
            return
        self.session_started = True
        cmd = shlex.split(self.session_cmd)
        env = os.environ.copy()
        display = env.get("DISPLAY", ":0")
        xauth = env.get("XAUTHORITY", "")
        try:
            if os.geteuid() == 0:
                runuser = shutil.which("runuser") or "/sbin/runuser"
                # تشغيل الجلسة كمستخدم مع dbus-run-session عند توفرها (مطلوب لـ GNOME)
                session = cmd
                dbus = shutil.which("dbus-run-session")
                if dbus and cmd and os.path.basename(cmd[0]) in ("gnome-session", "gnome-session-classic"):
                    session = [dbus, "--"] + cmd
                subprocess.Popen(
                    [runuser, "-u", self.user_name, "--", "env",
                     f"DISPLAY={display}", f"XAUTHORITY={xauth}",
                     f"XDG_SESSION_TYPE=x11", *session],
                    start_new_session=True,
                )
            else:
                subprocess.Popen(cmd, start_new_session=True)
        except Exception as exc:  # noqa: BLE001
            print(f"session launch failed: {exc}", file=sys.stderr, flush=True)
        self.get_application().quit()

    # ---------- اختبار/معاينة ----------
    def set_state(self, state):
        if state == "password":
            self.pass_entry.set_text("Yaqut@2026")
            self.revealed = True
            self.pass_entry.set_visibility(True)
            self.pass_entry.set_icon_from_icon_name(
                Gtk.EntryIconPosition.SECONDARY, self.eye_open
            )
        elif state == "error":
            self.pass_entry.set_text("wrongpass")
            self._show_error("Incorrect username or password")
            self.pass_entry.grab_focus()
        elif state == "busy":
            self.pass_entry.set_text("••••••••")
            self._show_error("")
            self._set_busy(True)
        elif state == "success":
            self.stack.set_visible_child_name("success")
        self.queue_draw()

    def capture(self, path, width=0, height=0):
        width = width or self.get_width()
        height = height or self.get_height()
        paintable = Gtk.WidgetPaintable.new(self)
        snapshot = Gtk.Snapshot.new()
        paintable.snapshot(snapshot, width, height)
        node = snapshot.to_node()
        if node is None:
            raise RuntimeError("empty render node (window not mapped?)")
        import cairo  # python3-gi-cairo

        surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, width, height)
        ctx = cairo.Context(surface)
        node.draw(ctx)
        surface.write_to_png(path)
        return True


# ============================================================
#  التطبيق
# ============================================================
class GreeterApp(Gtk.Application):
    def __init__(self, opts):
        super().__init__(application_id="com.yaqut.Greeter")
        self.opts = opts
        self.win = None

    def do_activate(self):
        if self.win is None:
            self.win = GreeterWindow(
                self,
                user=self.opts.user or "",
                session_cmd=self.opts.session_cmd,
                exit_after_login=self.opts.exit_after_login,
                width=self.opts.width,
                height=self.opts.height,
            )
        self.win.present()
        if not self.opts.shot:
            self.win.fullscreen()
            GLib.timeout_add(450, lambda: self.win.pass_entry.grab_focus() or False)
        if self.opts.dump_layout:
            GLib.timeout_add(1500, self._dump_layout)
        if self.opts.smoke_user:
            GLib.timeout_add(1200, self._smoke_login)
        if self.opts.state and self.opts.state != "default":
            self.win.set_state(self.opts.state)
        if self.opts.shot:
            GLib.timeout_add(900, self._do_shot)
        if self.opts.smoke:
            GLib.timeout_add(2200, self._do_smoke)

    def _dump_layout(self):
        for name, widget in (("user", self.win.user_entry), ("pass", self.win.pass_entry),
                             ("button", self.win.login_btn)):
            ok, rect = widget.compute_bounds(self.win)
            if ok:
                print(f"BOUNDS {name} {rect.get_x():.0f} {rect.get_y():.0f} "
                      f"{rect.get_width():.0f} {rect.get_height():.0f}", flush=True)
        return False

    def _smoke_login(self):
        self.win.user_entry.set_text(self.opts.smoke_user)
        self.win.pass_entry.set_text(self.opts.smoke_pass or "")
        self.win.submit()
        return False

    def _do_shot(self):
        try:
            self.win.capture(self.opts.shot)
            print(f"shot: {self.opts.shot}", flush=True)
        except Exception as exc:  # noqa: BLE001
            print(f"shot failed: {exc}", file=sys.stderr, flush=True)
        self.quit()
        return False

    def _do_smoke(self):
        print("SMOKE OK", flush=True)
        self.quit()
        return False


def main():
    parser = argparse.ArgumentParser(description="Yaqut OS greeter")
    parser.add_argument("--user", default="", help="Default username")
    parser.add_argument("--session-cmd", default=DEFAULT_SESSION, help="أمر الجلسة بعد الدخول")
    parser.add_argument("--exit-after-login", action="store_true", help="إنهاء التطبيق بعد الدخول")
    parser.add_argument("--check-user", help="Auth test: username")
    parser.add_argument("--check-password", help="Auth test: password")
    parser.add_argument("--smoke", action="store_true", help="فتح وإغلاق للتأكد من عمل الواجهة")
    parser.add_argument("--dump-layout", action="store_true", help="طباعة إحداثيات الحقول")
    parser.add_argument("--smoke-user", help="اختبار الواجهة: اسم المستخدم")
    parser.add_argument("--smoke-pass", help="اختبار الواجهة: كلمة المرور")
    parser.add_argument("--shot", help="حفظ صورة PNG للواجهة")
    parser.add_argument("--state", default="default",
                        choices=["default", "password", "error", "busy", "success"])
    parser.add_argument("--width", type=int, default=1600)
    parser.add_argument("--height", type=int, default=900)
    parser.add_argument("--rtl", action="store_true", help="فرض العربية RTL (تشخيص)")
    opts = parser.parse_args()

    if opts.check_user is not None:
        ok, message = check_credentials(opts.check_user, opts.check_password or "")
        if ok:
            print("AUTH OK")
        else:
            print(f"AUTH FAIL ({message})")
        return 0 if ok else 1

    if opts.rtl:
        Gtk.Widget.set_default_direction(Gtk.TextDirection.RTL)
    else:
        Gtk.Widget.set_default_direction(Gtk.TextDirection.LTR)

    app = GreeterApp(opts)
    return app.run([sys.argv[0]])


if __name__ == "__main__":
    sys.exit(main())
