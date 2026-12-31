# Reglas de R8 de la app.
#
# google_mlkit_text_recognition referencia los reconocedores OPCIONALES de
# chino, devanagari, japonés y coreano, que solo existen si se añaden sus
# dependencias. LILI usa el reconocedor latino: se silencian las referencias
# (regla generada por AGP en build/app/outputs/mapping/release/missing_rules.txt).
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# lili_llm: la librería nativa se carga por FFI desde Dart (sin JNI), así
# que R8 no necesita conservar clases Java para ella.
