# رفع YAQUT OS على GitHub (خاص)

> ملاحظة: جهازك الحالي لا يحتوي `git`/`gh` مثبتين حسب الفحص. ثبّتهما أو ارفع الملفات من جهاز آخر.

## 1) أنشئ مستودع GitHub خاص (Private)
مثلاً: `yaqut-os/yaqut` (أي اسم تريده).

## 2) من جهاز فيه git

```bash
cd /path/to/yaqut
git init
git branch -M main
git add .
git commit -m "Initial YAQUT OS source"
git remote add origin git@github.com:YOUR_USER/YOUR_REPO.git
git push -u origin main
```

(أو استخدم HTTPS + token.)

## 3) ربط الـISO/الإعداد الأول
ملف الإعداد الأول (`yaqut-setup`) يقرأ بعد اتصال الواي فاي:
`/etc/yaqut/setup.conf`

ضع داخل النظام (أو داخل الصورة) القيم:

```bash
YAQUT_REPO_URL=https://github.com/YOUR_USER/YOUR_REPO.git
YAQUT_REPO_BRANCH=main
```

ثم بعد الاتصال بالواي فاي سيستنسخ الريبو ويشغّل `install.sh`.

## مهم
- لا ترفع أسرار/توكنات. للريبو الخاص استخدم SSH key أو token خاص بك وقت الإعداد.
- مجلدات `build/` و`dist/` وملفات `.iso/.img/.qcow2` مستبعدة عبر `.gitignore` (كبيرة/مولّدة).
