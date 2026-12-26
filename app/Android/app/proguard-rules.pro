-keeppackagenames **
-keep class skip.** { *; }
-keep class tools.skip.** { *; }
-keep class kotlin.jvm.functions.** {*;}
# Swift looks up bridged Kotlin methods by JNI signature, so types in those signatures
# (e.g. kotlinx.coroutines.Job, kotlin.coroutines.Continuation) must keep their names.
-keep class kotlin.coroutines.** { *; }
-keep class kotlinx.coroutines.** { *; }
-keep class com.sun.jna.** { *; }
-dontwarn java.awt.**
-keep class * implements com.sun.jna.** { *; }
-keep class * implements skip.bridge.** { *; }
-keep class **._ModuleBundleAccessor_* { *; }
-keep class apoorva.module.** { *; }
# Google sign-in on Android goes through Firebase's OAuth provider (a Custom Tab activity found by name),
# and Swift reaches the Firebase Auth classes by JNI signature, so R8 must not rename or strip them in release.
-keep class com.google.firebase.auth.** { *; }
-keep class com.google.android.gms.auth.** { *; }
-dontwarn com.google.firebase.auth.**
