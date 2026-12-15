package com.choisangjin.newsletterreader

import com.google.android.gms.tasks.Tasks
import com.google.mlkit.nl.translate.TranslateLanguage
import com.google.mlkit.nl.translate.Translation
import com.google.mlkit.nl.translate.TranslatorOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val translationWorker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "newsletter_reader/translation",
        ).setMethodCallHandler { call, result ->
            if (call.method != "englishToKorean") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val texts = call.arguments<List<String>>()
            if (texts == null) {
                result.error("invalid_arguments", null, null)
                return@setMethodCallHandler
            }
            translationWorker.execute {
                try {
                    val options = TranslatorOptions.Builder()
                        .setSourceLanguage(TranslateLanguage.ENGLISH)
                        .setTargetLanguage(TranslateLanguage.KOREAN)
                        .build()
                    val translator = Translation.getClient(options)
                    val translated = try {
                        Tasks.await(translator.downloadModelIfNeeded())
                        texts.map { Tasks.await(translator.translate(it)) }
                    } finally {
                        translator.close()
                    }
                    runOnUiThread { result.success(translated) }
                } catch (_: Exception) {
                    runOnUiThread { result.error("translation_failed", null, null) }
                }
            }
        }
    }

    override fun onDestroy() {
        translationWorker.shutdownNow()
        super.onDestroy()
    }
}
