plugins {
    alias(libs.plugins.kotlin.multiplatform)
    alias(libs.plugins.android.kotlin.multiplatform.library)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.compose.multiplatform)
    alias(libs.plugins.maven.publish)
    alias(libs.plugins.dokka)
}

/**
 * A2UI 1.0 for Compose with HorizonUI, on the same targets as :horizon:
 * - commonMain (`com.horizonloop.a2ui.core`): the protocol engine (messages, data model, bindings, functions, the
 *   restricted regex, checks, actions), a port of horizon-gpui's `horizon-a2ui` crate; (`com.horizonloop.a2ui`) the
 *   session and the render layer (HorizonA2uiSurface, the component registry, HzProps).
 * - mobileMain (Android + iOS): the components drawn with Horizon Mobile. androidMain / iosMain hold only platform
 *   pieces (media, pickers, opening URLs, the system locale).
 * - desktopMain: the components drawn with Horizon Desktop.
 */
val a2uiData = tasks.register<A2uiData>("a2uiData") {
    val repo = rootProject.layout.projectDirectory.dir("..")
    files.from(
        repo.file("ios/Sources/HorizonA2UI/Resources/catalog.json"),
        repo.file("ios/Sources/HorizonGenUIViews/Resources/icons.json"),
        layout.projectDirectory.file("catalogs/basic_catalog.json"),
        layout.projectDirectory.file("catalogs/common_types.json"),
    )
    outputDir.set(layout.buildDirectory.dir("generated/a2uiData/kotlin"))
}

kotlin {
    android {
        namespace = "com.horizonloop.a2ui"
        compileSdk {
            version = release(37) { minorApiLevel = 2 }
        }
        minSdk = 26
        withHostTestBuilder { sourceSetTreeName = "test" }.configure {
            isIncludeAndroidResources = true
            targetSdk { version = release(36) }
        }
    }

    jvm("desktop") {
        compilerOptions {
            jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
            freeCompilerArgs.add("-Xjdk-release=17")
        }
    }

    iosArm64()
    iosSimulatorArm64()

    @OptIn(org.jetbrains.kotlin.gradle.ExperimentalKotlinGradlePluginApi::class)
    applyDefaultHierarchyTemplate {
        common {
            group("mobile") {
                withCompilations { it.target.platformType == org.jetbrains.kotlin.gradle.plugin.KotlinPlatformType.androidJvm }
                group("ios") { withIos() }
            }
        }
    }

    compilerOptions {
        freeCompilerArgs.add("-Xexpect-actual-classes")
    }

    sourceSets {
        commonMain {
            kotlin.srcDir(a2uiData.map { layout.buildDirectory.dir("generated/a2uiData/kotlin").get() })
            dependencies {
                api(project(":horizon"))
                api(libs.kotlinx.serialization.json)
            }
        }
        commonTest.dependencies {
            implementation(libs.kotlin.test)
        }
        androidMain.dependencies {
            api(project.dependencies.platform(libs.androidx.compose.bom))
            implementation(libs.androidx.activity.compose)
        }
        getByName("androidHostTest").dependencies {
            implementation(project.dependencies.platform(libs.androidx.compose.bom))
            implementation(libs.junit)
            implementation(libs.robolectric)
            implementation(libs.androidx.activity.compose)
            implementation(libs.androidx.test.ext.junit)
            implementation(libs.androidx.compose.ui.test.junit4)
            implementation(libs.androidx.compose.ui.test.manifest)
        }
        getByName("desktopTest").dependencies {
            implementation(libs.compose.mp.ui.test)
            implementation(libs.junit)
        }
        iosTest.dependencies {
            implementation(libs.kotlin.test)
            implementation(libs.compose.mp.ui.test)
        }
        matching { it.name.endsWith("Test") }.configureEach {
            languageSettings.optIn("androidx.compose.ui.test.ExperimentalTestApi")
        }
    }
}

