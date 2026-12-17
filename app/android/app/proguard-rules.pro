# ML Kit: wtyczka google_mlkit_text_recognition kompiluje się z opcjonalnymi
# modelami (chiński, japoński, koreański, dewanagari), których aplikacja nie
# dołącza. Miara używa wyłącznie dołączonego modelu łacińskiego.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
