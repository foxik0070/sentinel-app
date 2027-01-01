package cz.foxikiot.sentinel.wear

import kotlin.math.cos
import kotlin.math.sin

/**
 * An orthographic projection of fixed points on a globe that turns around its axis, seen a little from the north.
 * Sines and cosines of the points are computed once; a turn then costs a few multiplications per point.
 */
class Globe(latLon: List<Pair<Float, Float>>) {
    private val size = latLon.size
    private val sinLat = FloatArray(size) { sin(rad(latLon[it].first)) }
    private val cosLat = FloatArray(size) { cos(rad(latLon[it].first)) }
    private val sinLon = FloatArray(size) { sin(rad(latLon[it].second)) }
    private val cosLon = FloatArray(size) { cos(rad(latLon[it].second)) }

    private val sinTilt = sin(rad(TILT))
    private val cosTilt = cos(rad(TILT))

    /**
     * Writes x, y of the points of the near side into [into] (room for two per point) and returns how many numbers it
     * wrote. [lon] is the longitude in the middle; [seen] gets the index of each written point.
     */
    fun project(lon: Float, cx: Float, cy: Float, r: Float, into: FloatArray, seen: IntArray? = null): Int {
        val s0 = sin(rad(lon))
        val c0 = cos(rad(lon))
        var at = 0
        for (i in 0 until size) {
            val cosd = cosLon[i] * c0 + sinLon[i] * s0
            val sind = sinLon[i] * c0 - cosLon[i] * s0
            val front = sinTilt * sinLat[i] + cosTilt * cosLat[i] * cosd
            if (front <= 0f) continue
            seen?.set(at / 2, i)
            into[at++] = cx + r * cosLat[i] * sind
            into[at++] = cy - r * (cosTilt * sinLat[i] - sinTilt * cosLat[i] * cosd)
        }
        return at
    }

    companion object {
        private const val TILT = 25f
        private fun rad(degrees: Float) = degrees * (Math.PI.toFloat() / 180f)
    }
}
