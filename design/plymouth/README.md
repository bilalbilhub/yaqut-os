# شاشة الإقلاع — Plymouth

> **YAQUT OS** توزيعة مبنية على **أوبونتو 24.04 LTS (noble)**. لا يُذكر أي اسم توزيعة أخرى
> في النصوص العامة أو صفحات النظام.

## المحتوى

```
yaqut/                        ← تُنسخ كما هي إلى /usr/share/plymouth/themes/
├── yaqut.plymouth            ← تعريف الثيم (ModuleName=script)
├── yaqut.script              ← الحركة والمنطق
├── background.png            ← 3840×2160 · تدرّج فحمي + شبكة سداسية + توهّج ruby
├── logo.png                  ← 512×512 شفاف
├── halo.png                  ← هالة ruby تتنفّس خلف الجوهرة
├── sparkle.png               ← بريق ذهبي نابض على وجه الجوهرة
├── wordmark.png              ← YAQUT OS (نص إنجليزي كبير، مُمتد المسافات)
├── progress-track.png        ← مسار شريط التقدّم
└── progress-fill.png         ← شريط التقدّم الذهبي

previews/
├── preview-boot.png          ← لقطة 1920×1080 للتقدّم 62%
└── preview-sequence.png      ← ٤ لقطات: 10% · 58% · 100% · إغلاق
```

الحجم الكلي: **~0.96 ميجابايت** — خفيف جداً على initramfs.

## السلوك

| الحالة | ما يظهر |
|---|---|
| الإقلاع | الجوهرة + **YAQUT OS** + شريط تقدّم ذهبي رفيع |
| الحركة | هالة تتنفّس (~8 ثوانٍ) · الجوهرة تطفو ±4px · بريق ذهبي كل ~4.5 ثانية |
| التقدّم | شريط ذهبي ينمو من اليسار حسب `SetBootProgressFunction` |
| الإغلاق/إعادة التشغيل | الجوهرة + الاسم فقط، بدون شريط تقدّم |
| رسائل النظام | نص ديناميكي أسفل الشاشة (خط `Noto Sans Arabic 13`) |
| كلمة سر القرص | تُعرض مع نقاط ● |

## التثبيت والاختبار (لاحقاً، عند التغليف)

```bash
# نسخ الثيم
sudo cp -r yaqut/design/plymouth/yaqut /usr/share/plymouth/themes/

# تفعيله كبديل افتراضي
sudo update-alternatives --install /usr/share/plymouth/themes/default.plymouth \
     default.plymouth /usr/share/plymouth/themes/yaqut/yaqut.plymouth 200
sudo update-alternatives --set default.plymouth \
     /usr/share/plymouth/themes/yaqut/yaqut.plymouth

# إعادة بناء initramfs + معاينة فورية (بدون إعادة تشغيل)
sudo update-initramfs -u -k all
sudo plymouthd --debug --debug-file=/tmp/plymouth.log
sudo plymouth --show-splash ; sleep 5 ; sudo plymouth quit
```

> الخطر الوحيد: خطأ في `yaqut.script` = شاشة سوداء أثناء الإقلاع.
> لذلك سيُختبر داخل QEMU قبل أي ISO، والرجوع متاح عبر
> `sudo update-alternatives --config default.plymouth` واختيار الثيم السابق.

## ملاحظة عن الخطوط في initramfs

كل النصوص الثابتة (YAQUT OS) **صور مُشكّلة مسبقاً**، فلا تعتمد على الخطوط.
الرسائل الديناميكية فقط تستخدم `Noto Sans Arabic`. عند التغليف سنضيف
initramfs hook ينسخ `/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf`
+ `fontconfig` إلى الـinitrd لضمان ظهور العربية في رسائل fsck والتحديثات.
