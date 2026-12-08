# Yaqut OS — شاشة الترحيب

> **YAQUT OS** توزيعة مبنية على **أوبونتو 24.04 LTS (noble)**.

أول تطبيق فعلي بالهوية البصرية: نافذة GTK4 + libadwaita، عربية أولاً (RTL)،
وضع داكن افتراضي، بألوان ruby والذهب والفحم.

## التشغيل

```bash
cd yaqut/apps/yaqut-welcome
./run.sh                 # من صفحة البداية
./run.sh --goto 3        # ابدأ من صفحة التطبيقات (0..5)
./run.sh --ltr           # فرض الاتجاه اللاتيني (للتشخيص فقط)
```

> ملفات الخطوط مضمّنة في `assets/fonts/` وتُحمَّل عبر `fonts.conf` محلي
> (`FONTCONFIG_FILE`) — **لا تُثبَّت في النظام** ولا تُعدّل إعدادات المستخدم.

## الصفحات

| # | الصفحة | المحتوى |
|---|---|---|
| 0 | الترحيب | الشعار + الاسم + الإصدار 0.1 (Aqeeq) + نبذة |
| 1 | اللغة | العربية (افتراضي) أو English — تُترجم إلى `ar_SA` / `en_US` |
| 2 | لوحة المفاتيح | US · العربية · FR (مفاتيح تبديل) |
| 3 | التطبيقات | Brave · VLC · GIMP · Timeshift · أدوات المطورين · LibreOffice |
| 4 | المظهر | داكن/فاتح + لون التمييز (ruby/ذهبي) مع تغيير فوري |
| 5 | الانتهاء | ملخّص الاختيارات + زر البدء |

## سلوك التطبيق

- **غير مدمّر بالكامل:** عند الضغط على «ابدأ» تُطبع الاختيارات بصيغة JSON في
  الطرفية فقط، **ولا يُكتب أي ملف ولا يُعدّل أي إعداد** في هذه المرحلة.
  التطبيق الفعلي عند التغليف سيقرأ هذا الكائن ويطبّقه عبر `gsettings`/`apt`.
- الاتجاه RTL مفروض عبر `Gtk.Widget.set_default_direction()`، فلا يعتمد على لغة الجلسة.
- المظهر يُجرّب فوراً: `Adw.StyleManager` + فئة `light` على النافذة.
- اللون المميّز يُجرّب فوراً: فئة `accent-ruby` أو `accent-gold` على النافذة.
- الأزرار الأساسية تستخدم `.suggested-action` من libadwaita (بألوان YAQUT OS).

## المعاينات

`previews/` — صور حقيقية للنافذة (رسم offscreen عبر `Gtk.WidgetPaintable`
و`Gsk.Renderer`، ليست موك أب):

| الملف | الصفحة |
|---|---|
| `page-0.png` … `page-5.png` | الصفحات الست، الوضع الداكن |
| `light-0.png` | الترحيب، وضع فاتح + تمييز ذهبي |
| `light-4.png` | المظهر، وضع فاتح + تمييز ذهبي |
| `contact-sheet.png` | كل ما سبق في صورة واحدة |

## التثبيت عند التغليف (لاحقاً — لا يُنفَّذ الآن)

```bash
# البرنامج
sudo install -Dm755 main.py /usr/bin/yaqut-welcome
sudo install -Dm644 style.css /usr/share/yaqut/welcome/style.css
sudo install -Dm644 fonts.conf /usr/share/yaqut/welcome/fonts.conf
sudo cp -r assets /usr/share/yaqut/welcome/
# سطح المكتب
sudo install -Dm644 yaqut-welcome.desktop /usr/share/applications/yaqut-welcome.desktop
```

عند التغليف تُستبدل المسارات النسبية بمسارات `/usr/share/yaqut/welcome/`،
وتُثبَّت الخطوط نظامياً في `/usr/share/fonts/truetype/yaqut/` بدلاً من `fonts.conf`.

## التحقق

```bash
python3 -m py_compile main.py     # سلامة الصياغة
./run.sh --goto 4                 # تجربة المظهر
```

لا يتطلب التطبيق أكثر من `python3-gi` و`gir1.2-gtk-4.0` و`gir1.2-adw-1`
(كلها موجودة على أوبونتو 24.04 افتراضياً).
