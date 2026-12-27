import java.io.File
import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
var resolvedStoreFile: File? = null
var hasReleaseSigning = false

if (keystorePropertiesFile.isFile) {
    FileInputStream(keystorePropertiesFile).use { stream ->
        keystoreProperties.load(stream)
    }
    val storeFilePath = keystoreProperties.getProperty("storeFile")?.trim().orEmpty()
    val storePasswordValue = keystoreProperties.getProperty("storePassword")?.trim().orEmpty()
    val keyAliasValue = keystoreProperties.getProperty("keyAlias")?.trim().orEmpty()
    val keyPasswordValue = keystoreProperties.getProperty("keyPassword")?.trim().orEmpty()

    if (storeFilePath.isNotEmpty() &&
        storePasswordValue.isNotEmpty() &&
        keyAliasValue.isNotEmpty() &&
        keyPasswordValue.isNotEmpty()
    ) {
        val candidate = File(storeFilePath).let { file ->
            if (file.isAbsolute) file else rootProject.file(storeFilePath)
        }
        if (candidate.isFile) {
            resolvedStoreFile = candidate
            hasReleaseSigning = true
        }
    }
}

val allowUnsignedDebugSigning =
    (project.findProperty("allowUnsignedDebugSigning") as? String)
        ?.equals("true", ignoreCase = true) == true

gradle.taskGraph.whenReady {
    val isReleasePackagingTask = allTasks.any { task ->
        task.name.contains("Release", ignoreCase = false) &&
            (task.name.startsWith("assemble") ||
                task.name.startsWith("bundle") ||
                task.name.startsWith("package"))
    }
    if (isReleasePackagingTask && !hasReleaseSigning && !allowUnsignedDebugSigning) {
        throw GradleException(
            "Missing valid Android release signing configuration at ${keystorePropertiesFile.absolutePath}. " +
                "Follow deployment/android/README.md to create a private release keystore outside Git and configure android/key.properties, " +
                "or pass -PallowUnsignedDebugSigning=true for local non-production smoke tests only."
        )
    }
}

android {
    namespace = "lk.medixmart.plus"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "lk.medixmart.plus"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = resolvedStoreFile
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
