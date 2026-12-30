package cz.foxikiot.sentinel

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.Log
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.LuminanceSource
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.GlobalHistogramBinarizer
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader

/** The QR code in a picture the person chose. The picture is only read, nothing of it is stored. */
object QrPicture {
    private const val MOST_BYTES = 50_000_000L

    /** Some formats (interlaced PNG, WebP) are first unpacked whole. A photo of 50 megapixels has a little more. */
    private const val MOST_PIXELS = 51_000_000L

    /** Decoded at most in this size: about 40 MB of memory for the moment, whatever the picture has. */
    private const val PIXELS = 4_000_000L

    class Unreadable : Exception()

    /** The text of the code, or null when there is none. Slow, never on the main thread. */
    fun read(context: Context, uri: Uri): String? {
        val length = context.contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: throw Unreadable()
        if (length > MOST_BYTES) throw Unreadable()
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        decode(context, uri, size)
        val all = size.outWidth.toLong() * size.outHeight
        if (size.outWidth <= 0 || size.outHeight <= 0 || all > MOST_PIXELS) throw Unreadable()
        var step = 1
        while (all / step / step > PIXELS) step *= 2
        val picture = decode(context, uri, BitmapFactory.Options().apply {
            inSampleSize = step
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }) ?: throw Unreadable()
        val w = picture.width
        val h = picture.height
        val pixels = IntArray(w * h)
        picture.getPixels(pixels, 0, w, 0, 0, w, h)
        picture.recycle()
        for (n in pixels.indices) if (pixels[n] ushr 24 < 128) pixels[n] = -1 // transparent is white
        return find(RGBLuminanceSource(w, h, pixels))
    }

    private fun decode(context: Context, uri: Uri, options: BitmapFactory.Options) =
        context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }

    /** A turned code is found by its three corners, only a light one on dark needs its own try. */
    private fun find(source: LuminanceSource): String? {
        for (s in listOf(source, source.invert())) {
            for (bits in listOf(HybridBinarizer(s), GlobalHistogramBinarizer(s))) {
                try {
                    return QRCodeReader().decode(BinaryBitmap(bits), mapOf(DecodeHintType.TRY_HARDER to true)).text
                } catch (e: ReaderException) {
                    Log.d("Sentinel", "QR: ${e.javaClass.simpleName}")
                }
            }
        }
        return null
    }
}
