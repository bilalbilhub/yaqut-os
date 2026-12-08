# اختبار الحزم داخل QEMU

هذا الاختبار لا يلمس نظامك: يبني قرصاً افتراضياً (overlay) فوق صورة أوبونتو 24.04
السحابية الرسمية داخل `build/qemu-test/`، يثبّت حزم YAQUT OS، ثم يتحقق منها ويعيد
التشغيل لالتقاط لقطات من GRUB وPlymouth.

## التشغيل

```bash
yaqut/tests/qemu-test.sh
```

- أول تشغيل ينزّل صورة `noble-server-cloudimg-amd64.img` (~600MB) إلى `/tmp/opencode/qemu/`
  ويمكن تغيير المجلد بـ`QEMU_CACHE=/path`.
- يحتاج `/dev/kvm` (متاح للمستخدم هنا) — بدونه سيكون الاختبار بطيئاً جداً.
- المنفذ 2222 يجب أن يكون حرّاً، أو مرّر `SSH_PORT=2223`.

## ماذا يتحقق؟

| المجموعة | الفحوص |
|---|---|
| الحزم | تثبيت الحزم التسع ونسخها الصحيحة |
| الهوية | `os-release` يقول Yaqut مع أساس أوبونتو 24.04 · diversion لـbase-files · `/etc/issue` |
| الخطوط | IBM Plex Sans Arabic · Cairo · JetBrains Mono + `fc-match` |
| الخلفيات | الملف + override مُجمَّع في `gschemas.compiled` |
| Plymouth | الثيم + `default.plymouth` + الهوك + الثيم والخط داخل initramfs |
| GRUB | ملفات الثيم + `09_yaqut_theme` + إشارة الثيم في `grub.cfg` |
| GDM | الخلفية + الشعار + قاعدة dconf المُجمَّعة |
| شاشة الترحيب | الملفات + تشغيل فعلي تحت Xvfb لـ8 ثوانٍ |

## المخرجات

- `dist/qemu/verify-report.txt` — تقرير PASS/FAIL لكل بند.
- `dist/qemu/grub-menu.png` — لقطة قائمة الإقلاع (إن التُقطت).
- `dist/qemu/plymouth-boot.png` — لقطة شاشة الإقلاع.
- `dist/qemu/frame-mid.png` — إطار أوسط للمقارنة.

لتعطيل إعادة التشغيل واللقطات (أسرع):

```bash
GRAB_FRAMES=0 yaqut/tests/qemu-test.sh
```

## ملاحظات

- السكربت يعدّل `/etc/default/grub` داخل الـVM فقط ليُظهر قائمة الإقلاع 14 ثانية
  ويلتقط الصور، ثم يُعيد تشغيل الجهاز ويُطفئه.
- لا يستخدم `sudo` على جهازك؛ كل صلاحيات الجذر داخل الـVM عبر cloud-init
  (`NOPASSWD` للمستخدم `yaqut`).
