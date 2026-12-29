package com.example.waveform

import android.content.ContentValues
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.util.Log
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.example.waveform/metadata",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getMediaMetadata" -> extractMediaMetadata(call, result)
                "updateMediaMetadata" -> updateMediaMetadata(call, result)
                else -> result.notImplemented()
            }
        }
    }

    private fun updateMediaMetadata(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments as? Map<*, *> ?: run {
            result.success(mapOf("updated" to false, "message" to "Missing arguments"))
            return
        }
        val contentUri = args["contentUri"] as? String
        val filePath = args["filePath"] as? String

        Thread {
            try {
                val values = ContentValues().apply {
                    put(MediaStore.Audio.Media.TITLE, args["title"] as? String ?: "")
                    put(MediaStore.Audio.Media.ARTIST, args["artist"] as? String ?: "")
                    put(MediaStore.Audio.Media.ALBUM, args["album"] as? String ?: "")
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        put(MediaStore.Audio.Media.GENRE, args["genre"] as? String ?: "")
                    }
                }

                var updated = 0
                if (!contentUri.isNullOrBlank()) {
                    try {
                        updated = contentResolver.update(
                            Uri.parse(contentUri),
                            values,
                            null,
                            null,
                        )
                    } catch (e: SecurityException) {
                        Log.w("WaveformMetadata", "MediaStore URI update denied", e)
                    } catch (e: Exception) {
                        Log.w("WaveformMetadata", "MediaStore URI update failed", e)
                    }
                }
                if (updated == 0 && !filePath.isNullOrBlank()) {
                    try {
                        updated = contentResolver.update(
                            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                            values,
                            "${MediaStore.Audio.Media.DATA} = ?",
                            arrayOf(filePath),
                        )
                    } catch (e: SecurityException) {
                        Log.w("WaveformMetadata", "MediaStore path update denied", e)
                    } catch (e: Exception) {
                        Log.w("WaveformMetadata", "MediaStore path update failed", e)
                    }
                }
                result.success(
                    mapOf(
                        "updated" to (updated > 0),
                        "message" to if (updated > 0) null else "File tags are read-only on this device",
                    ),
                )
            } catch (e: Exception) {
                Log.w("WaveformMetadata", "Error updating metadata", e)
                result.success(mapOf("updated" to false, "message" to e.message))
            }
        }.start()
    }

    private fun extractMediaMetadata(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments as? Map<*, *> ?: run {
            result.success(null)
            return
        }
        val filePath = args["filePath"] as? String
        val contentUri = args["contentUri"] as? String

        Thread {
            val retriever = MediaMetadataRetriever()
            try {
                var set = false
                if (!contentUri.isNullOrBlank()) {
                    try {
                        retriever.setDataSource(this, Uri.parse(contentUri))
                        set = true
                    } catch (_: Exception) {
                        set = false
                    }
                }
                if (!set && !filePath.isNullOrBlank()) {
                    try {
                        retriever.setDataSource(filePath)
                        set = true
                    } catch (_: Exception) {
                        set = false
                    }
                }
                if (!set) {
                    result.success(null)
                    return@Thread
                }

                val durationMs = try {
                    retriever
                        .extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                        ?.toLongOrNull()
                        ?.toInt()
                } catch (_: Exception) {
                    null
                }

                val artwork = try {
                    retriever.embeddedPicture
                } catch (_: Exception) {
                    null
                }

                result.success(
                    mapOf(
                        "durationMs" to durationMs,
                        "artwork" to artwork,
                    ),
                )
            } catch (e: Exception) {
                Log.w("WaveformMetadata", "Error extracting metadata", e)
                result.success(null)
            } finally {
                try {
                    retriever.release()
                } catch (_: Exception) {
                    // Ignore release failures.
                }
            }
        }.start()
    }
}
