package io.github.empi69.guardian.background

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NoticeLogicTest {
    private val guardian = Connection("r1", "Arjun", protectsMe = true)
    private val protectedPerson = Connection("r1", "Meera", protectsMe = false)

    private fun alert(id: String, at: Long, from: String = "them", acknowledged: Boolean = false) =
        AlertItem(id, from, "Needs help", at, acknowledged)

    private fun decide(
        state: ThreadState,
        markers: Markers = Markers(),
        inApp: Boolean = false,
        seen: Set<String> = emptySet(),
        settledUpTo: Long = 0,
        connection: Connection = guardian,
    ) = NoticeLogic.decide("me", connection, state, markers, inApp, seen, settledUpTo)

    @Test
    fun `a new alert is urgent once, and stays open until it is answered`() {
        val state = ThreadState(alerts = listOf(alert("a", 10)))
        val first = decide(state)
        assertEquals(Loudness.URGENT, first.show.single().loudness)
        assertEquals("alert-a", first.show.single().tag)

        val again = decide(state, first.markers)
        assertTrue(again.show.isEmpty())
        assertEquals(setOf("alert-a"), again.open)

        val answered = decide(ThreadState(alerts = listOf(alert("a", 10, acknowledged = true))), first.markers)
        assertTrue(answered.open.isEmpty())
    }

    @Test
    fun `own, answered and unconfirmed alerts say nothing`() {
        val decision = decide(
            ThreadState(alerts = listOf(alert("mine", 10, from = "me"), alert("done", 11, acknowledged = true), alert("new", 0))),
        )
        assertTrue(decision.show.isEmpty())
        assertTrue(decision.open.isEmpty())
    }

    @Test
    fun `several alerts missed while the phone was off are all shown, oldest first`() {
        val decision = decide(ThreadState(alerts = listOf(alert("b", 20), alert("a", 10), alert("old", 5))), Markers(alerts = 5))
        assertEquals(listOf("alert-a", "alert-b"), decision.show.map(Notice::tag))
        assertEquals(20, decision.markers.alerts)
    }

    @Test
    fun `an alert Guardian is showing is not repeated, only left as a quiet reminder`() {
        val state = ThreadState(alerts = listOf(alert("a", 10)))
        val open = decide(state, inApp = true)
        assertTrue(open.show.isEmpty())
        assertEquals(Markers(), open.markers)

        val left = decide(state, open.markers, seen = open.seenInApp)
        assertEquals(Loudness.QUIET, left.show.single().loudness)
        assertTrue(decide(state, left.markers, seen = left.seenInApp).show.isEmpty())
    }

    @Test
    fun `messages notify only when unread and from the other person`() {
        val mine = MessageItem("me", 30)
        val theirs = MessageItem("them", 20)
        assertEquals(
            listOf("messages-r1"),
            decide(ThreadState(messages = listOf(mine, theirs), readUpTo = 0)).show.map(Notice::tag),
        )
        val read = decide(ThreadState(messages = listOf(mine, theirs), readUpTo = 20))
        assertTrue(read.show.isEmpty())
        assertTrue(read.open.isEmpty())
        // Until it's known what they have read, nothing is claimed to be new.
        assertTrue(decide(ThreadState(messages = listOf(theirs))).show.isEmpty())
    }

    @Test
    fun `a swiped away message notice comes back only for a newer message`() {
        val first = decide(ThreadState(messages = listOf(MessageItem("them", 20)), readUpTo = 0))
        assertTrue(decide(ThreadState(messages = listOf(MessageItem("them", 20)), readUpTo = 0), first.markers).show.isEmpty())
        val more = ThreadState(messages = listOf(MessageItem("them", 25), MessageItem("them", 20)), readUpTo = 0)
        assertEquals(1, decide(more, first.markers).show.size)
    }

    @Test
    fun `with Guardian open, a message waits for its conversation to mark it read`() {
        val state = ThreadState(messages = listOf(MessageItem("them", 20)), readUpTo = 0)
        val waiting = decide(state, inApp = true)
        assertTrue(waiting.show.isEmpty())
        assertEquals(20L, waiting.waitingFor)
        assertEquals(Markers(), waiting.markers)

        // On another screen: nothing read it, so say so.
        assertEquals(1, decide(state, inApp = true, settledUpTo = 20).show.size)
        // A newer one gets its own time.
        val newer = ThreadState(messages = listOf(MessageItem("them", 22), MessageItem("them", 20)), readUpTo = 20)
        val next = decide(newer, inApp = true, settledUpTo = 20)
        assertTrue(next.show.isEmpty())
        assertEquals(22L, next.waitingFor)
        assertNull(decide(state.copy(readUpTo = 20), inApp = true, settledUpTo = 20).waitingFor)
    }

    @Test
    fun `a photo request reaches only the protected person, and goes once answered`() {
        val asked = ThreadState(photoAskedAt = 10)
        assertEquals(NoticeKind.PHOTO, decide(asked).show.single().kind)
        assertTrue(decide(asked, connection = protectedPerson).show.isEmpty())
        assertTrue(decide(asked, Markers(photos = 10)).show.isEmpty())
        assertTrue(decide(ThreadState(photoAskedAt = 0), Markers(photos = 10)).open.isEmpty())
        assertEquals(1, decide(ThreadState(photoAskedAt = 12), Markers(photos = 10)).show.size)
    }

    @Test
    fun `what was there when it was turned on is history`() {
        val state = ThreadState(
            alerts = listOf(alert("a", 10)), messages = listOf(MessageItem("them", 20)), readUpTo = 0, photoAskedAt = 5,
        )
        assertNull(NoticeLogic.baseline(guardian, state.copy(messages = null)))
        assertNull(NoticeLogic.baseline(guardian, state.copy(photoAskedAt = null)))
        val markers = NoticeLogic.baseline(guardian, state)!!
        assertEquals(Markers(10, 20, 5), markers)
        assertTrue(decide(state, markers).show.isEmpty())
        assertEquals(1, decide(state.copy(alerts = listOf(alert("b", 11))), markers).show.size)
    }

    @Test
    fun `an alert sent before the first load, after turning it on, is not history`() {
        val minute = 60_000_000L
        val on = 1_000 * minute
        val old = alert("old", on - 30 * minute)
        val done = alert("done", on + 3 * minute, acknowledged = true)
        val state = ThreadState(
            alerts = listOf(done, alert("new", on + minute), old),
            messages = listOf(MessageItem("them", on + 2 * minute), MessageItem("them", on - 30 * minute)),
            readUpTo = 0, photoAskedAt = on + minute,
        )
        val decision = decide(state, NoticeLogic.baseline(guardian, state, on)!!)
        assertEquals(listOf("alert-new", "messages-r1", "photo-r1"), decision.show.map(Notice::tag))
        // This phone's clock may be ahead.
        val ahead = NoticeLogic.baseline(guardian, state, on + 4 * minute)!!
        assertEquals("alert-new", decide(state, ahead).show.first().tag)
        // Long after: all of it was there already.
        assertTrue(decide(state, NoticeLogic.baseline(guardian, state, on + 60 * minute)!!).show.isEmpty())
    }

    @Test
    fun `an unanswered alert comes back quietly when its notification is gone`() {
        val state = ThreadState(alerts = listOf(alert("b", 20), alert("a", 10), alert("done", 5, acknowledged = true)))
        val restarted = decide(state, Markers(alerts = 20))
        assertTrue(restarted.show.isEmpty())
        val back = NoticeLogic.reminders(state, restarted, showing = setOf("alert-b"))
        assertEquals(listOf("alert-a"), back.map(Notice::tag))
        assertEquals(Loudness.QUIET, back.single().loudness)
        // What is being shown right now isn't said twice.
        assertTrue(NoticeLogic.reminders(state, decide(state), showing = emptySet()).isEmpty())
    }

    @Test
    fun `markers survive a restart, and nonsense is ignored`() {
        assertEquals(Markers(1, 2, 3), Markers.decode(Markers(1, 2, 3).encode()))
        assertNull(Markers.decode("1,2"))
        assertNull(Markers.decode(null))
    }

    @Test
    fun `names are readable and never an email`() {
        assertEquals("Arjun", NoticeLogic.nameOf(" Arjun ", true))
        assertEquals("Your guardian", NoticeLogic.nameOf(null, true))
        assertEquals("Someone you protect", NoticeLogic.nameOf("  ", false))
        assertEquals(80, NoticeLogic.nameOf("x".repeat(200), true).length)
    }

    @Test
    fun `ages match the app's words`() {
        fun age(minutes: Long) = NoticeLogic.age(0, minutes * 60_000)
        assertEquals("just now", age(0))
        assertEquals("1 minute ago", age(1))
        assertEquals("59 minutes ago", age(59))
        assertEquals("2 hours ago", age(125))
        assertEquals("1 day ago", age(24 * 60))
        assertEquals("just now", NoticeLogic.age(5_000_000, 0))
    }
}
