import java.io.File
import java.net.URI
import java.security.KeyStore
import java.security.cert.X509Certificate
import java.util.Base64
import javax.naming.ldap.LdapName

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Flutter passes --dart-define to both Dart compilation and this Gradle project.
// Derive the Android App Links host from the same value the Dart router reads.
val releaseDefineNames = setOf(
    "API_BASE_URL", "AUTH_EMAIL_LINK_HOST", "AUTH_GOOGLE_ENABLED", "SUPABASE_URL", "KC_LOCAL_QA",
    "KC_FCM_ENABLED",
)
val releaseDefines = mutableMapOf<String, String>()
val encodedDefines = providers.gradleProperty("dart-defines").orNull.orEmpty()
for (encoded in encodedDefines.split(',').filter { it.isNotEmpty() }) {
    val parts = String(Base64.getDecoder().decode(encoded), Charsets.UTF_8).split('=', limit = 2)
    if (parts.size == 2 && parts[0] in releaseDefineNames) {
        require(releaseDefines.put(parts[0], parts[1]) == null) {
            "Pass ${parts[0]} only once via --dart-define."
        }
    }
}

val localQa = releaseDefines["KC_LOCAL_QA"] == "true"
require(releaseDefines["KC_FCM_ENABLED"] in setOf(null, "true", "false")) {
    "KC_FCM_ENABLED must be true or false."
}
val fcmEnabled = releaseDefines["KC_FCM_ENABLED"] == "true"
if (fcmEnabled) {
    pluginManager.apply("com.google.gms.google-services")
}
val appLinksHost = releaseDefines["AUTH_EMAIL_LINK_HOST"].orEmpty().trim().lowercase()
val releaseStorePath = providers.environmentVariable("KC_RELEASE_STORE_FILE").orNull
val releaseStorePassword = providers.environmentVariable("KC_RELEASE_STORE_PASSWORD").orNull
val releaseAlias = providers.environmentVariable("KC_RELEASE_KEY_ALIAS").orNull
val releaseKeyPassword = providers.environmentVariable("KC_RELEASE_KEY_PASSWORD").orNull

fun hasPublicHostnameSyntax(host: String): Boolean {
    val name = host.lowercase()
    val labels = name.split('.')
    val privateSuffixes = setOf(
        "local", "localhost", "localdomain", "internal", "test", "invalid", "example", "lan", "home", "onion",
    )
    val documentationDomains = setOf("example.com", "example.net", "example.org")
    val hostnameLabel = Regex("[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?")
    return host.length <= 253 && labels.size >= 2 && labels.all(hostnameLabel::matches) &&
        Regex("[a-z]{2,63}").matches(labels.last()) && labels.last() !in privateSuffixes &&
        documentationDomains.none { name == it || name.endsWith(".$it") }
}

fun configuredUrl(value: String?): URI? {
    val uri = runCatching { URI(value.orEmpty().trim()) }.getOrNull() ?: return null
    if (uri.host.isNullOrEmpty() || uri.rawUserInfo != null || uri.rawQuery != null ||
        uri.rawFragment != null || (uri.port != -1 && uri.port !in 1..65535) ||
        uri.rawAuthority.endsWith(':')) return null
    return uri
}

