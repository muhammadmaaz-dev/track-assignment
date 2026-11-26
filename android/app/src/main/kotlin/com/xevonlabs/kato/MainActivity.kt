package com.xevonlabs.kato

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.xevonlabs.kato/pdf_thumbnail"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "renderPdfFirstPage") {
                val filePath = call.argument<String>("filePath")
                val outputPath = call.argument<String>("outputPath")
                val targetWidth = call.argument<Int>("width") ?: 400

                if (filePath == null || outputPath == null) {
                    result.error("INVALID_ARGS", "filePath and outputPath must not be null", null)
                    return@setMethodCallHandler
                }

                try {
                    val file = File(filePath)
                    if (!file.exists()) {
                        result.error("FILE_NOT_FOUND", "File does not exist: $filePath", null)
                        return@setMethodCallHandler
                    }

                    val pfd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
                    val renderer = PdfRenderer(pfd)
                    if (renderer.pageCount == 0) {
                        renderer.close()
                        pfd.close()
                        result.error("EMPTY_PDF", "PDF has 0 pages", null)
                        return@setMethodCallHandler
                    }

                    val page = renderer.openPage(0)
                    val scale = targetWidth.toFloat() / page.width.toFloat()
                    val targetHeight = (page.height * scale).toInt().coerceAtLeast(1)

                    val bitmap = Bitmap.createBitmap(targetWidth, targetHeight, Bitmap.Config.ARGB_8888)
                    bitmap.eraseColor(Color.WHITE)

                    page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)

                    val outFile = File(outputPath)
                    outFile.parentFile?.mkdirs()
                    val fos = FileOutputStream(outFile)
                    bitmap.compress(Bitmap.CompressFormat.JPEG, 85, fos)
                    fos.flush()
                    fos.close()

                    bitmap.recycle()
                    page.close()
                    renderer.close()
                    pfd.close()

                    result.success(outputPath)
                } catch (e: Exception) {
                    result.error("RENDER_ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
