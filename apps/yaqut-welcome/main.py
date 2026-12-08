#!/usr/bin/env python3
# ============================================================
#  Yaqut OS — شاشة الترحيب
#  GTK4 + libadwaita · عربي أولاً (RTL) · وضع داكن
#  معاينة تصميم — لا تثبّت شيئاً ولا تعدّل النظام.
# ============================================================
import argparse
import json
import os
import sys

# Bundled fonts (IBM Plex Sans Arabic + Cairo) are registered through a local
# fontconfig file so the preview looks like the final system without installing
# anything. Must be set before GTK/Pango initialise fontconfig.
_HERE_EARLY = os.path.dirname(os.path.abspath(__file__))
_FC = os.path.join(_HERE_EARLY, "fonts.conf")
if os.path.exists(_FC) and "FONTCONFIG_FILE" not in os.environ:
    os.environ["FONTCONFIG_FILE"] = _FC

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, Gio, GLib, Gtk  # noqa: E402

APP_ID = "com.yaqut.Welcome"
HERE = os.path.dirname(os.path.abspath(__file__))
# عند التثبيت: /usr/bin/yaqut-welcome + /usr/share/yaqut/welcome/
_DATA = os.environ.get("YAQUT_WELCOME_DATA", "/usr/share/yaqut/welcome")
DATA_DIR = _DATA if os.path.isdir(_DATA) else HERE
ASSETS = os.path.join(DATA_DIR, "assets")

VERSION = "0.1"
CODENAME = "Aqeeq"

PAGE_IDS = ["welcome", "language", "keyboard", "apps", "appearance", "finish"]


# ============================================================
#  الحالة (تُحفظ في الذاكرة فقط)
# ============================================================
class State:
    def __init__(self):
        self.language = "ar"
        self.keyboards = {"us": True, "ar": True, "fr": False}
        self.apps = {
            "brave": True,
            "vlc": True,
            "gimp": True,
            "timeshift": True,
            "devtools": True,
            "libreoffice": True,
        }
        self.appearance = "dark"
        self.accent = "ruby"

    def as_dict(self):
        return {
            "language": self.language,
            "language_locale": "ar_SA.UTF-8" if self.language == "ar" else "en_US.UTF-8",
            "language_list": "ar:en_US:en" if self.language == "ar" else "en_US:ar",
            "keyboards": [k for k, v in self.keyboards.items() if v],
            "apps": [k for k, v in self.apps.items() if v],
            "appearance": self.appearance,
            "accent": self.accent,
        }


# ============================================================
#  عناصر مساعدة
# ============================================================
def hero_logo(pixel_size=132):
    img = Gtk.Image.new_from_file(os.path.join(ASSETS, "logo.png"))
    img.set_pixel_size(pixel_size)
    img.add_css_class("hero-logo")
    return img


def title_label(text, css="hero-title"):
    lbl = Gtk.Label(label=text)
    lbl.add_css_class(css)
    lbl.set_wrap(True)
    lbl.set_justify(Gtk.Justification.CENTER)
    return lbl


def sub_label(text, css="hero-sub"):
    lbl = Gtk.Label(label=text)
    lbl.add_css_class(css)
    lbl.set_wrap(True)
    lbl.set_justify(Gtk.Justification.CENTER)
    return lbl


def pill(text, css="pill"):
    lbl = Gtk.Label(label=text)
    lbl.add_css_class(css)
    return lbl


def switch_row(group, title, subtitle, active, on_toggle):
    row = Adw.SwitchRow(title=title, subtitle=subtitle)
    row.set_active(active)
    row.connect("notify::active", lambda r, _p: on_toggle(r.get_active()))
    group.add(row)
    return row