val validateReleaseConfiguration by tasks.registering {
    group = "verification"
    description = "Validate Android release networking, App Links, and signing inputs."
    doLast {
        require(releaseDefines["KC_LOCAL_QA"] in setOf(null, "true", "false")) {
            "KC_LOCAL_QA must be true or false."
        }
        val api = configuredUrl(releaseDefines["API_BASE_URL"])
        if (localQa) {
            require(api != null && api.scheme == "http" && api.host in setOf("10.0.2.2", "127.0.0.1") &&
                api.port in 1..65535) {
                "Local QA requires an explicit HTTP API_BASE_URL with port at 10.0.2.2 or 127.0.0.1."
            }
            require(appLinksHost.isEmpty() && releaseDefines["SUPABASE_URL"].isNullOrBlank() &&
                releaseDefines["AUTH_GOOGLE_ENABLED"] in setOf(null, "false")) {
                "Leave AUTH_EMAIL_LINK_HOST and SUPABASE_URL unset and Google login disabled for local QA."
            }
            return@doLast
        }

        require(api != null && api.scheme == "https" && hasPublicHostnameSyntax(api.host)) {
            "Android distribution requires API_BASE_URL as an HTTPS URL with a public DNS hostname."
        }
        require(hasPublicHostnameSyntax(appLinksHost)) {
            "Android distribution requires AUTH_EMAIL_LINK_HOST as a public DNS hostname without a scheme or path."
        }
        val googleEnabled = releaseDefines["AUTH_GOOGLE_ENABLED"]
        val supabaseUrl = releaseDefines["SUPABASE_URL"]
        require(googleEnabled in setOf(null, "true", "false")) { "AUTH_GOOGLE_ENABLED must be true or false." }
        if (googleEnabled == "true" || !supabaseUrl.isNullOrBlank()) {
            val supabase = configuredUrl(supabaseUrl)
            require(supabase != null && supabase.scheme == "https" && hasPublicHostnameSyntax(supabase.host)) {
                "Use an HTTPS SUPABASE_URL with a public DNS hostname when set or when Google login is enabled."
            }
        }

        require(!releaseStorePath.isNullOrBlank() && !releaseStorePassword.isNullOrBlank() &&
            !releaseAlias.isNullOrBlank() && !releaseKeyPassword.isNullOrBlank()) {
            "Set KC_RELEASE_STORE_FILE, KC_RELEASE_STORE_PASSWORD, KC_RELEASE_KEY_ALIAS, and KC_RELEASE_KEY_PASSWORD."
        }
        val store = File(releaseStorePath)
        require(store.isAbsolute && store.isFile) { "KC_RELEASE_STORE_FILE must be an absolute keystore file path." }
        val certificate = try {
            val keys = KeyStore.getInstance(store, releaseStorePassword.toCharArray())
            if (!keys.isKeyEntry(releaseAlias) || keys.getKey(releaseAlias, releaseKeyPassword.toCharArray()) == null) {
                null
            } else {
                keys.getCertificate(releaseAlias) as? X509Certificate
            }
        } catch (_: Exception) {
            null
        }
        require(certificate != null) { "Cannot open the signing key. Verify the release keystore, alias, and passwords." }
        require(!releaseAlias.equals("androiddebugkey", ignoreCase = true) &&
            LdapName(certificate.subjectX500Principal.name).rdns.none {
                it.type.equals("CN", ignoreCase = true) && it.value.toString().equals("Android Debug", ignoreCase = true)
            }) {
            "Android distribution cannot be signed with an Android debug key."
        }
    }
}

tasks.configureEach {
    if (name == "preReleaseBuild") dependsOn(validateReleaseConfiguration)
}

android {
    namespace = "id.kantincerdas.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        manifestPlaceholders["kcFcmEnabled"] = fcmEnabled.toString()
        manifestPlaceholders["authEmailLinkHost"] = appLinksHost.ifEmpty { "unconfigured.invalid" }
        manifestPlaceholders["authOAuthScheme"] =
            if (localQa) "id.kantincerdas.localqa.oauth" else "id.kantincerdas.oauth"
        applicationId = "id.kantincerdas.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("distribution") {
            storeFile = releaseStorePath?.let(::File)
            storePassword = releaseStorePassword
            keyAlias = releaseAlias
            keyPassword = releaseKeyPassword
        }
    }

    buildTypes {
        release {
            if (localQa) applicationIdSuffix = ".localqa"
            signingConfig = signingConfigs.getByName(if (localQa) "debug" else "distribution")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Keep aligned with the BoM used by the pinned FlutterFire firebase_core 5.2.0.
    implementation(platform("com.google.firebase:firebase-bom:35.2.0"))
    implementation("com.google.firebase:firebase-messaging")
}

flutter {
    source = "../.."
}
