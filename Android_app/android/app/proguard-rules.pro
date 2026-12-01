# Aturan ProGuard/R8 untuk menjaga jembatan native Kotlin dan kelas Flutter saat rilis
-keep class com.albarokah.jws_al_barokah.** { *; }
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-dontwarn io.flutter.embedding.**
