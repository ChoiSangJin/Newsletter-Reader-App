package com.choisangjin.newsletterreader

import com.google.android.gms.tasks.Task
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.common.MlKitException
import com.google.mlkit.nl.translate.TranslateLanguage
import com.google.mlkit.nl.translate.Translation
import com.google.mlkit.nl.translate.TranslatorOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutionException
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
                var stage = "setup"
                try {
                    val options = TranslatorOptions.Builder()
                        .setSourceLanguage(TranslateLanguage.ENGLISH)
                        .setTargetLanguage(TranslateLanguage.KOREAN)
                        .build()
                    val translator = Translation.getClient(options)
                    val translated = try {
                        stage = "download"
                        try {
                            awaitTask(translator.downloadModelIfNeeded())
                        } catch (error: MlKitException) {
                            val reason = downloadReason(error)
                            if (error.errorCode !in transientDownloadErrors &&
                                (reason == null || (reason !in 500..599 && reason !in retryableDownloadReasons))
                            ) {
                                throw error
                            }
                            awaitTask(translator.downloadModelIfNeeded())
                        }
                        stage = "inference"
                        texts.map { text ->
                            try {
                                awaitTask(translator.translate(text))
                            } catch (error: MlKitException) {
                                when (error.errorCode) {
                                    MlKitException.INVALID_ARGUMENT, MlKitException.OUT_OF_RANGE -> null
                                    else -> throw error
                                }
                            }
                        }
                    } finally {
                        translator.close()
                    }
                    runOnUiThread { result.success(translated) }
                } catch (error: Exception) {
                    val code = (error as? MlKitException)?.errorCode
                    val detail = mapOf(
                        "code" to code,
                        "downloadReason" to if (stage == "download") downloadReason(error) else null,
                    )
                    runOnUiThread { result.error("translation_$stage", null, detail) }
                }
            }
        }
    }

    private fun <T> awaitTask(task: Task<T>): T =
        try {
            Tasks.await(task)
        } catch (error: ExecutionException) {
            throw (error.cause as? MlKitException ?: error)
        }

    // ML Kit wraps Android DownloadManager failures as INTERNAL. Only expose
    // the numeric reason, never the exception message or newsletter text.
    private fun downloadReason(error: Exception): Int? =
        androidDownloadError.find(error.message.orEmpty())?.groupValues?.get(1)?.toIntOrNull()

    override fun onDestroy() {
        translationWorker.shutdownNow()
        super.onDestroy()
    }

    private companion object {
        val androidDownloadError =
            Regex("error code: ([0-9]+) from Android DownloadManager")
        val retryableDownloadReasons = setOf(408, 429, 1004, 1008)
        val transientDownloadErrors = setOf(
            MlKitException.NETWORK_ISSUE,
            MlKitException.UNAVAILABLE,
            MlKitException.DEADLINE_EXCEEDED,
        )
    }
}
