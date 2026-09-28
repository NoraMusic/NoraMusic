import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.isFile) {
    keystorePropertiesFile.inputStream().use(keystoreProperties::load)
}
val releaseStoreFile = keystoreProperties.getProperty("storeFile")
    ?.let(rootProject::file)
val hasReleaseSigning = releaseStoreFile?.isFile == true &&
    !keystoreProperties.getProperty("storePassword").isNullOrEmpty() &&
    !keystoreProperties.getProperty("keyAlias").isNullOrEmpty() &&
    !keystoreProperties.getProperty("keyPassword").isNullOrEmpty()

android {
    namespace = "top.mynora.noramusic"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        // LxHttpBridge 用 BuildConfig.DEBUG 收紧明文 localhost 例外，仅 debug 放开。
        buildConfig = true
    }

    defaultConfig {
        applicationId = "top.mynora.noramusic"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                // Local builds stay usable before a production keystore is configured.
                signingConfigs.getByName("debug")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    implementation("net.jthink:jaudiotagger:3.0.1")
    // LX 脚本运行时：QuickJS 绑定（锁定 3.2.3，含 arm64-v8a/armeabi-v7a/x86/x86_64）。
    implementation("wang.harlon.quickjs:wrapper-android:3.2.3")
    // Pigeon 生成的 FlutterApi 使用 suspend 函数，需要协程运行时。
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
}
