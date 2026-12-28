# Flutter ProGuard / R8 Rules
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,Exceptions,SourceFile,LineNumberTable
-keep class io.flutter.** { *; }
-dontwarn io.flutter.**

# App native bridge, widgets, foreground service, and BarcodeScannerActivity
-keep class com.victorengineer.foodtracker.** { *; }

# Kotlin runtime & coroutines
-keep class kotlin.Metadata { *; }
-keepclassmembers class kotlin.Metadata { *; }
-dontwarn kotlin.**
-dontwarn kotlinx.**

# AndroidX Startup, Core, Activity, CameraX & ExifInterface
-keep class androidx.startup.** { *; }
-dontwarn androidx.startup.**
-keep class androidx.exifinterface.** { *; }
-dontwarn androidx.exifinterface.**
-keep class androidx.camera.** { *; }
-dontwarn androidx.camera.**
-keep class * implements androidx.camera.core.impl.CameraFactory { *; }
-keep class * implements androidx.camera.core.impl.CameraDeviceSurfaceManager { *; }
-keep class * implements androidx.camera.core.impl.UseCaseConfigFactory { *; }

# AndroidX WorkManager & Room Database
-keep class androidx.work.** { *; }
-dontwarn androidx.work.**
-keep class * extends androidx.room.RoomDatabase { *; }
-dontwarn androidx.room.**
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keepclassmembers class androidx.work.impl.WorkDatabase_Impl {
    public <init>();
}
-keep class * extends androidx.work.Worker { *; }
-keep class * extends androidx.work.ListenableWorker { *; }

# Bundled Google ML Kit (Latin Text Recognition & Barcode Scanning)
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**
-keep class com.google.android.libraries.vision.** { *; }
-dontwarn com.google.android.libraries.vision.**
-keep class com.google.android.odml.** { *; }
-dontwarn com.google.android.odml.**
-keep class com.google.photos.vision.** { *; }
-dontwarn com.google.photos.vision.**
-keepclassmembers class * extends com.google.android.gms.internal.mlkit_vision_text_bundled_common.zbuf { *; }
-keepclassmembers class * extends com.google.android.gms.internal.mlkit_vision_barcode_bundled.zzeh { *; }
-dontwarn com.google.android.play.core.**
-dontwarn com.google.firebase.**

# SQLite (sqflite)
-keep class com.tekartik.sqflite.** { *; }
-dontwarn com.tekartik.sqflite.**
-keep class org.sqlite.** { *; }
-dontwarn org.sqlite.**

# Secure Storage & Cryptography (flutter_secure_storage / Tink)
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-dontwarn com.it_nomads.fluttersecurestorage.**
-keep class androidx.security.crypto.** { *; }
-dontwarn androidx.security.crypto.**
-keep class com.google.crypto.tink.** { *; }
-dontwarn com.google.crypto.tink.**

# Home Widget
-keep class es.antonborri.home_widget.** { *; }
-dontwarn es.antonborri.home_widget.**

# Local Notifications & Gson reflection
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-dontwarn com.dexterous.flutterlocalnotifications.**
-keep class com.google.gson.** { *; }
-dontwarn com.google.gson.**
-keepclassmembers,allowobfuscation class * {
    @com.google.gson.annotations.SerializedName <fields>;
}

# Remaining Flutter plugins
-keep class io.flutter.plugins.imagepicker.** { *; }
-keep class io.flutter.plugins.pathprovider.** { *; }
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-keep class io.flutter.plugins.urllauncher.** { *; }
-keep class com.mr.flutter.plugin.filepicker.** { *; }
-dontwarn com.mr.flutter.plugin.filepicker.**

# Optional compile-only annotations & JDK classes
-dontwarn javax.annotation.**
-dontwarn com.google.errorprone.annotations.**
-dontwarn org.checkerframework.**
-dontwarn org.codehaus.mojo.animal_sniffer.**
-dontwarn org.conscrypt.**
-dontwarn org.bouncycastle.**
-dontwarn org.openjsse.**
