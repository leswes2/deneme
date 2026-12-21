-repackageclasses 'a.b'
-flattenpackagehierarchy
-allowaccessmodification
-overloadaggressively
-useuniqueclassmembernames

-assumenosideeffects class android.util.Log {
    public static *** d(...);
    public static *** v(...);
    public static *** i(...);
}

-keep class com.hukumdar.app.MainActivity { *; }
-keep class com.hukumdar.app.RatService { *; }
-keep class com.hukumdar.app.BootReceiver { *; }

-keepattributes *Annotation*
-keepattributes Signature
-keepattributes InnerClasses
