# O motor nativo (JNI) acha os métodos pelo nome da classe: renomear aqui deixa o app mudo.
-keep class com.interbus.ondaplayer.engine.** { *; }
-keepclasseswithmembernames class * { native <methods>; }
-keepattributes SourceFile,LineNumberTable
