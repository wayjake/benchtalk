// BenchTalk for Android. How to build, run and test: android/README.md.
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
}

// Debug builds call the main checkout's dev server through the emulator's
// alias for the Mac (10.0.2.2). Point a build at a worktree's server with
// ./gradlew installDebug -Pbenchtalk.apiBase=http://10.0.2.2:5174
val debugApiBase = providers.gradleProperty("benchtalk.apiBase").orElse("http://10.0.2.2:5173").get()

// Push (FCM). The Firebase project's app/google-services.json is read here
// rather than by Google's plugin, so a checkout without it still builds, with
// push off (CI, and before the project existed). Nothing in it is a secret.
val firebase: Map<String, String> = file("google-services.json").takeIf { it.exists() }?.let { json ->
    @Suppress("UNCHECKED_CAST")
    val root = groovy.json.JsonSlurper().parse(json) as Map<String, Any?>
    val project = root["project_info"] as Map<String, Any?>
    val clients = root["client"] as List<Map<String, Any?>>
    val client = clients.firstOrNull {
        ((it["client_info"] as Map<String, Any?>)["android_client_info"] as Map<String, Any?>)["package_name"] == "app.benchtalk.android"
    } ?: error("google-services.json has no app.benchtalk.android app")
    mapOf(
        "APP_ID" to (client["client_info"] as Map<String, Any?>)["mobilesdk_app_id"].toString(),
        "API_KEY" to ((client["api_key"] as List<Map<String, Any?>>).first()["current_key"]).toString(),
        "PROJECT_ID" to project["project_id"].toString(),
        "SENDER_ID" to project["project_number"].toString(),
    )
}.orEmpty()

android {
    namespace = "app.benchtalk.android"
    // Compose 1.13 needs Android 37.1 or later to compile against (sdkmanager "platforms;android-37.2").
    compileSdk {
        version = release(37) { minorApiLevel = 2 }
    }

    defaultConfig {
        // Built, confirm (docs/native-app.md, Android). Don't change it once a
        // build is on Google Play: push, App Links and the listing use it.
        applicationId = "app.benchtalk.android"
        // Built, confirm: Android 10 and newer, about nine phones in ten.
        minSdk = 29
        // The newest Android, which the emulator runs. Google Play requires at
        // least 36 for new apps and updates from August 2026.
        targetSdk = 37
        // versionName is the marketing version the server compares with
        // minSupported; versionCode goes up by one with every build uploaded.
        // Together they make the client header, "android/0.2.0 (2)".
        versionCode = 5
        versionName = "0.4.1"

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"

        for (key in listOf("APP_ID", "API_KEY", "PROJECT_ID", "SENDER_ID")) {
            buildConfigField("String", "FIREBASE_$key", "\"${firebase[key].orEmpty()}\"")
        }
    }

    buildTypes {
        debug {
            buildConfigField("String", "API_BASE", "\"$debugApiBase\"")
        }
        release {
            // The bare domain redirects, and the API must not be reached through a redirect.
            buildConfigField("String", "API_BASE", "\"https://www.benchtalk.app\"")
            // Google Play asks for R8 shrinking and obfuscation (docs/store-requirements.md).
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    testOptions {
        unitTests.all {
            // The contract's own fixtures, not copies (ContractTest).
            it.systemProperty("fixtures", rootProject.file("../docs/api/v1/fixtures").absolutePath)
        }
    }

    lint {
        abortOnError = true
        checkDependencies = true
        // New library versions come out weekly; bumping them is a deliberate step.
        disable += setOf("GradleDependency", "NewerVersionAvailable", "AndroidGradlePluginVersion")
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.browser)
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.ui.tooling.preview)
    implementation(libs.compose.material3)
    implementation(libs.compose.material.icons)
    // The schedule, chat and tab icons; R8 keeps only the ones used in Release.
    implementation(libs.compose.material.icons.extended)
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.okhttp)
    // The feed: pictures (Coil, over the same OkHttp) and video (Media3)
    implementation(libs.coil.compose)
    implementation(libs.coil.network.okhttp)
    implementation(libs.media3.exoplayer)
    implementation(libs.media3.ui)
    // HEVC and other videos many browsers can't play become H.264 before upload (VideoConvert)
    implementation(libs.media3.transformer)
    implementation(libs.media3.effect)
    implementation(platform(libs.firebase.bom))
    implementation(libs.firebase.messaging)
    implementation(libs.androidx.fragment)
    debugImplementation(libs.compose.ui.tooling)
    debugImplementation(libs.compose.ui.test.manifest)

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.okhttp.mockwebserver)

    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.junit)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.rules)
}
