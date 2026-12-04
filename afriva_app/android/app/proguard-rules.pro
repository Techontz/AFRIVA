# WorkManager (pulled in by ad / Play SDKs) creates its Room database by reflection
# (WorkDatabase_Impl). R8 strips it otherwise and the app crashes on start.
-keep class androidx.work.** { *; }
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.room.** { *; }
-dontwarn androidx.work.**

# AppLovin MAX: mediation adapters are found by class name at runtime.
-keep class com.applovin.** { *; }
-keep interface com.applovin.** { *; }
-dontwarn com.applovin.**

# Unity Ads (mediated through MAX)
-keep class com.unity3d.ads.** { *; }
-keep class com.unity3d.services.** { *; }
-dontwarn com.unity3d.**

# Google IMA SDK (VAST pre-rolls)
-keep class com.google.ads.interactivemedia.** { *; }
-keep interface com.google.ads.interactivemedia.** { *; }
-dontwarn com.google.ads.interactivemedia.**

# Advertising id lookup used by the ad SDKs
-keep class com.google.android.gms.ads.identifier.** { *; }

# Google Sign-In (Credential Manager). The release build obfuscated these classes, so the
# account picker opened but the chosen account's ID token was never handed back to the app.
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** { *; }
-keep class androidx.credentials.** { *; }
-keep class com.google.android.libraries.identity.googleid.** { *; }
-keep class com.google.android.gms.auth.** { *; }
-keep class com.google.android.gms.common.** { *; }
-keep class io.flutter.plugins.googlesignin.** { *; }
-dontwarn androidx.credentials.**
-dontwarn com.google.android.libraries.identity.googleid.**

# AppLovin OMID attestation references the optional Amazon Privacy Pass SDK (not shipped).
-dontwarn com.amazon.privacypass.**
