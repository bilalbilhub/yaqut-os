# شاشة تسجيل الدخول — GDM

> **YAQUT OS** توزيعة مبنية على **أوبونتو 24.04 LTS (noble)**.

## الملفات ومسار التثبيت

| ملف التصميم | المسار داخل النظام |
|---|---|
| `background.png` (3840×2160) | `/usr/share/backgrounds/yaqut/gdm-background.png` |
| `logo.png` (350×72) | `/usr/share/yaqut/gdm/logo.png` |
| `avatar.png` (512) | `/usr/share/pixmaps/faces/yaqut.png` |
| `01-yaqut-gdm` | `/etc/dconf/db/gdm.d/01-yaqut-gdm` |

## كيف يعمل

- **الخلفية:** عبر مفتاح `org.gnome.desktop.background picture-uri` في قاعدة dconf الخاصة بـ GDM.
  لا يغيّر خلفية المستخدم بعد تسجيل الدخول.
- **الشعار:** مفتاح `org.gnome.login-screen logo` يقبل **مسار ملف**، ويعرضه GNOME
  في **أسفل منتصف الشاشة** بحجمه الطبيعي. لذلك `logo.png` مُصدَّر بدقة 350×72
  عمداً (لا يُكبَّر — التكبير في الإعداد سيجعله ضبابياً).
- **الصورة الرمزية:** تُستخدم كصورة افتراضية للحساب (تُربط لاحقاً في مرحلة التغليف
  عبر `/var/lib/AccountsService/users/<user>` أو قالب `/etc/skel`).
- **بدون CSS مخصص:** لم نلمس `gdm-theme.gresource` — هذا الجزء هشّ ويتأثر بتحديثات
  GNOME. الشكل (الحقول والأزرار) يبقى Adwaita الداكن، والهوية تأتي من الخلفية والشعار.
  الثيم الكامل للـShell يأتي في مرحلة M2 كحزمة منفصلة قابلة للرجوع.

## التثبيت والاختبار (لاحقاً، عند التغليف)

```bash
# 1) نسخ الملفات
sudo install -Dm644 background.png /usr/share/backgrounds/yaqut/gdm-background.png
sudo install -Dm644 logo.png       /usr/share/yaqut/gdm/logo.png
sudo install -Dm644 01-yaqut-gdm   /etc/dconf/db/gdm.d/01-yaqut-gdm

# 2) تحديث قاعدة dconf (بدون إعادة تشغيل)
sudo dconf update

# 3) معاينة فورية لشاشة الدخول
sudo gdm-screenshot --file=/tmp/gdm-preview.png   # يعمل من داخل جلسة GDM
```

> **تحذير:** `sudo systemctl restart gdm3` يُنهي جلستك الحالية فوراً.
> اختبر دائماً من جهاز افتراضي أو بعد حفظ العمل.

## الرجوع

```bash
sudo rm /etc/dconf/db/gdm.d/01-yaqut-gdm
sudo dconf update
sudo systemctl restart gdm3
```

## ملاحظات

- الخلفية داكنة مع «سكريم» مركزي خفيف لضمان قراءة حقول الدخول.
- الجوهرة الكبيرة على اليمين خارج مساحة نافذة الدخول (منتصف الشاشة).
- الشعار السفلي ذهبي على خلفية داكنة — تباين كافٍ دون مشاكل وصولية.
