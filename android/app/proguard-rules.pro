# Firebase Auth / Firestore rules
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }

# Razorpay rules
-keep class com.razorpay.** {*;}
-dontwarn com.razorpay.**
-keepclasseswithmembers class * {
  public <init>(android.app.Activity);
}
-keep class com.google.android.gms.wallet.** {*;}

# Flutter
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Ignore Play Core warnings (Deferred Components)
-dontwarn com.google.android.play.core.**
