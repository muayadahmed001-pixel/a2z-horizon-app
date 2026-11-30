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
            // التوقيع الثلاثي v1+v2+v3 (قرار مثبّت بعد تشخيص جنائي نهائي على ملفات
            // الإصدارات الفعلية المنشورة):
            // - فحص ملف 16.4.1 المُنزَّل فعلياً بـ apksigner الرسمي أكّد أن v2+v3 سليمان
            //   تشفيرياً وبالشهادة الرسمية d60e4a9f…، لكن فاحصات الهاتف (APK Checker /
            //   Package Info / مثبّتات الطرف الثالث) تتحقق عبر آلية JAR القديمة (v1) فقط،
            //   فتعرض «Verified failed / بدون توقيع» عند غيابها — وقد ترفض التثبيت.
            // - التاريخ يؤكد: v16.0.1 بالتوقيع الثلاثي v1+v2+v3 ثبّت بنجاح وعرضت
            //   الفاحصات «Verified»، وحين أُزيل v1 في v16.2.2 عادت الرسالة.
            // - v1 لا يُنقص الأمان على أي جهاز مدعوم: أندرويد 7+ (minSdk 24) يتحقق من
            //   v2/v3 أولاً ويقارن الشهادة، وكتلة JAR للتوافق فقط.
            // - الشهادة تبقى شهادة الإصدار الرسمي d60e4a9f… — لا مفتاح جديد إطلاقاً.
            enableV1Signing = true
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
