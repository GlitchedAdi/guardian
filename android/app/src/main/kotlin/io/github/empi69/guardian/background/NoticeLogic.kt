package io.github.empi69.guardian.background

// What to notify, given what is known. No Android or Firebase here, so it can
// be tested on its own. Times are server times in microseconds since 1970
// (0: never), which is what Firestore keeps.

/** An accepted connection, seen from the signed-in person's side. */
data class Connection(val id: String, val name: String, val protectsMe: Boolean) {
    val isTest get() = id == TestNotice.CONNECTION
}

data class AlertItem(
    val id: String,
    val senderUid: String,
    val message: String,
    val at: Long,
    val acknowledged: Boolean,
    /** The sender included where they were. */
    val hasLocation: Boolean = false,
)

data class MessageItem(val senderUid: String, val at: Long)

/** One connection's newest items. Null until the server has answered. */
data class ThreadState(
    val alerts: List<AlertItem>? = null,
    val messages: List<MessageItem>? = null,
    /** Up to when the signed-in person has read the messages. */
    val readUpTo: Long? = null,
    /** When a photo was asked for, while the request is unanswered; else 0. */
    val photoAskedAt: Long? = null,
)

/** Everything up to these times was already dealt with on this phone. */
data class Markers(val alerts: Long = 0, val messages: Long = 0, val photos: Long = 0) {
    fun encode() = "$alerts,$messages,$photos"

    companion object {
        fun decode(text: String?): Markers? {
            val parts = text?.split(',')?.mapNotNull(String::toLongOrNull)
            return if (parts?.size == 3) Markers(parts[0], parts[1], parts[2]) else null
        }
    }
}

enum class Loudness { URGENT, NORMAL, QUIET }

enum class NoticeKind { ALERT, MESSAGE, PHOTO }

data class Notice(
    val kind: NoticeKind,
    val tag: String,
    val loudness: Loudness,
    val alert: AlertItem? = null,
)

data class Decision(
    val show: List<Notice>,
    /** Tags that still need the person; any other notification goes. */
    val open: Set<String>,
    val markers: Markers,
    /** Alerts the open app has shown them. */
    val seenInApp: Set<String>,
    /** A message the open app may be about to mark as read: look again. */
    val waitingFor: Long? = null,
)

object NoticeLogic {
    // The same tags as functions/notify.js, so a pushed notice and one from
    // here replace each other.
    fun alertTag(alertId: String) = "alert-$alertId"
    fun messageTag(connectionId: String) = "messages-$connectionId"
    fun photoTag(connectionId: String) = "photo-$connectionId"

    /**
     * [inApp]: Guardian is open in front of the person. It shows alerts
     * itself, and marks messages as read when their conversation is open;
     * those up to [settledUpTo] have had time for that.
     */
    fun decide(
        me: String,
        connection: Connection,
        state: ThreadState,
        markers: Markers,
        inApp: Boolean,
        seenInApp: Set<String> = emptySet(),
        settledUpTo: Long = 0,
    ): Decision {
        val show = mutableListOf<Notice>()
        val open = mutableSetOf<String>()
        val seen = seenInApp.toMutableSet()
        var next = markers
        var waitingFor: Long? = null

        for (alert in state.alerts.orEmpty().sortedBy(AlertItem::at)) {
            if (alert.senderUid == me || alert.acknowledged || alert.at == 0L) continue
            val tag = alertTag(alert.id)
            open += tag
            if (alert.at <= markers.alerts) continue
            if (inApp) {
                seen += alert.id
                continue
            }
            // Seen but not answered: a reminder, without taking over.
            val loudness = if (alert.id in seen) Loudness.QUIET else Loudness.URGENT
            show += Notice(NoticeKind.ALERT, tag, loudness, alert)
            next = next.copy(alerts = maxOf(next.alerts, alert.at))
        }

        val readUpTo = state.readUpTo
        if (readUpTo != null) {
            val unread = state.messages.orEmpty()
                .filter { it.senderUid != me && it.at > readUpTo }
                .map(MessageItem::at)
            if (unread.isNotEmpty()) open += messageTag(connection.id)
            val fresh = unread.filter { it > markers.messages }
            val ready = if (inApp) fresh.filter { it <= settledUpTo } else fresh
            if (ready.isNotEmpty()) {
                show += Notice(NoticeKind.MESSAGE, messageTag(connection.id), Loudness.NORMAL)
                next = next.copy(messages = ready.max())
            }
            waitingFor = (fresh - ready.toSet()).maxOrNull()
        }

        val asked = state.photoAskedAt ?: 0
        if (connection.protectsMe && asked > 0) {
            open += photoTag(connection.id)
            if (asked > markers.photos) {
                val loudness = if (inApp) Loudness.QUIET else Loudness.NORMAL
                show += Notice(NoticeKind.PHOTO, photoTag(connection.id), loudness)
                next = next.copy(photos = asked)
            }
        }
        return Decision(show, open, next, seen, waitingFor)
    }

    /**
     * Markers for a connection that already existed when this was turned on:
     * what is there now is history, except what came after [since] and was
     * never dealt with. The first load can be long after turning it on. Null
     * until everything has loaded.
     */
    fun baseline(connection: Connection, state: ThreadState, since: Long = Long.MAX_VALUE): Markers? {
        val alerts = state.alerts ?: return null
        val messages = state.messages ?: return null
        val photo = if (connection.protectsMe) state.photoAskedAt ?: return null else 0
        // The phone's clock against the server's.
        val from = since - CLOCK_ALLOWANCE
        fun upTo(all: List<Long>, missed: List<Long>) =
            missed.filter { it > from }.minOrNull()?.let { it - 1 } ?: all.maxOrNull() ?: 0
        return Markers(
            alerts = upTo(alerts.map(AlertItem::at), alerts.filterNot(AlertItem::acknowledged).map(AlertItem::at)),
            // Read ones say nothing, whatever the marker is.
            messages = upTo(messages.map(MessageItem::at), messages.map(MessageItem::at)),
            photos = if (photo > from) photo - 1 else photo,
        )
    }

    private const val CLOCK_ALLOWANCE = 5 * 60 * 1_000_000L

    /**
     * Unanswered alerts whose notification is gone, as after a restart: put
     * back without a sound. [showing] is the tags on the phone now.
     */
    fun reminders(state: ThreadState, decision: Decision, showing: Set<String>): List<Notice> {
        val there = showing + decision.show.map(Notice::tag)
        return state.alerts.orEmpty().sortedBy(AlertItem::at).mapNotNull {
            val tag = alertTag(it.id)
            if (tag in decision.open && tag !in there) Notice(NoticeKind.ALERT, tag, Loudness.QUIET, it) else null
        }
    }

    /** The other person, always something readable. Never their email. */
    fun nameOf(shared: String?, protectsMe: Boolean): String {
        val name = shared?.trim()?.takeIf(String::isNotEmpty)
            ?: return if (protectsMe) "Your guardian" else "Someone you protect"
        return if (name.length <= 80) name else name.take(79).trimEnd() + "…"
    }

    /** "just now", "4 minutes ago": the same words as LocationText.age. */
    fun age(atMicros: Long, nowMillis: Long): String {
        val minutes = (nowMillis - atMicros / 1000) / 60_000
        fun say(n: Long, unit: String) = "$n $unit${if (n == 1L) "" else "s"} ago"
        return when {
            minutes < 1 -> "just now"
            minutes < 60 -> say(minutes, "minute")
            minutes < 24 * 60 -> say(minutes / 60, "hour")
            else -> say(minutes / (24 * 60), "day")
        }
    }
}
