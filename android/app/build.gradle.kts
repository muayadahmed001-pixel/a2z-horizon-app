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
            // v2+v3 فقط (قرار مثبّت بعد تشخيص رفض التثبيت على الجهاز):
            // - أندرويد 7+ (minSdk 24) يتحقق من v2/v3 ويتجاهل v1 تماماً — حذف v1
            //   لا ينقص الحماية شيئاً على أي جهاز مدعوم.
            // - كتلة v1 (JAR) هي ما تتعثر فيه فاحصات الهاتف الصارمة («Verified failed»
            //   بسبب ملفات META-INF غير المغلّفة وسياسة SHA-384) وبعض مثبّتات
            //   الأنظمة (Pure mode) التي ترفض الحزمة قبل التثبيت.
            // - آخر إصدار ثبّت بنجاح على جهاز المالك (v16.1.0) كان v2+v3 فقط.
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
            } else {
                // التجربة المحلية فقط — لا يُنشر إصدار بهذا التوقيع
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}