# ============================================================
#  النافذة
# ============================================================
class WelcomeWindow(Adw.ApplicationWindow):
    def __init__(self, app, state, start_page=0):
        super().__init__(application=app)
        self.state = state
        self.index = max(0, min(start_page, len(PAGE_IDS) - 1))

        self.set_default_size(940, 660)
        self.set_size_request(760, 580)
        self.add_css_class("yaqut-window")
        self.set_title("Yaqut OS — Welcome")

        self.toast_overlay = Adw.ToastOverlay()
        self.toolbar = Adw.ToolbarView()
        self.toast_overlay.set_child(self.toolbar)
        self.set_content(self.toast_overlay)

        header = Adw.HeaderBar()
        header.add_css_class("flat")
        self.window_title = Adw.WindowTitle(
            title="Set up YAQUT OS", subtitle="A few quick steps before you begin"
        )
        header.set_title_widget(self.window_title)
        self.toolbar.add_top_bar(header)

        self.stack = Gtk.Stack()
        self.stack.set_transition_type(Gtk.StackTransitionType.SLIDE_LEFT_RIGHT)
        self.stack.set_transition_duration(240)
        self.stack.set_vexpand(True)
        self.toolbar.set_content(self.stack)

        for pid in PAGE_IDS:
            self.stack.add_named(self._build_page(pid), pid)

        self._build_nav()
        self.add_css_class("accent-" + self.state.accent)
        self._goto(self.index, animate=False)
        self._apply_color_scheme()

    # --------------------------------------------------------
    def _build_page(self, pid):
        builder = getattr(self, "_page_" + pid)
        return builder()

    # -- 1) الترحيب ------------------------------------------
    def _page_welcome(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        box.set_valign(Gtk.Align.CENTER)
        box.set_halign(Gtk.Align.CENTER)
        box.set_margin_top(36)
        box.set_margin_bottom(36)
        box.set_margin_start(48)
        box.set_margin_end(48)

        box.append(hero_logo(140))
        box.append(self._spacer(14))
        box.append(title_label("Welcome to YAQUT OS"))
        box.append(sub_label("نظام عربي أنيق، سريع وآمن — مبني على أوبونتو 24.04 LTS"))
        box.append(self._spacer(6))

        badges = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        badges.set_halign(Gtk.Align.CENTER)
        badges.append(pill("الإصدار %s" % VERSION))
        badges.append(pill("Aqeeq"))
        badges.append(pill("عربي أولاً"))
        box.append(badges)

        box.append(self._spacer(18))
        note = sub_label(
            "ستساعدك هذه الخطوات على ضبط اللغة ولوحة المفاتيح والتطبيقات المفضّلة "
            "ومظهر النظام. تستغرق أقل من دقيقة، ويمكنك تخطّيها في أي وقت.",
            css="hero-body",
        )
        note.set_max_width_chars(54)
        box.append(note)

        scroller = Gtk.ScrolledWindow()
        scroller.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroller.set_child(box)
        return scroller

    # -- 2) اللغة --------------------------------------------
    def _page_language(self):
        page = Adw.PreferencesPage()
        group = Adw.PreferencesGroup(
            title="لغة النظام",
            description="ستُستخدم في الواجهة والرسائل والتاريخ والصيغ الرقمية. "
            "يمكنك تغييرها لاحقاً من الإعدادات.",
        )

        self._lang_icons = {}
        opts = [
            ("ar", "العربية", "الافتراضي — الواجهة والأرقام بالعربية (ar_SA)"),
            ("en", "English", "Secondary — English interface (en_US)"),
        ]
        for code, name, desc in opts:
            row = Adw.ActionRow(title=name, subtitle=desc)
            icon = Gtk.Image.new_from_icon_name("object-select-symbolic")
            icon.add_css_class("lang-check")
            icon.set_valign(Gtk.Align.CENTER)
            row.add_suffix(icon)
            row.set_activatable(True)
            row.connect("activated", lambda _r, c=code: self._set_language(c))
            self._lang_icons[code] = icon
            group.add(row)
        page.add(group)
        self._sync_lang_icons()
        return page

    def _sync_lang_icons(self):
        for c, icon in self._lang_icons.items():
            icon.set_visible(c == self.state.language)

    def _set_language(self, code):
        self.state.language = code
        self._sync_lang_icons()

    # -- 3) لوحة المفاتيح ------------------------------------
    def _page_keyboard(self):
        page = Adw.PreferencesPage()
        group = Adw.PreferencesGroup(
            title="تخطيطات لوحة المفاتيح",
            description="اختر التخطيطات التي تريد تفعيلها. يمكنك التبديل بينها "
            "باختصار Super + Space.",
        )
        items = [
            ("us", "الإنجليزية (US)", "التخطيط الأكثر شيوعاً للكتابة اللاتينية."),
            ("ar", "العربية", "تخطيط عربي قياسي مع دعم التشكيل."),
            ("fr", "الفرنسية (AZERTY)", "اختياري — تخطيط فرنسي."),
        ]
        for code, name, desc in items:
            switch_row(
                group,
                name,
                desc,
                self.state.keyboards[code],
                lambda v, c=code: self.state.keyboards.__setitem__(c, v),
            )
        page.add(group)
        return page

    # -- 4) التطبيقات ----------------------------------------
    def _page_apps(self):
        page = Adw.PreferencesPage()
        group = Adw.PreferencesGroup(
            title="التطبيقات الافتراضية",
            description="تُثبّت هذه التطبيقات عند أول إعداد. الباقي يمكنك إضافته "
            "لاحقاً من متجر البرامج.",
        )
        items = [
            ("brave", "Brave", "متصفح سريع مع حجب إعلانات مدمج."),
            ("vlc", "VLC", "مشغّل وسائط يعمل مع كل الصيغ."),
            ("gimp", "GIMP", "تحرير الصور والرسوميات."),
            ("timeshift", "Timeshift", "نسخ احتياطي للنظام واستعادته."),
            ("devtools", "أدوات المطورين", "Git وأدوات البناء وPython."),
            ("libreoffice", "LibreOffice", "حزمة مكتبية كاملة (اختياري)."),
        ]
        for code, name, desc in items:
            switch_row(
                group,
                name,
                desc,
                self.state.apps[code],
                lambda v, c=code: self.state.apps.__setitem__(c, v),
            )
        page.add(group)

        note = Adw.PreferencesGroup()
        info = Adw.ActionRow(
            title="تنظيف تلقائي",
            subtitle="تُزال التطبيقات التعريفية والخدمات غير الضرورية تلقائياً.",
        )
        info.add_prefix(Gtk.Image.new_from_icon_name("edit-clear-symbolic"))
        note.add(info)
        page.add(note)
        return page

    # -- 5) المظهر -------------------------------------------
    def _page_appearance(self):
        page = Adw.PreferencesPage()

        g1 = Adw.PreferencesGroup(
            title="نمط الواجهة", description="الافتراضي داكن فخم، ويمكن التبديل لاحقاً."
        )
        self._dark_btn = Gtk.ToggleButton(label="داكن")
        self._light_btn = Gtk.ToggleButton(label="فاتح")
        self._dark_btn.set_group(self._light_btn)
        self._dark_btn.set_active(self.state.appearance == "dark")
        self._light_btn.set_active(self.state.appearance == "light")
        for btn, mode in ((self._dark_btn, "dark"), (self._light_btn, "light")):
            btn.connect("toggled", lambda b, m=mode: b.get_active() and self._set_appearance(m))
        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        box.add_css_class("linked")
        box.append(self._dark_btn)
        box.append(self._light_btn)
        row = Adw.ActionRow(title="الوضع", subtitle="داكن / فاتح")
        row.add_suffix(box)
        row.set_activatable(False)
        g1.add(row)
        page.add(g1)

        g2 = Adw.PreferencesGroup(
            title="اللون المميّز", description="يُستخدم في الأزرار والتحديد والعناصر النشطة."
        )
        self._acc_btns = {}
        accbox = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        first = None
        for code, name, css in (
            ("ruby", "Ruby", "swatch-ruby"),
            ("gold", "ذهبي", "swatch-gold"),
        ):
            btn = Gtk.ToggleButton()
            btn.add_css_class("swatch")
            btn.add_css_class(css)
            btn.set_tooltip_text(name)
            btn.set_active(self.state.accent == code)
            btn.connect("toggled", lambda b, c=code: b.get_active() and self._set_accent(c))
            if first is not None:
                btn.set_group(first)
            else:
                first = btn
            self._acc_btns[code] = btn
            accbox.append(btn)
        arow = Adw.ActionRow(title="لون التمييز", subtitle="Ruby · Gold")
        arow.add_suffix(accbox)
        arow.set_activatable(False)
        g2.add(arow)
        page.add(g2)

        g3 = Adw.PreferencesGroup(title="معاينة")
        prev = Adw.ActionRow(
            title="بطاقة نموذجية",
            subtitle="هكذا تبدو العناصر بلون التمييز المختار.",
        )
        sample = Gtk.Button(label="زر أساسي")
        sample.add_css_class("suggested-action")
        sample.set_valign(Gtk.Align.CENTER)
        prev.add_suffix(sample)
        prev.set_activatable(False)
        g3.add(prev)
        page.add(g3)
        return page

    def _set_appearance(self, mode):
        self.state.appearance = mode
        self._apply_color_scheme()

    def _set_accent(self, code):
        self.state.accent = code
        for c, btn in self._acc_btns.items():
            btn.set_active(c == code)
        for c in ("ruby", "gold"):
            self.remove_css_class("accent-" + c)
        self.add_css_class("accent-" + code)

    # -- 6) الانتهاء -----------------------------------------
    def _page_finish(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        box.set_valign(Gtk.Align.CENTER)
        box.set_halign(Gtk.Align.CENTER)
        box.set_margin_top(30)
        box.set_margin_bottom(30)
        box.set_margin_start(48)
        box.set_margin_end(48)

        box.append(hero_logo(96))
        box.append(self._spacer(12))
        box.append(title_label("كل شيء جاهز"))
        box.append(sub_label("Review your choices, then start your journey with YAQUT OS."))
        box.append(self._spacer(16))

        self._summary_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        self._summary_box.add_css_class("summary-card")
        self._summary_box.set_halign(Gtk.Align.FILL)
        box.append(self._summary_box)

        box.append(self._spacer(18))
        start = Gtk.Button(label="Start using YAQUT OS")
        start.add_css_class("suggested-action")
        start.add_css_class("start-button")
        start.set_halign(Gtk.Align.CENTER)
        start.connect("clicked", self._on_finish)
        box.append(start)

        scroller = Gtk.ScrolledWindow()
        scroller.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroller.set_child(box)
        return scroller

    def _refresh_summary(self):
        while self._summary_box.get_first_child():
            self._summary_box.remove(self._summary_box.get_first_child())
        st = self.state
        lang = "العربية (ar_SA)" if st.language == "ar" else "English (en_US)"
        kb = " · ".join(k for k, v in st.keyboards.items() if v) or "—"
        apps = [k for k, v in st.apps.items() if v]
        app_names = {
            "brave": "Brave",
            "vlc": "VLC",
            "gimp": "GIMP",
            "timeshift": "Timeshift",
            "devtools": "أدوات المطورين",
            "libreoffice": "LibreOffice",
        }
        rows = [
            ("اللغة", lang),
            ("لوحة المفاتيح", kb),
            ("التطبيقات", " · ".join(app_names[a] for a in apps) or "لا شيء"),
            ("المظهر", "داكن" if st.appearance == "dark" else "فاتح"),
            ("اللون المميّز", "Ruby" if st.accent == "ruby" else "Gold"),
        ]
        for k, v in rows:
            line = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            key = Gtk.Label(label=k, xalign=0.0)
            key.add_css_class("summary-key")
            key.set_hexpand(False)
            val = Gtk.Label(label=v, xalign=1.0)
            val.add_css_class("summary-val")
            val.set_hexpand(True)
            val.set_wrap(True)
            val.set_justify(Gtk.Justification.RIGHT)
            line.append(key)
            line.append(val)
            self._summary_box.append(line)

    def _on_finish(self, _btn):
        data = self.state.as_dict()
        print(json.dumps(data, ensure_ascii=False, indent=2), flush=True)
        toast = Adw.Toast(title="تم حفظ اختياراتك (معاينة فقط — لا تغيير للنظام)")
        toast.set_timeout(3)
        self.toast_overlay.add_toast(toast)

    # --------------------------------------------------------
    def _spacer(self, px):
        s = Gtk.Box()
        s.set_size_request(-1, px)
        return s

    def _build_nav(self):
        bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        bar.add_css_class("nav-bar")
        bar.set_margin_top(10)
        bar.set_margin_bottom(12)
        bar.set_margin_start(20)
        bar.set_margin_end(20)

        self.back_btn = Gtk.Button(label="السابق")
        self.back_btn.add_css_class("flat")
        self.back_btn.connect("clicked", lambda _b: self._back())
        bar.append(self.back_btn)

        self.dots = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=7)
        self.dots.set_halign(Gtk.Align.CENTER)
        self.dots.set_hexpand(True)
        self.dot_widgets = []
        for _ in PAGE_IDS:
            d = Gtk.Box()
            d.add_css_class("page-dot")
            d.set_size_request(8, 8)
            self.dots.append(d)
            self.dot_widgets.append(d)
        bar.append(self.dots)

        self.skip_btn = Gtk.Button(label="تخطّي")
        self.skip_btn.add_css_class("flat")
        self.skip_btn.add_css_class("skip-btn")
        self.skip_btn.connect("clicked", lambda _b: self._goto(len(PAGE_IDS) - 1))
        bar.append(self.skip_btn)

        self.next_btn = Gtk.Button(label="التالي")
        self.next_btn.add_css_class("suggested-action")
        self.next_btn.add_css_class("next-btn")
        self.next_btn.connect("clicked", lambda _b: self._next())
        bar.append(self.next_btn)

        self.toolbar.add_bottom_bar(bar)

    def _next(self):
        if self.index < len(PAGE_IDS) - 1:
            self._goto(self.index + 1)
        else:
            self._on_finish(self.next_btn)

    def _back(self):
        if self.index > 0:
            self._goto(self.index - 1)

    def _goto(self, index, animate=True):
        self.index = index
        pid = PAGE_IDS[index]
        if not animate:
            self.stack.set_transition_type(Gtk.StackTransitionType.NONE)
        self.stack.set_visible_child_name(pid)
        if not animate:
            self.stack.set_transition_type(Gtk.StackTransitionType.SLIDE_LEFT_RIGHT)

        for i, d in enumerate(self.dot_widgets):
            if i == index:
                d.add_css_class("active")
                d.set_size_request(22, 8)
            else:
                d.remove_css_class("active")
                d.set_size_request(8, 8)

        self.back_btn.set_sensitive(index > 0)
        self.back_btn.set_visible(index > 0)
        self.skip_btn.set_visible(index < len(PAGE_IDS) - 1)
        if index == len(PAGE_IDS) - 1:
            self.next_btn.set_label("تم")
            self._refresh_summary()
        else:
            self.next_btn.set_label("التالي")

    def _apply_color_scheme(self):
        sm = Adw.StyleManager.get_default()
        if self.state.appearance == "dark":
            sm.set_color_scheme(Adw.ColorScheme.FORCE_DARK)
            self.remove_css_class("light")
        else:
            sm.set_color_scheme(Adw.ColorScheme.FORCE_LIGHT)
            self.add_css_class("light")


# ============================================================
#  التطبيق
# ============================================================
class WelcomeApp(Adw.Application):
    def __init__(self, state, start_page):
        super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.DEFAULT_FLAGS)
        self.state = state
        self.start_page = start_page
        self.win = None

    def do_startup(self):
        Adw.Application.do_startup(self)
        Gtk.Widget.set_default_direction(Gtk.TextDirection.RTL)

        provider = Gtk.CssProvider()
        provider.load_from_path(os.path.join(DATA_DIR, "style.css"))
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

    def do_activate(self):
        sm = Adw.StyleManager.get_default()
        sm.set_color_scheme(Adw.ColorScheme.FORCE_DARK)
        if self.win is None:
            self.win = WelcomeWindow(self, self.state, self.start_page)
        self.win.present()


def main():
    parser = argparse.ArgumentParser(description="Yaqut OS welcome screen (design preview)")
    parser.add_argument("--goto", type=int, default=0, help="start at page index (0-5)")
    parser.add_argument("--ltr", action="store_true", help="force LTR (debug)")
    args = parser.parse_args()

    if args.ltr:
        # يُطبّق قبل إنشاء التطبيق عبر متغيّر بيئة GTK
        os.environ["GTK_TEXT_DIRECTION"] = "ltr"

    app = WelcomeApp(State(), args.goto)
    return app.run([sys.argv[0]])


if __name__ == "__main__":
    sys.exit(main())
