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
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.a2zhorizon.superapp"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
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
            // تواقيع الإصدار (v16.0.1): v2+v3 صريحة — تكفي كاملةً لأن minSdk=24
            // (أندرويد 7+ يتحقق من v2/v3 فقط). ملاحظة مجربة: enableV1Signing يتجاهله
            // AGP عندما minSdk>=24، وv1 أصلاً غير مطلوب لأجهزة أندرويد 7+.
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
