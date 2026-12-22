package io.github.empi69.guardian.background

import android.os.Handler
import android.os.Looper
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore

/** An alert waiting for the signed-in person's answer. */
data class UrgentAlert(
    val uid: String,
    val connectionId: String,
    val id: String,
    val name: String,
    val message: String,
    val at: Long,
    val hasLocation: Boolean = false,
) {
    /** Nobody sent it, so nobody is told. */
    val isTest get() = connectionId == TestNotice.CONNECTION

    /** Where a tap on it leads in Guardian. */
    val target get() = if (isTest) TestNotice.TARGET else "alert"
}

/** Said wherever an alert shows outside Guardian: the place itself is only in it. */
const val LOCATION_INCLUDED = "They included their location. Open Guardian to see it."

enum class Answer { NONE, SENDING, UNCONFIRMED, FAILED, CONFIRMED }

/**
 * The alerts on screen outside Guardian, shared by the overlay, the lock
 * screen and their notifications. Main thread only.
 */
object AlertCenter {
    private const val CONFIRM_TIMEOUT_MS = 20_000L

    private val main = Handler(Looper.getMainLooper())
    private val answers = mutableMapOf<String, Answer>()
    private val listeners = mutableSetOf<() -> Unit>()

    /** Newest first. */
    var alerts: List<UrgentAlert> = emptyList()
        private set

    /** Keeps the alert's notification in step with its answer. */
    var onAnswer: ((UrgentAlert, Answer) -> Unit)? = null

    fun answer(id: String): Answer = answers[id] ?: Answer.NONE

    fun listen(listener: () -> Unit) { listeners += listener }
    fun unlisten(listener: () -> Unit) { listeners -= listener }
    private fun changed() = listeners.toList().forEach { it() }

    fun add(alert: UrgentAlert) {
        alerts = (alerts.filter { it.id != alert.id } + alert).sortedByDescending(UrgentAlert::at)
        changed()
    }

    /** The server says it is answered (here or on another device), or gone. */
    fun settle(id: String, acknowledged: Boolean) {
        if (alerts.none { it.id == id }) return
        val asked = answers[id].let { it == Answer.SENDING || it == Answer.UNCONFIRMED }
        if (acknowledged && asked) set(id, Answer.CONFIRMED)
        else if (answers[id] != Answer.CONFIRMED) remove(id)
    }

    fun remove(id: String) {
        alerts = alerts.filter { it.id != id }
        answers -= id
        changed()
    }

    fun clear() {
        alerts = emptyList()
        answers.clear()
        changed()
    }

    private fun set(id: String, answer: Answer) {
        val alert = alerts.find { it.id == id } ?: return
        if (answers[id] == Answer.CONFIRMED) return
        answers[id] = answer
        onAnswer?.invoke(alert, answer)
        // On screen it says so first, then takes itself away.
        if (answer == Answer.CONFIRMED && listeners.isEmpty()) remove(id) else changed()
    }

    /** Tells the sender. Done only once the server has it. */
    fun acknowledge(alert: UrgentAlert) {
        when (answers[alert.id]) {
            Answer.SENDING, Answer.UNCONFIRMED, Answer.CONFIRMED -> return
            else -> {}
        }
        if (alert.isTest) {
            if (alerts.none { it.id == alert.id }) add(alert)
            return set(alert.id, Answer.CONFIRMED)
        }
        if (FirebaseAuth.getInstance().currentUser?.uid != alert.uid) return remove(alert.id)
        if (alerts.none { it.id == alert.id }) add(alert)
        set(alert.id, Answer.SENDING)
        FirebaseFirestore.getInstance()
            .collection("guardian_relationships").document(alert.connectionId)
            .collection("alerts").document(alert.id)
            .update("acknowledgedAt", FieldValue.serverTimestamp())
            .addOnSuccessListener { set(alert.id, Answer.CONFIRMED) }
            .addOnFailureListener { set(alert.id, Answer.FAILED) }
        // Firestore keeps it queued, so it may still arrive.
        main.postDelayed({
            if (answers[alert.id] == Answer.SENDING) set(alert.id, Answer.UNCONFIRMED)
        }, CONFIRM_TIMEOUT_MS)
    }
}
