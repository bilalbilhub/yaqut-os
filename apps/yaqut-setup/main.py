#!/usr/bin/env python3
# ============================================================
#  YAQUT OS — First boot setup
#  Welcome -> Mandatory Wi-Fi -> handoff
#  GTK4, English UI (YAQUT OS branding), no Arabic name text.
# ============================================================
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
DATA_DIR = os.environ.get("YAQUT_SETUP_DATA", HERE)
ASSETS = os.path.join(DATA_DIR, "assets")


def run(cmd, timeout=25):
    p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       text=True, timeout=timeout)
    return p.returncode, p.stdout.strip()


def nmcli(*args, timeout=25):
    return run(["nmcli", *args], timeout=timeout)


class SetupWindow(Gtk.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app)
        self.set_title("YAQUT OS Setup")
        self.set_decorated(False)
        self.fullscreen()
        self.selected_ssid = None
        self.selected_secured = True
        self.busy = False
        self.dialog_connect_btn = None
        self.dialog_status = None

        css = Gtk.CssProvider()
        css.load_from_path(os.path.join(DATA_DIR, "style.css"))
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

        overlay = Gtk.Overlay()
        wall = "/usr/share/backgrounds/yaqut/yaqut-wallpaper-01.png"
        pic_path = wall if os.path.exists(wall) else os.path.join(ASSETS, "background.png")
        if os.path.exists(pic_path):
            pic = Gtk.Picture.new_for_filename(pic_path)
            pic.set_content_fit(Gtk.ContentFit.COVER)
            pic.set_hexpand(True); pic.set_vexpand(True)
            overlay.set_child(pic)
        else:
            bg = Gtk.Box(); bg.add_css_class("wallpaper-fallback"); overlay.set_child(bg)

        scrim = Gtk.Box(); scrim.add_css_class("scrim"); overlay.add_overlay(scrim)

        center = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        center.set_halign(Gtk.Align.CENTER); center.set_valign(Gtk.Align.CENTER)
        center.add_css_class("content")

        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        card.add_css_class("card"); card.set_size_request(560, -1)

        logo_path = os.path.join(ASSETS, "logo.png")
        if os.path.exists(logo_path):
            logo = Gtk.Image.new_from_file(logo_path)
            logo.set_pixel_size(64); logo.add_css_class("logo")
            card.append(logo)

        self.title = Gtk.Label(label="Welcome to YAQUT OS")
        self.title.add_css_class("title"); card.append(self.title)
        self.subtitle = Gtk.Label(label="Connect to the internet to continue setup.")
        self.subtitle.add_css_class("subtitle"); self.subtitle.set_wrap(True)
        card.append(self.subtitle)

        self.stack = Gtk.Stack()
        self.stack.set_transition_type(Gtk.StackTransitionType.SLIDE_LEFT_RIGHT)
        self.stack.set_transition_duration(220)
        self.stack.add_named(self._build_welcome(), "welcome")
        self.stack.add_named(self._build_wifi(), "wifi")
        card.append(self.stack)

        center.append(card)
        overlay.add_overlay(center)
        self.set_child(overlay)
        self.stack.set_visible_child_name("welcome")

    def _build_welcome(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        msg = Gtk.Label(label="YAQUT OS needs an internet connection for setup and updates.")
        msg.set_wrap(True); msg.add_css_class("body"); box.append(msg)
        btn = Gtk.Button(label="Continue")
        btn.add_css_class("primary"); btn.connect("clicked", self._go_wifi)
        box.append(btn)
        return box

    def _build_wifi(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)

        list_frame = Gtk.Frame(); list_frame.add_css_class("list-frame")
        sc = Gtk.ScrolledWindow(); sc.set_min_content_height(220); sc.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        self.listbox = Gtk.ListBox(); self.listbox.set_selection_mode(Gtk.SelectionMode.SINGLE)
        self.listbox.add_css_class("wifi-list")
        self.listbox.connect("row-selected", self._on_select)
        sc.set_child(self.listbox); list_frame.set_child(sc)
        box.append(list_frame)

        self.status = Gtk.Label(label="Select a Wi-Fi network, then press Next.")
        self.status.set_xalign(0); self.status.set_wrap(True); self.status.add_css_class("status")
        box.append(self.status)

        actions = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        actions.set_halign(Gtk.Align.FILL)
        refresh = Gtk.Button(label="Refresh")
        refresh.add_css_class("secondary"); refresh.connect("clicked", lambda *_: self.load_networks())
        actions.append(refresh)
        spacer = Gtk.Box(); spacer.set_hexpand(True); actions.append(spacer)
        self.next_btn = Gtk.Button(label="Next")
        self.next_btn.add_css_class("primary")
        self.next_btn.connect("clicked", lambda *_: self.open_password_dialog())
        actions.append(self.next_btn)
        box.append(actions)

        return box

    def _go_wifi(self, *_):
        self.stack.set_visible_child_name("wifi")
        self.title.set_text("Connect to Wi-Fi")
        self.subtitle.set_text("Internet is required to continue.")
        self.load_networks()

    def load_networks(self):
        for row in list(self.listbox):
            self.listbox.remove(row)
        self.status.set_text("Scanning for networks...")
        threading.Thread(target=self._scan_worker, daemon=True).start()

    def _scan_worker(self):
        # trigger rescan (best effort)
        nmcli("device", "wifi", "rescan", timeout=15)
        rc, out = nmcli("-t", "-f", "IN-USE,SSID,SECURITY,SIGNAL", "device", "wifi", "list", "--rescan", "no", timeout=15)
        nets = []
        seen = set()
        for line in out.splitlines():
            # IN-USE:SSID:SECURITY:SIGNAL (SSID may be empty)
            parts = line.split(":")
            if len(parts) < 4:
                continue
            inuse = parts[0].strip() == "*"
            signal = parts[-1].strip()
            security = parts[-2].strip()
            ssid = ":".join(parts[1:-2]).strip()
            if not ssid or ssid in seen:
                continue
            seen.add(ssid)
            nets.append({"ssid": ssid, "security": security, "signal": signal, "inuse": inuse})
        GLib.idle_add(self._fill_networks, nets, rc, out)

    def _fill_networks(self, nets, rc, out):
        for row in list(self.listbox):
            self.listbox.remove(row)
        if not shutil.which("nmcli"):
            self.status.set_text("NetworkManager (nmcli) is not available on this system.")
            return False
        if not nets:
            self.status.set_text("No Wi-Fi networks found. Turn Wi-Fi on, then press Refresh.")
            return False
        for n in sorted(nets, key=lambda x: int(x["signal"] or 0), reverse=True):
            row = Gtk.ListBoxRow()
            row.ssid = n["ssid"]
            row.security = n["security"]
            h = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
            h.set_margin_top(10); h.set_margin_bottom(10); h.set_margin_start(10); h.set_margin_end(10)
            name = Gtk.Label(label=n["ssid"]); name.set_xalign(0); name.set_hexpand(True)
            h.append(name)
            sec = Gtk.Label(label=("Secured" if n["security"] and n["security"] != "--" else "Open"))
            sec.add_css_class("dim"); h.append(sec)
            sig = Gtk.Label(label=f"{n['signal']}%"); sig.add_css_class("dim"); h.append(sig)
            row.set_child(h)
            self.listbox.append(row)
            if n["inuse"]:
                self.listbox.select_row(row)
        self.status.set_text("Select a network, enter password, then press Connect.")
        return False

    def _on_select(self, _lb, row):
        if not row:
            return
        self.selected_ssid = row.ssid
        self.selected_secured = bool(row.security and row.security != "--")
        self.status.set_text(f"Selected: {self.selected_ssid}")

    def _set_busy(self, busy, msg=None):
        self.busy = busy
        if hasattr(self, "next_btn"):
            self.next_btn.set_sensitive(not busy)
        if hasattr(self, "dialog_connect_btn"):
            self.dialog_connect_btn.set_sensitive(not busy)
            self.dialog_connect_btn.set_label("Connecting..." if busy else "Connect")
        if msg:
            self.status.set_text(msg)

    def open_password_dialog(self):
        if self.busy:
            return
        row = self.listbox.get_selected_row()
        if not row:
            self.status.set_text("Please select a Wi-Fi network first.")
            return
        ssid = row.ssid
        secured = bool(getattr(row, "security", "") and row.security != "--")
        if not secured:
            self._set_busy(True, f"Connecting to {ssid}...")
            threading.Thread(target=self._connect_worker, args=(ssid, "", False), daemon=True).start()
            return

        dialog = Gtk.Window(transient_for=self, modal=True)
        dialog.set_title("Wi-Fi Password")
        dialog.set_default_size(420, 180)
        dialog.set_resizable(False)
        dialog.add_css_class("pass-dialog")

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        box.set_margin_top(20); box.set_margin_bottom(20); box.set_margin_start(20); box.set_margin_end(20)
        lbl = Gtk.Label(label=f"Enter password for \"{ssid}\"")
        lbl.set_xalign(0); lbl.add_css_class("body"); box.append(lbl)

        entry = Gtk.PasswordEntry()
        entry.set_placeholder_text("Wi-Fi password")
        entry.set_show_peek_icon(True)
        entry.add_css_class("field")
        box.append(entry)

        self.dialog_status = Gtk.Label(label="")
        self.dialog_status.set_xalign(0); self.dialog_status.add_css_class("status")
        box.append(self.dialog_status)

        actions = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        spacer = Gtk.Box(); spacer.set_hexpand(True); actions.append(spacer)
        cancel = Gtk.Button(label="Cancel"); cancel.add_css_class("secondary")
        cancel.connect("clicked", lambda *_: dialog.close())
        actions.append(cancel)
        connect = Gtk.Button(label="Connect"); connect.add_css_class("primary")
        self.dialog_connect_btn = connect
        actions.append(connect)
        box.append(actions)

        def do_connect(*_):
            password = entry.get_text() or ""
            if len(password) < 1:
                self.dialog_status.set_text("Enter the Wi-Fi password.")
                return
            self._set_busy(True, f"Connecting to {ssid}...")
            self.dialog_status.set_text("Connecting...")
            threading.Thread(target=self._connect_worker, args=(ssid, password, True, dialog), daemon=True).start()

        connect.connect("clicked", do_connect)
        entry.connect("activate", do_connect)
        dialog.set_child(box)
        dialog.present()
        entry.grab_focus()

    def _connect_worker(self, ssid, password, secured, dialog=None):
        # try connect
        if secured:
            rc, out = nmcli("device", "wifi", "connect", ssid, "password", password, timeout=35)
        else:
            rc, out = nmcli("device", "wifi", "connect", ssid, timeout=35)
        ok = False
        msg = out
        if rc == 0:
            rc2, _ = run(["nmcli", "-t", "-f", "STATE", "general"], timeout=10)
            rc3, _ = run(["ping", "-c", "1", "-W", "3", "1.1.1.1"], timeout=10)
            ok = (rc3 == 0) or (rc2 == 0)
            msg = "Connected." if ok else "Connected to Wi-Fi, but internet is not reachable yet."
        GLib.idle_add(self._connect_done, ok, ssid, msg, dialog)

    def _connect_done(self, ok, ssid, msg, dialog=None):
        self._set_busy(False)
        if ok:
            self.status.set_text(f"Connected to {ssid}.")
            if dialog:
                try: dialog.close()
                except Exception: pass
            self.title.set_text("You're connected")
            self.subtitle.set_text("Starting YAQUT OS setup...")
            GLib.timeout_add(900, self._finish)
        else:
            low = (msg or "").lower()
            if "secrets were required" in low or "password" in low or "no secrets" in low:
                err = "Wrong password. Please try again."
            else:
                err = (msg or "Connection failed.")[:300]
            self.status.set_text(err)
            if dialog and hasattr(self, "dialog_status"):
                self.dialog_status.set_text(err)
        return False

    def _finish(self):
        # mark as done and quit; outer service decides next step
        state_dir = os.path.expanduser("~/.config/yaqut")
        os.makedirs(state_dir, exist_ok=True)
        with open(os.path.join(state_dir, "setup-done"), "w", encoding="utf-8") as f:
            f.write("ok\n")
        # optional: pull/install from configured YAQUT repo after Wi-Fi is up
        hook = "/usr/lib/yaqut/setup/post-connect.sh"
        if os.path.exists(hook):
            self.title.set_text("Preparing YAQUT OS")
            self.subtitle.set_text("Downloading required components...")
            self.status.set_text("Connected. Please wait...")
            threading.Thread(target=self._run_hook, args=(hook,), daemon=True).start()
            return False
        print(json.dumps({"event": "setup-complete"}), flush=True)
        self.get_application().quit()
        return False

    def _run_hook(self, hook):
        rc, out = run(["/bin/bash", hook], timeout=1800)
        GLib.idle_add(self._hook_done, rc, out)

    def _hook_done(self, rc, out):
        if rc != 0:
            # don't block forever; allow user to continue
            self.status.set_text("Setup download had an issue. You can continue.")
            print(out, file=sys.stderr)
        print(json.dumps({"event": "setup-complete", "hook_rc": rc}), flush=True)
        self.get_application().quit()
        return False


class SetupApp(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="com.yaqut.Setup")

    def do_activate(self):
        win = SetupWindow(self)
        win.present()


def main():
    state = os.path.expanduser("~/.config/yaqut/setup-done")
    if os.path.exists(state) and "--force" not in sys.argv:
        print("yaqut-setup: already completed")
        return 0
    Gtk.Widget.set_default_direction(Gtk.TextDirection.LTR)
    app = SetupApp()
    return app.run([sys.argv[0]])


if __name__ == "__main__":
    raise SystemExit(main())
