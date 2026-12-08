# Yaqut OS

> توزيعة لينكس ثنائية اللغة (عربي/إنجليزي)، مبنية على **أوبونتو 24.04 LTS (noble)**.

## الحالة الحالية

نحن في مرحلة **تجميع حزم الهوية واختبارها** (قبل بناء ISO). ما أُنجز:

| # | المكوّن | الملفات | الحالة |
|---|---|---|---|
| 1 | الإعدادات المركزية | `config.env` | ✅ |
| 2 | الشعار والخلفية | `design/logo/` · `design/wallpapers/` | ✅ |
| 3 | شاشة الإقلاع (Plymouth) | `design/plymouth/` | ✅ |
| 4 | شاشة الدخول (GDM) | `design/gdm/` | ✅ |
| 5 | قائمة الإقلاع (GRUB) | `design/grub/` | ✅ |
| 6 | شاشة الترحيب (GTK4) | `apps/yaqut-welcome/` | ✅ |
| 7 | حزم `.deb` التسع + مستودع محلي | `scripts/build-debs.sh` → `dist/` | ✅ |
| 8 | اختبار التثبيت في QEMU | `tests/qemu-test.sh` | ⏳ قيد التشغيل |

## هيكل المشروع

```
yaqut/
├── config.env                  ← كل الهوية والألوان والمسارات
├── design/
│   ├── logo/                   ← الشعار (SVG + PNG بأحجام 16→512)
│   ├── wallpapers/             ← خلفيات 4K
│   ├── plymouth/               ← شاشة الإقلاع + معاينات
│   ├── grub/                   ← قائمة الإقلاع + معاينات
│   └── gdm/                    ← شاشة الدخول + معاينات
├── apps/
│   └── yaqut-welcome/          ← شاشة الترحيب (GTK4) + معاينات
├── scripts/
│   └── build-debs.sh           ← بناء الحزم التسع + المستودع المحلي
├── tests/
│   ├── qemu-test.sh            ← تثبيت + تحقق + لقطات داخل QEMU
│   └── verify-in-vm.sh         ← فحوص ما بعد التثبيت (تعمل بـsudo داخل الـVM)
└── dist/                       ← مخرجات البناء (packages/ + repo/ + qemu/)
```

## الهوية

| العنصر | القيمة |
|---|---|
| الاسم | YAQUT OS |
| الألوان | Ruby `#9B111E` · Gold `#D4AF37` · Charcoal `#0E0E10` |
| الخط | IBM Plex Sans Arabic (الواجهة) · Cairo (العناوين) |
| الشعار | جوهرة سداسية بتدرّج ruby وحدّ ذهبي |
| سطح المكتب | تخطيط ويندوز · وضع داكن افتراضي |
| المتصفح | Brave (مثبّت مسبقاً) |
| الأساس | Ubuntu 24.04 LTS |

## الحزم

يُبنى كل شيء بأمر واحد (بلا `sudo`):

```bash
yaqut/scripts/build-debs.sh        # → dist/packages/*.deb + dist/repo/
```

| الحزمة | المحتوى |
|---|---|
| `yaqut-branding` | `os-release` · `lsb-release` · `issue` + diversions |
| `yaqut-wallpapers` | خلفية 4K + خلفية الشاشة الافتراضية |
| `yaqut-fonts` | IBM Plex Sans Arabic · Cairo · JetBrains Mono + fontconfig |
| `yaqut-icons` | شعار التوزيعة بكل الأحجام |
| `yaqut-theme-plymouth` | شاشة الإقلاع + هوك الخط + بديل `default.plymouth` |
| `yaqut-theme-grub` | ثيم GRUB + `/etc/grub.d/09_yaqut_theme` |
| `yaqut-theme-gdm` | خلفية وشعار شاشة الدخول عبر dconf |
| `yaqut-welcome` | تطبيق الترحيب + مدخل القائمة |
| `yaqut-meta` | حزمة جامعة لكل ما سبق |

## الخطوات القادمة

- [ ] إكمال اختبار QEMU واعتماد نتائج التحقق
- [ ] الخلفيات المتبقية (٣ تصاميم)
- [ ] ثيم GTK/Shell + الأيقونات
- [ ] ربط شاشة الترحيب بحزم التثبيت (تطبيق الاختيارات فعلياً)
- [ ] توقيع المستودع بـGPG ونشره على GitHub Pages
- [ ] بناء الـISO التدريجي (0.1 → 1.0) واختباره في QEMU

## تنبيه

لا يُثبَّت أي شيء على النظام أثناء مرحلة التصميم. كل الملفات هنا للتصميم فقط،
وتُختبر لاحقاً داخل جهاز افتراضي قبل لمس أي ISO.
