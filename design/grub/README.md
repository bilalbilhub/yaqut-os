# Yaqut OS — قائمة إقلاع GRUB

> **YAQUT OS** توزيعة مبنية على **أوبونتو 24.04 LTS (noble)**.

ثيم GRUB كامل بالهوية: خلفية فحمية بجوهرة ruby، شعار YAQUT OS أعلى اليسار،
وقائمة إقلاع على اليسار بتمييز ذهبي، وشريط مهلة رفيع أعلى الشاشة.

## الملفات

| الملف | الوظيفة |
|---|---|
| `theme/theme.txt` | تعريف الثيم (تخطيط، خطوط، ألوان) |
| `theme/background.png` | خلفية 1920×1080 |
| `theme/logo.png` | YAQUT OS ذهبي (1078×222، ضِعف الحجم لوضوح 4K) |
| `theme/select_{w,c,e}.png` | شرائح تحديد العنصر (شريط ذهبي + جسم ruby شفاف) |
| `theme/bar_*.png` · `theme/bar_hl_*.png` | شريط المهلة (خلفية + تعبئة ذهبية) |
| `theme/fonts/noto-sans-{16,22}.pf2` | خطوط GRUB مولّدة بـ`grub-mkfont` |
| `grub.cfg.live` | `grub.cfg` الكامل للفلاشة/الـISO |
| `09_yaqut_theme` | سكربت `/etc/grub.d/` للنظام المثبَّت |
| `preview-grub.png` | معاينة الشاشة |

## لماذا النص إنجليزي؟

GRUB لا يدعم تشكيل العربية (Arabic shaping) — سيعرض الحروف منفصلة ومعكوسة.
لذلك نصوص القائمة بالإنجليزية، تماماً كشاشة الإقلاع Plymouth. العربية تظهر
بكامل جودتها بعد الإقلاع (GDM + سطح المكتب).

## التخطيط

```
┌────────────────────────────── شريط مهلة 4px (ذهبي) ──────────────────────────────┐
│  YAQUT OS                                                                        │
│  Yaqut OS 0.1 · Aqeeq                                                            │
│                                                                                  │
│  ▐ Try or install Yaqut OS                    (تحديد: ذهبي على ruby)           │
│    Try or install Yaqut OS (safe graphics)                                       │
│    UEFI Firmware Settings                                                        │
│    Power Off                                                                     │
│                                                                                  │
│  Up / Down = select · Enter = boot                                               │
└──────────────────────────────────────────────────────────────────────────────────┘
```

- **الخلفية:** تدرّج فحمي + شبكة سداسية خفيفة + توهّج ruby/ذهبي + تعتيم يسار
  القائمة لضمان قراءة النص.
- **المدخلات:** نسخة عادية، ونسخة `safe graphics` (بـ`nomodeset`)، وإعدادات
  UEFI (في وضع EFI فقط)، وإيقاف التشغيل.
- **المهلة:** 10 ثوانٍ مع شريط تقدّم أعلى الشاشة.
- **بدون أيقونات:** `icon_width = 0` — التصميم نظيف بلا أيقونات نظام قديمة.

## داخل الفلاشة / ISO

```bash
# 1) الثيم إلى الـISO
sudo cp -r theme /media/$USER/USBFLASH/boot/grub/themes/yaqut

# 2) استبدال قائمة الإقلاع
sudo cp grub.cfg.live /media/$USER/USBFLASH/boot/grub/grub.cfg

# 3) لا حاجة لإعادة بناء squashfs — GRUB يقرأ من القسم مباشرة
```

المسارات في `grub.cfg.live` هي `/boot/grub/themes/yaqut/...` وهي الصحيحة
بالنسبة لجذر الـISO. الوحدات المطلوبة (`png`, `gfxmenu`, `gfxterm`) مضمنة
في GRUB الخاص بالفلاشة.

## النظام المثبَّت

```bash
# الثيم + الخطوط
sudo cp -r theme /boot/grub/themes/yaqut

# سكربت يضيف loadfont + theme إلى grub.cfg المولَّد
sudo install -Dm755 09_yaqut_theme /etc/grub.d/09_yaqut_theme
sudo update-grub
```

الإصدار المولَّد يستخدم `$prefix/themes/yaqut/...` بدل المسار المطلق، وهو
الأصح في النظام المثبَّت.

## الرجوع

```bash
sudo rm -rf /boot/grub/themes/yaqut
sudo rm -f  /etc/grub.d/09_yaqut_theme
sudo update-grub
```

## ملاحظات

- `theme.txt` يستخدم `select_{w,c,e}.png` فقط (شرائح أفقية ثلاثية) — نفس أسلوب
  الثيمات الشائعة، وGRUB يتعامل مع غياب الشرائح الرأسية بأمان.
- الخطوط مولّدة من `Noto Sans Regular` (لاتيني) بحجمين 22 و16، وهي كافية
  لكل نصوص القائمة الإنجليزية.
- شريط المهلة `bar_*.png` صور 1×1 صلبة تُمطّ فتصبح شريطاً نظيفاً بأي دقة.
- متغيّر النص `Yaqut OS 0.1 · Aqeeq` يُحدَّث من `config.env` عند التغليف.
