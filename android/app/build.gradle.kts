import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

// ── Release signing ──────────────────────────────────────────────────────────
// Release builds are signed only with the private upload key, configured in
// android/key.properties (git-ignored; never commit it):
//   storeFile=C:/Users/<you>/GuardianSigning/guardian-upload.jks
//   storePassword=...
//   keyAlias=upload
//   keyPassword=...
// storeFile may use forward slashes, escaped backslashes (C:\\Users\\...),
// %USERPROFILE% or ~; a relative path is resolved from android/.
// Debug builds never need it. A release build without a valid configuration
// fails with the reason; it never falls back to the debug key.
val keystorePropertiesFile: File = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.isFile) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}

fun signingProperty(name: String): String? =
    keystoreProperties.getProperty(name)?.trim()?.takeIf { it.isNotEmpty() }

fun resolveKeystore(raw: String): File {
    val home = System.getProperty("user.home")
    var path = raw.replace("%USERPROFILE%", home, ignoreCase = true)
    if (path == "~" || path.startsWith("~/") || path.startsWith("~\\")) {
        path = home + path.substring(1)
    }
    val file = File(path)
    return if (file.isAbsolute) file else rootProject.file(path)
}

val releaseKeystore: File? = signingProperty("storeFile")?.let(::resolveKeystore)

val releaseSigningProblem: String? = run {
    val missing = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
        .filter { signingProperty(it) == null }
    val rawStoreFile = signingProperty("storeFile").orEmpty()
    when {
        !keystorePropertiesFile.isFile ->
            "Release signing is not configured: ${keystorePropertiesFile.path} not found. " +
                "Create it with storeFile, storePassword, keyAlias and keyPassword " +
                "(see android/app/build.gradle.kts)."
        missing.isNotEmpty() ->
            "Release signing is not configured: ${keystorePropertiesFile.path} is missing " +
                missing.joinToString(", ") + "."
        releaseKeystore?.isFile != true ->
            "Release keystore not found at ${releaseKeystore?.path}." +
                // "C:\Users\..." loads as "C:Users..." (\ is an escape in .properties).
                if (Regex("^[A-Za-z]:[^/\\\\]").containsMatchIn(rawStoreFile)) {
                    " Write storeFile with forward slashes or doubled backslashes."
                } else {
                    ""
                }
        else -> null
    }
}

// Stop before any work when a release build is requested without signing.
if (releaseSigningProblem != null &&
    gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) }
) {
    throw GradleException(releaseSigningProblem)
}

android {
    namespace = "io.github.empi69.guardian"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    buildFeatures {
        buildConfig = true
    }

    defaultConfig {
        // Permanent: a different ID is a different app, with no upgrade path.
        // google-services.json must contain a client for it.
        applicationId = "io.github.empi69.guardian"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 37
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseSigningProblem == null) {
            create("release") {
                storeFile = releaseKeystore
                storePassword = signingProperty("storePassword")
                keyAlias = signingProperty("keyAlias")
                keyPassword = signingProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // The private upload key only (see "Release signing" above). Debug
            // builds keep the default debug signing.
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

// Backstop for builds that include release without naming it (e.g. `assemble`).
val checkReleaseSigning = tasks.register("checkReleaseSigning") {
    val problem = releaseSigningProblem
    doFirst {
        if (problem != null) throw GradleException(problem)
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(checkReleaseSigning)
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// The background alerts service uses Firebase directly, so its version must be
// the plugins' own: read from the same place they read it.
val firebaseVersion = rootProject.findProject(":firebase_core")
    ?.findProperty("FirebaseSDKVersion") as String?
    ?: throw GradleException("Could not read FirebaseSDKVersion from the firebase_core plugin.")

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    implementation(platform("com.google.firebase:firebase-bom:$firebaseVersion"))
    implementation("com.google.firebase:firebase-auth")
    implementation("com.google.firebase:firebase-firestore")
    implementation("androidx.core:core:1.18.0")
    testImplementation("junit:junit:4.13.2")
}
