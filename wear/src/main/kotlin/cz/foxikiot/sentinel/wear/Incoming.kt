package cz.foxikiot.sentinel.wear

/** What the listener of the phone's data does, without anything of Android, so that it can be tested. */
object Incoming {
    enum class Reaction { NOTHING, VIBRATE, NOTIFY }

    /** The numbers of the data item, as [value] reads them; a deleted item is no data. */
    fun numbers(gone: Boolean, value: () -> Numbers) = if (gone) Numbers() else value()

    /** For new details: a new critical finding vibrates, or is said by the watch's own notification where allowed. */
    fun react(d: Details, heard: Long?, now: Long, allowed: Boolean, zone: java.util.TimeZone = java.util.TimeZone.getDefault()) = when {
        !Buzz.wanted(d, heard, now, zone) -> Reaction.NOTHING
        d.own && allowed -> Reaction.NOTIFY
        else -> Reaction.VIBRATE
    }
}
