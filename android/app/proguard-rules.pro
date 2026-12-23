# Keep youtubedl-android, ffmpeg wrapper, and shared helpers
-keep class com.yausername.** { *; }
-dontwarn com.yausername.**

# Keep Apache Commons Compress (ExtraFieldUtils reflectively registers ZipExtraField
# implementations via Class.newInstance() inside <clinit>) and Commons IO
-keep class org.apache.commons.compress.** { *; }
-keep class org.apache.commons.io.** { *; }
-dontwarn org.apache.commons.**

# Keep Jackson JSON mapping used internally by youtubedl-android
-keep class com.fasterxml.jackson.** { *; }
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
-dontwarn com.fasterxml.jackson.**

# Keep app bridge classes, foreground service, and cancel receiver
-keep class com.medyaindir.medya_indir.** { *; }
