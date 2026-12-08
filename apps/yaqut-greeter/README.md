# Yaqut Greeter — شاشة الدخول

شاشة دخول GTK4 بتصميم مستوحى من ويندوز ومصادقة **PAM حقيقية**:

- مربّع **اسم المستخدم** (مملوء مسبقاً).
- مربّع **كلمة المرور** مع زر **عين** داخل الحقل: ضغطة تُظهر، وأخرى تُخفي.
- **Enter** في أي من الحقلين يتحقق فوراً من الاسم وكلمة المرور ويسجّل الدخول.
- رسالة خطأ واضحة عند كلمة مرور خاطئة، مع تفريغ كلمة المرور وإعادة التركيز.
- الواجهة **إنجليزية (LTR)** كما في ويندوز، بخطوط YAQUT OS (IBM Plex Sans Arabic + Cairo).
  استخدم `--rtl` لتجربة نسخة عربية.

## الاستخدام

```bash
yaqut-greeter                      # الواجهة الكاملة
yaqut-greeter --check-user yaqut --check-password yaqut   # اختبار مصادقة بلا واجهة
yaqut-greeter --smoke              # فتح/إغلاق سريع (تحت Xvfb)
yaqut-greeter --shot out.png --state error                # حفظ صورة للحالة
yaqut-greeter --session-cmd "gnome-session"               # تشغيل جلسة بعد النجاح
yaqut-greeter --smoke-user yaqut --smoke-pass yaqut       # اختبار مسار النموذج كاملاً
yaqut-greeter --rtl                                        # نسخة عربية RTL
```

الحالات المتاحة للصورة: `default` · `password` (كلمة المرور ظاهرة) · `error` ·
`busy` · `success`.

## المصادقة

`pam_auth.py` يتحدّث إلى `libpam.so.0` عبر `ctypes` — لا حاجة إلى
`python3-pam`. خدمة PAM المستخدمة: `yaqut-greeter`
(`/etc/pam.d/yaqut-greeter`، وتتضمّن `common-auth` و`common-account`)،
مع رجوع تلقائي إلى خدمة `login` عند التشغيل من المصدر.

> المصادقة تحتاج صلاحية قراءة `/etc/shadow`، لذا يعمل التطبيق كـroot
> (مثل أي greeter). عند التشغيل العادي بلا صلاحية ستفشل المصادقة برسالة PAM.

## التثبيت (عند التغليف)

```bash
install -Dm755 main.py   /usr/lib/yaqut/greeter/main.py
install -Dm644 style.css /usr/lib/yaqut/greeter/style.css
install -Dm644 pam_auth.py /usr/lib/yaqut/greeter/pam_auth.py
install -Dm755 run.sh    /usr/bin/yaqut-greeter
```

## الخطوة التالية (تكامل الجلسة)

الشاشة جاهزة وظيفياً. تشغيلها كشاشة دخول النظام الفعلية يحتاج طبقة الجلسة
الرسومية (GNOME) داخل الـISO، ثم:

1. تعطيل `gdm` أو `getty@tty1`.
2. تشغيل `yaqut-greeter` على VT1 (Xorg مؤقتاً، أو compositor لاحقاً).
3. عند النجاح: `systemd-run --uid=<user> gnome-session`.

هذا الجزء مؤجّل إلى مرحلة سطح المكتب في الـISO.
