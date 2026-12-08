# بناء ISO النهائية (YAQUT OS)

هذه الملفات مُجهّزة، والبناء النهائي يحتاج `sudo` على جهازك (mount/chroot/squashfs).

## 1) بناء الحزم (بدون sudo)

```bash
cd "/home/blal/المستندات/المشروع الافتراضي/yaqut"
./scripts/build-debs.sh
```

## 2) بناء الـISO (أمر واحد بـ sudo)

> تأكد أن الفلاشة/المصدر موجود: `/media/blal/USBFLASH/casper/filesystem.squashfs`
> (أو عدّل `SOURCE_USB` في `config.env`).

```bash
cd "/home/blal/المستندات/المشروع الافتراضي/yaqut"
sudo bash scripts/build-iso.sh
```

النتيجة:
- `yaqut/dist/iso/yaqut-0.1-amd64-<STAMP>.iso`
- ملف `*.sha256`

## ماذا يفعل السكربت

- ينسخ شجرة الـISO من الفلاشة.
- يفك `filesystem.squashfs` ويعدّل النظام داخل chroot:
  - يثبّت حزم YAQUT OS (branding/themes/welcome/greeter).
  - يثبّت التطبيقات: Brave (افتراضي) + VLC + GIMP + Timeshift + أدوات تطوير.
  - يضبط العربية افتراضياً (`ar_SA.UTF-8`, `ar:en_US:en`) ولوحة `us,ar` مع Alt+Shift.
  - يفعّل شاشة دخول YAQUT OS (GTK greeter) بدل GDM.
  - يضبط ثيم داكن/خطوط/خلفية/مفضّلات بأسلوب شبيه بويندوز (dash-to-panel).
  - يزيل حزم zorin التعريفية/غير الضرورية من الصورة.
- يعيد بناء `squashfs` و`initramfs` ثم يصنع ISO هجينة BIOS+UEFI.

## ملاحظات مهمة

- السكربت لا يلمس نظام جهازك، فقط مجلد `yaqut/build/iso/`.
- يحتاج مساحة فارغة كبيرة (حوالي 15–25 جيجا).
- إذا فشل بسبب أداة ناقصة، ثبّت المطلوب ثم أعد التشغيل (مثل `squashfs-tools`, `xorriso`, `grub-common`, `rsync`).
- أول نسخة كاملة قد تحتاج ضبطاً بعد الاختبار (خصوصاً تكامل الجلسة/المثبّت). اختبرها في QEMU قبل أي كتابة على USB:
  `qemu-system-x86_64 -m 4096 -enable-kvm -cdrom dist/iso/<file>.iso`