/**
 * The catalogs and the icon table as Kotlin text (every target reads them synchronously, iOS included):
 * - `catalog.json` (the HorizonUI catalog, synced from the web library by tools/sync-a2ui-catalog.py) and
 *   `icons.json` (tools/a2ui-icons.py) live once, in the Swift package (`ios/Sources/HorizonA2UI/Resources`,
 *   `ios/Sources/HorizonGenUIViews/Resources`);
 * - the A2UI 1.0 Basic Catalog and `common_types.json`, vendored from the A2UI project in `catalogs/`.
 * Written to `build/generated/a2uiData` as `com.horizonloop.a2ui.core.A2uiData`; string constants are split into
 * chunks (a JVM class file caps one constant at 65535 bytes).
 */
abstract class A2uiData : DefaultTask() {
    @get:InputFiles abstract val files: ConfigurableFileCollection
    @get:OutputDirectory abstract val outputDir: DirectoryProperty

    @TaskAction
    fun write() {
        val names = mapOf(
            "basic_catalog.json" to "BASIC_CATALOG",
            "common_types.json" to "COMMON_TYPES",
            "catalog.json" to "HORIZON_CATALOG",
            "icons.json" to "ICONS",
        )
        val out = StringBuilder()
        out.append("// Generated by :horizon-a2ui:a2uiData from the catalog and icon JSON files. Do not edit.\n")
        out.append("package com.horizonloop.a2ui.core\n\n")
        out.append("internal object A2uiData {\n")
        for (file in files.files.sortedBy { it.name }) {
            val name = names[file.name] ?: error("a2uiData: unexpected file ${file.name}")
            val text = file.readText()
            out.append("    val $name: String = listOf(\n")
            text.chunked(8_000).forEach { chunk -> out.append("        ").append(literal(chunk)).append(",\n") }
            out.append("    ).joinToString(\"\")\n\n")
        }
        out.append("}\n")
        val dir = outputDir.get().asFile.apply { deleteRecursively() }
        dir.resolve("com/horizonloop/a2ui/core").apply { mkdirs() }.resolve("A2uiData.kt").writeText(out.toString())
    }

    private fun literal(text: String): String = buildString {
        append('"')
        for (c in text) {
            when (c) {
                '\\' -> append("\\\\")
                '"' -> append("\\\"")
                '$' -> append("\\$")
                '\n' -> append("\\n")
                '\r' -> append("\\r")
                '\t' -> append("\\t")
                else -> if (c < ' ') append("\\u%04x".format(c.code)) else append(c)
            }
        }
        append('"')
    }
}

/**
 * LICENSE and NOTICE ride in every published jar under `META-INF/horizon-compose-a2ui/`; the HorizonUI catalog
 * (`catalog.json`, with the instructions for an agent's system prompt) under `com/horizonloop/a2ui/` of the JVM jars.
 */
val a2uiResources = tasks.register<Sync>("a2uiResources") {
    val repo = rootProject.layout.projectDirectory.dir("..")
    from(files(repo.file("LICENSE"), repo.file("NOTICE"))) { into("META-INF/horizon-compose-a2ui") }
    from(repo.file("ios/Sources/HorizonA2UI/Resources/catalog.json")) { into("com/horizonloop/a2ui") }
    into(layout.buildDirectory.dir("generated/a2uiResources"))
}

kotlin.sourceSets.named("commonMain") {
    resources.srcDir(a2uiResources.map { layout.buildDirectory.dir("generated/a2uiResources").get() })
}

tasks.withType<org.gradle.jvm.tasks.Jar>()
    .matching { t -> listOf("sourcesJar", "javadoc", "allMetadataJar").any { t.name.contains(it, ignoreCase = true) } }
    .configureEach {
        dependsOn(a2uiData)
        duplicatesStrategy = DuplicatesStrategy.EXCLUDE
    }

