# flutter_local_notifications stores planned notifications with Gson, which reads the names of the fields.
-keep class com.dexterous.** { *; }
-keepattributes Signature, *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
