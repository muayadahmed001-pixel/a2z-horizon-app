import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// توقيع إصدار ثابت (إصلاح M6): يُقرأ من key.properties إن وُجد —
// CI يكتبه في android/key.properties (جذر Gradle) ويكتب المخزن في
// android/app/upload-keystore.jks؛ نحاول الموقعين لتغطية التشغيل المحلي أيضاً.
// بدون الملف يعود لمفتاح debug للتجربة فقط — ولا يُنشر إصدار بهذا التوقيع.
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties").takeIf { it.exists() }
        ?: file("key.properties").takeIf { it.exists() }
    if (f != null) FileInputStream(f).use { load(it) }
}

android {
    namespace = "com.a2zhorizon.superapp"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.a2zhorizon.superapp"
        // minSdk 24 (أندرويد 7.0) — قرار مثبّت لا يتغير مع إصدارات Flutter
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (keystoreProperties["storeFile"] != null) {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
            // التوقيع v2+v3 فقط — حظر كتلة v1 (JAR) نهائياً (الدليل الميداني الحاسم):
            // - v16.3.2 (v2+v3 فقط) آخر إصدار ثبت وعمل على جهاز المستخدم بنجاح.
            // - v16.4.2 (v1+v2+v3) رُفض على نفس الجهاز برسالة «الحزمة تبدو غير صالحة»
            //   رغم أن الفحص الجنائي أثبت تطابق بنية 16.4.2 مع 16.3.2 تماماً (نفس
            //   الشهادة d60e4a9f…، نفس الصلاحيات، نفس الـ manifest — الفرق الوحيد
            //   بين الملفين هو كتلة توقيع v1).
            // - النمط نفسه في سجل الإصدارات: v16.1.0 (بدون v1) ثبتت، وكل إصدار أضاف
            //   v1 بعدها (v16.1.1/16.1.2/16.2.0/16.2.1) رُفض أو أظهر Verified failed.
            // مثبّت جهاز المستخدم يرفض أي حزمة تحمل كتلة v1 تحديداً؛ فاحصات الهاتف
            // الهواية ستعرض «بدون توقيع» عند غيابها لأنها تقرأ v1 فقط — عرض تجميلي
            // لا يمنع التثبيت، وأندرويد 7+ (minSdk 24) يتحقق من v2/v3 وهو كافٍ.
            // - الشهادة تبقى شهادة الإصدار الرسمي d60e4a9f… — لا مفتاح جديد إطلاقاً.
            enableV1Signing = false
            enableV2Signing = true
            enableV3Signing = true
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystoreProperties["storeFile"] != null) {
                signingConfigs.getByName("release")
            } else if (providers.gradleProperty("allowDebugReleaseKey")
                    .getOrElse("false").toBoolean()) {
                // مخرج طوارئ صريح للتجربة المحلية فقط: يُطلب بعلمٍ بالFlag
                // -PallowDebugReleaseKey=true — حزمة بمفتاح debug لن تثبت فوق
                // الإصدار الرسمي (تعارض توقيع) ولا تُنشر أبداً.
                signingConfigs.getByName("debug")
            } else {
                // إصلاح M7-bis: كان هذا المسار يسقط بصمت إلى توقيع debug فيخرج
                // «release» بمفتاح خاطئ يرفضه المثبّت فوق الإصدار الرسمي ويظهر
                // في فاحصات الهاتف «بدون توقيع» — الآن يفشل البناء برسالة صريحة
                // بدل إنتاج حزمة فاسدة التوقيع. CI يكتب key.properties قبل البناء
                // فلا يتأثر إطلاقاً؛ والتجربة المحلية تمر عبر الFlag أعلاه.
                throw GradleException(
                    "release signing missing: android/key.properties not found. " +
                    "اكتبه من أسرار CI (ANDROID_KEYSTORE_*) أو للتجربة المحلية فقط " +
                    "استخدم -PallowDebugReleaseKey=true — حزمة debug-signature " +
                    "لن تثبت فوق الإصدار الرسمي الموقع بالمفتاح d60e4a9f…"
                )
            }
        }
    }
}

flutter {
    source = "../.."
}