// The Robolectric screenshot tests: the fixtures live once, next to the Swift tests; the shots land in
// android/build/a2ui-shots. The desktop shots land in android/build/a2ui-shots-desktop.
val fixturesDir = rootProject.layout.projectDirectory.dir("../ios/Tests/HorizonA2UITests/Fixtures")
tasks.withType<Test>().configureEach {
    val shots = rootProject.layout.buildDirectory.dir(
        if (name.contains("desktop", ignoreCase = true)) "a2ui-shots-desktop" else "a2ui-shots",
    ).get().asFile
    systemProperty("hz.a2ui.fixtures", fixturesDir.asFile.path)
    systemProperty("hz.a2ui.shots", shots.path)
    systemProperty("robolectric.pixelCopyRenderMode", "hardware")
    if (name.contains("desktop", ignoreCase = true)) systemProperty("java.awt.headless", "true")
    // The date locale a parity run pins (`HORIZON_LOCALE=de-DE`, scripts/a2ui-parity.py); DateLocale.system() reads it.
    val locale = providers.environmentVariable("HORIZON_LOCALE").orNull
    if (locale != null) environment("HORIZON_LOCALE", locale)
    inputs.property("horizonLocale", locale.orEmpty())
    inputs.dir(fixturesDir)
    outputs.dir(shots)
}

// The iOS simulator shots (`-Phz.iosSimulator=<udid>` picks the device: names repeat across runtimes) land in
// android/build/a2ui-shots-ios. simctl hands SIMCTL_CHILD_* variables to the test process without the prefix.
tasks.withType<org.jetbrains.kotlin.gradle.targets.native.tasks.KotlinNativeSimulatorTest>().configureEach {
    val shots = rootProject.layout.buildDirectory.dir("a2ui-shots-ios").get().asFile
    environment("SIMCTL_CHILD_HZ_A2UI_FIXTURES", fixturesDir.asFile.path)
    environment("SIMCTL_CHILD_HZ_A2UI_SHOTS", shots.path)
    val locale = providers.environmentVariable("HORIZON_LOCALE").orNull
    if (locale != null) environment("SIMCTL_CHILD_HORIZON_LOCALE", locale)
    inputs.property("horizonLocale", locale.orEmpty())
    inputs.dir(fixturesDir)
    outputs.dir(shots)
    providers.gradleProperty("hz.iosSimulator").orNull?.let { device.set(it) }
}

dokka {
    moduleName.set("horizon-compose-a2ui")
}

/**
 * Published as `com.horizonloop:horizon-compose-a2ui` next to `com.horizonloop:horizon-compose` (docs/RELEASING.md),
 * with the same setup: the root module's Gradle metadata points Android consumers at `horizon-compose-a2ui-android`,
 * JVM consumers at `horizon-compose-a2ui-desktop` and iOS consumers at the `-iosarm64` / `-iossimulatorarm64` klibs;
 * GROUP and VERSION_NAME from `android/gradle.properties`, sources jars and a Dokka javadoc jar, the Central Portal
 * upload with `mavenCentralUsername` / `mavenCentralPassword`, and signing with the in-memory key from
 * `signingInMemoryKey` (+ `signingInMemoryKeyPassword`) when the release workflow passes one.
 */
mavenPublishing {
    publishToMavenCentral()
    if (providers.gradleProperty("signingInMemoryKey").isPresent) signAllPublications()
    coordinates(artifactId = "horizon-compose-a2ui")
    pom {
        name.set("Horizon Compose A2UI")
        description.set(
            "A2UI 1.0 renderer for Compose with HorizonUI: the Basic Catalog and the HorizonUI catalog drawn with " +
                "Horizon Mobile (Android, iOS) and Horizon Desktop (macOS, Windows, Linux).",
        )
        inceptionYear.set("2026")
        url.set("https://github.com/horizon-loop/horizon-native")
        licenses {
            license {
                name.set("Apache-2.0")
                url.set("https://www.apache.org/licenses/LICENSE-2.0.txt")
                distribution.set("repo")
            }
        }
        developers {
            developer {
                id.set("horizonloop")
                name.set("HorizonLoop SRL")
                url.set("https://horizonloop.com")
            }
        }
        scm {
            url.set("https://github.com/horizon-loop/horizon-native")
            connection.set("scm:git:https://github.com/horizon-loop/horizon-native.git")
            developerConnection.set("scm:git:ssh://git@github.com/horizon-loop/horizon-native.git")
        }
    }
}
