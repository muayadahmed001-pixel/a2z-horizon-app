# A2Z Horizon — تطبيق أندرويد (Flutter)

هذا المستودع يحتوي كود تطبيق A2Z Horizon (فلاتر)، ويبني ملف **APK** تلقائيًا عبر GitHub Actions.

## من أين أحمّل الـ APK؟

1. **الأسرع — صفحة الإصدارات:** افتح [Releases](https://github.com/muayadahmed001-pixel/a2z-horizon-app/releases) وحمّل `app-release.apk` من آخر إصدار ثم ثبّته على هاتفك (اسمح بالتثبيت من مصادر غير معروفة عند الطلب).
2. **من أي بناء:** تبويب [Actions](https://github.com/muayadahmed001-pixel/a2z-horizon-app/actions) ← افتح آخر تشغيل ناجح ← قسم **Artifacts** ← نزّل `A2Z-Horizon-APK`.

## ربط التطبيق بخادمك (الباك إند)

التطبيق يعمل **محليًا بدون إنترنت** بقاعدة SQLite مدمجة، ويتصل بالخادم إذا مُرّر عنوان API وقت البناء:

- **بناء يدوي بعنوان مخصص:** تبويب Actions ← Build Android APK ← **Run workflow** ← أدخل `api_base_url` مثل `https://a2z.durra-abhar.com/api`
- **بناء تلقائي (push):** يستخدم القيمة الافتراضية `https://a2z.durra-abhar.com/api` — غيّرها من `/.github/workflows/build-apk.yml`

## توقيع إصدار للنشر على المتاجر (اختياري)

1. ولّد مفتاحًا: `keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
2. أضف أسرارًا في Settings ← Secrets and variables ← Actions:
   - `ANDROID_KEYSTORE_BASE64` — ملف jks بترميز base64 (`base64 -w0 upload-keystore.jks`)
   - `ANDROID_KEYSTORE_PASSWORD` و `ANDROID_KEY_ALIAS` و `ANDROID_KEY_PASSWORD`
3. عند توفرها يوقّع الـ workflow الإصدار تلقائيًا؛ بدونها يُوقّع بمفتاح debug (مناسب للتجربة فقط).

## البناء محليًا

```bash
flutter pub get
flutter build apk --release --dart-define=API_BASE_URL=https://a2z.durra-abhar.com/api
```

ملاحظة: ملفات `android/gradlew` و `android/gradle/wrapper/gradle-wrapper.jar` تُستعاد تلقائيًا من Flutter SDK وقت البناء (خطوة Restore في الـ workflow).

## هيكل مهم

- `lib/core/network/api_config.dart` — منطق قراءة `API_BASE_URL`
- `lib/ui/` — بوابات العميل / التاجر / الإدارة / POS / المندوب
- `lib/data/` — المحرك المحلي (SQLite) والمزامنة
- `test/` — اختبارات المحرك والـ E2E
