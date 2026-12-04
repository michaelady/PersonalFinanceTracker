# R8 rules for the Zentho release bundle.
# Flutter's Gradle plugin also adds flutter_proguard_rules.pro and
# proguard-android-optimize.txt. Firebase and Play services AARs contribute
# their own consumer rules. The keeps below cover entry points those files
# do not always see from Dart.

# Flutter embedding, JNI, and generated plugin registrant.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
-dontwarn io.flutter.embedding.**
-dontwarn io.flutter.plugin.**

# google_sign_in has no consumer ProGuard file. Credential Manager and the
# Google ID library are reached by reflection from the plugin.
-keep class io.flutter.plugins.googlesignin.** { *; }
-keep class com.google.android.gms.auth.** { *; }
-keep class com.google.android.gms.common.** { *; }
-keep class com.google.android.libraries.identity.googleid.** { *; }
-keep class androidx.credentials.** { *; }
-dontwarn com.google.android.libraries.identity.googleid.**
-dontwarn androidx.credentials.**

# FlutterFire JNI wrappers. The Firebase Android AARs add their own consumer
# rules for the Java SDK.
-keep class io.flutter.plugins.firebase.** { *; }
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.tasks.** { *; }
-keep class com.google.android.play.core.integrity.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.play.core.**

# Optional Play Feature Delivery classes referenced by some Firebase versions.
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**
