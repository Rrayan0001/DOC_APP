# Keep Flutter/ML Kit entry points and their reflection-based wiring.
-keep class io.flutter.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.** { *; }
-keep class com.google.mlkit.vision.text.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**

# Hive / secure storage
-keep class org.hive2.** { *; }
-keep class androidx.security.** { *; }

# pdfrx native
-keep class com.shockwave.** { *; }

# Optional Play Core classes not used by this app.
-dontwarn com.google.android.play.core.**
