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
        // Together they make the client header, "android/0.1.0 (1)".
        versionCode = 1
        versionName = "0.1.0"

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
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
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.okhttp)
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
