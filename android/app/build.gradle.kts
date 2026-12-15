import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val signingFile = rootProject.file("key.properties")
val releaseProperties = signingFile.takeIf { it.exists() }?.let { file ->
    Properties().apply { file.reader(Charsets.UTF_8).use { load(it) } }
}

fun Properties.required(key: String): String =
    requireNotNull(getProperty(key)?.takeIf { it.isNotBlank() }) {
        "android/key.properties is missing $key"
    }

android {
    namespace = "com.choisangjin.newsletterreader"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.choisangjin.newsletterreader"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val releaseSigning = releaseProperties?.let { properties ->
        signingConfigs.create("release") {
            storeFile = rootProject.file(properties.required("storeFile"))
            storePassword = properties.required("storePassword")
            keyAlias = properties.required("keyAlias")
            keyPassword = properties.required("keyPassword")
        }
    }

    buildTypes {
        release {
            proguardFiles("proguard-rules.pro")
            signingConfig = releaseSigning ?: signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation("com.google.mlkit:translate:17.0.3")
}

flutter {
    source = "../.."
}
