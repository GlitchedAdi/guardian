package io.github.empi69.guardian.background

import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import com.google.firebase.Timestamp
import com.google.firebase.firestore.DocumentReference
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import com.google.firebase.firestore.ListenerRegistration
import com.google.firebase.firestore.MetadataChanges
import com.google.firebase.firestore.Query
import com.google.firebase.firestore.QuerySnapshot
import io.github.empi69.guardian.MainActivity
import io.github.empi69.guardian.R

/**
 * Keeps Firestore listeners open while Guardian is closed, so an alert or a
 * message can reach this phone without a server sending it.
 *
 * It shares the app's Firestore instance and sign-in. That is safe as long as
 * the app keeps Firestore's default settings: the plugin sets its settings on
 * the same instance, which throws once it is in use unless they are equal.
 */
class BackgroundAlertsService : Service() {
    private val main = Handler(Looper.getMainLooper())
    private lateinit var store: BackgroundAlertsStore

    private var db: FirebaseFirestore? = null
    private var uid: String? = null
    private val listeners = mutableListOf<ListenerRegistration>()
    private val threads = mutableMapOf<String, Thread>()

    // Null until the server has answered.
    private var asGuardian: List<Connection>? = null
    private var asProtected: List<Connection>? = null
    private var online: Boolean? = null
    private var retries = 0
    private var wakeLock: PowerManager.WakeLock? = null

    private var hasNetwork = true
    private val network = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) { main.post { onNetwork(true) } }
        override fun onLost(network: Network) { main.post { onNetwork(false) } }
    }

    /** What is being refused: [CONNECTIONS], or a connection's id. */
    private val troubled = mutableSetOf<String>()
    /** Refusals in a row, per connection. */
    private val refusals = mutableMapOf<String, Int>()
    private var working = true
    /** The service can start before notifications are allowed. */
    private var statusShown = false

    /** Connections whose unanswered alerts are known to be on the phone. */
    private val reminded = mutableSetOf<String>()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        store = BackgroundAlertsStore(this)
        BackgroundAlerts.createChannels(this)
        BackgroundAlerts.watchAccount(this)
        running = this
        val connectivity = getSystemService(ConnectivityManager::class.java)
        hasNetwork = connectivity.activeNetwork != null
        try {
            connectivity.registerDefaultNetworkCallback(network)
        } catch (error: RuntimeException) {
            // Can't tell: stay awake as if there always is one.
            BackgroundAlerts.log("Not told about the network", error)
            hasNetwork = true
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Promised to the system when it was started, even if it stops next.
        if (!goForeground()) return stop()
        if (!BackgroundAlerts.shouldRun(this)) return stop()
        BackgroundAlertsReceiver.scheduleChecks(this)
        attach()
        return START_STICKY
    }

    private fun stop(): Int {
        BackgroundAlertsReceiver.cancelChecks(this)
        stopSelf()
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        try {
            getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(network)
        } catch (_: IllegalArgumentException) {
            // Was never registered.
        }
        detach()
        main.removeCallbacksAndMessages(null)
        if (!BackgroundAlerts.shouldRun(this)) {
            BackgroundAlertsReceiver.cancelChecks(this)
            BackgroundAlerts.clearAll(this)
        }
        if (running === this) running = null
        super.onDestroy()
    }

    private fun goForeground(): Boolean = try {
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
        } else {
            0
        }
        ServiceCompat.startForeground(this, STATUS_ID, status(), type)
        statusShown = BackgroundAlerts.canNotify(this)
        true
    } catch (error: RuntimeException) {
        BackgroundAlerts.log("Not allowed in the foreground", error)
        false
    }

    private fun status() = NotificationCompat.Builder(this, BackgroundAlerts.SERVICE_CHANNEL)
        .setSmallIcon(R.drawable.ic_stat_guardian)
        .setContentTitle(
            when {
                online == false -> "This phone is offline"
                !working -> "Alerts aren't arriving"
                else -> "Alerts while closed are on"
            },
        )
        .setContentText(
            when {
                online == false -> "Alerts and messages arrive once it's back online."
                !working -> "Guardian can't check for alerts right now. Open it to try again."
                else -> "Guardian is watching for alerts and messages."
            },
        )
        .apply {
            // Opens the page; sending still takes a tap there.
            val me = BackgroundAlerts.currentUid() ?: return@apply
            addAction(
                0, "Send an alert",
                BackgroundAlerts.openPending(this@BackgroundAlertsService, me, BackgroundAlerts.SEND_ALERT),
            )
        }
        .setOngoing(true)
        .setShowWhen(false)
        .setSilent(true)
        .setContentIntent(
            PendingIntent.getActivity(
                this, 2,
                Intent(this, MainActivity::class.java)
                    .setAction(Intent.ACTION_MAIN)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        )
        .build()

    // ── Listening ────────────────────────────────────────────────────────────

    /**
     * Listens for whoever is signed in. Does nothing when it already does,
     * unless the plugin has closed the instance under it: that happens each
     * time Guardian is opened again in this process, and is silent.
     */
    private fun attach() {
        val current = BackgroundAlerts.currentUid() ?: return
        val instance = FirebaseFirestore.getInstance()
        if (uid == current && db === instance) return
        detach()
        uid = current
        db = instance
        val relationships = instance.collection("guardian_relationships")
        ifOpen {
            // The same queries as RelationshipService, which the rules allow.
            listen(relationships.whereEqualTo("guardianUid", current).whereEqualTo("status", "accepted")) {
                asGuardian = it.documents.map { d -> connection(d, protectsMe = false) }
                onConnections()
            }
            listen(relationships.whereEqualTo("protectedPersonUid", current).whereEqualTo("status", "accepted")) {
                asProtected = it.documents.map { d -> connection(d, protectsMe = true) }
                onConnections()
            }
        }
    }

    /**
     * The plugin may close the instance at any moment while Guardian starts,
     * and listening to a closed one throws. Then begin again on the new one.
     */
    private fun ifOpen(listen: () -> Unit) = try {
        listen()
    } catch (error: IllegalStateException) {
        BackgroundAlerts.log("The instance was closed", error)
        main.post {
            detach()
            main.postDelayed(::check, REOPEN_MS)
        }
        Unit
    }

    private fun detach() {
        listeners.forEach(ListenerRegistration::remove)
        listeners.clear()
        threads.values.forEach(Thread::close)
        threads.clear()
        troubled.clear()
        asGuardian = null
        asProtected = null
        uid = null
        db = null
        stayAwake(false)
    }

    private fun retry(error: FirebaseFirestoreException) {
        BackgroundAlerts.log("Listening failed: ${error.code}")
        if (uid == null) return
        detach()
        inTrouble(CONNECTIONS)
        main.postDelayed(::check, backoff(retries++))
    }

    private fun backoff(refusals: Int) = minOf(RETRY_MS shl minOf(refusals, 5), RETRY_MAX_MS)

    /** Only say so when it lasts: a connection that just ended is refused too. */
    private fun inTrouble(what: String) {
        troubled += what
        main.postDelayed({ if (troubled.isNotEmpty()) showWorking(false) }, TROUBLE_AFTER_MS)
    }

    private fun outOfTrouble(what: String) {
        troubled -= what
        if (troubled.isEmpty()) showWorking(true)
    }

    private fun showWorking(value: Boolean) {
        if (working == value) return
        working = value
        goForeground()
    }

    private fun listen(query: Query, onServer: (QuerySnapshot) -> Unit) {
        listeners += query.addSnapshotListener(MetadataChanges.INCLUDE) { snapshot, error ->
            if (error != null) return@addSnapshotListener retry(error)
            if (snapshot == null) return@addSnapshotListener
            setOnline(!snapshot.metadata.isFromCache)
            if (snapshot.metadata.isFromCache) return@addSnapshotListener
            retries = 0
            onServer(snapshot)
        }
    }

    private val goOffline = Runnable { showOnline(false) }

    /** Every start begins with what is cached: only call it offline if it stays so. */
    private fun setOnline(value: Boolean) {
        main.removeCallbacks(goOffline)
        if (value) showOnline(true) else main.postDelayed(goOffline, OFFLINE_AFTER_MS)
    }

    private fun showOnline(value: Boolean) {
        if (online == value) return
        online = value
        goForeground()
    }

    private fun connection(d: DocumentSnapshot, protectsMe: Boolean) = Connection(
        id = d.id,
        name = NoticeLogic.nameOf(
            d.get(if (protectsMe) "guardianDisplayName" else "protectedPersonDisplayName") as? String,
            protectsMe,
        ),
        protectsMe = protectsMe,
    )

    private fun onConnections() {
        val me = uid ?: return
        val all = (asGuardian ?: return) + (asProtected ?: return)
        for (gone in threads.keys - all.map(Connection::id).toSet()) {
            threads.remove(gone)?.close()
            BackgroundAlerts.cancelAllBut(this, gone, emptySet())
            AlertCenter.alerts.filter { it.connectionId == gone }.forEach { AlertCenter.remove(it.id) }
            store.forget(me, gone)
            refusals -= gone
            troubled -= gone
        }
        for (connection in all) {
            val known = threads[connection.id]
            if (known != null) known.connection = connection
            else Thread(me, connection).also { threads[connection.id] = it }.open()
        }
        outOfTrouble(CONNECTIONS)
        checkBaselined()
        stayAwake(all.isNotEmpty() && hasNetwork)
    }

    /**
     * Without a network nothing can arrive, so the phone may sleep. A network
     * that doesn't work well isn't that: only by staying awake is it noticed
     * when it does again.
     */
    private fun onNetwork(available: Boolean) {
        hasNetwork = available
        stayAwake(available && threads.isNotEmpty())
    }

    /** From here on, a connection without markers is a new one. */
    private fun checkBaselined() {
        val me = uid ?: return
        if (!store.isBaselined(me) && threads.keys.all { store.markers(me, it) != null }) {
            store.setBaselined(me)
        }
    }

    /**
     * Without this the phone sleeps through whatever arrives once the network
     * drops its idle connection. Only while there is someone to hear from.
     */
    private fun stayAwake(on: Boolean) {
        if (on) {
            if (wakeLock?.isHeld == true) return
            wakeLock = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "guardian:alerts")
                .apply { acquire() }
        } else {
            wakeLock?.takeIf { it.isHeld }?.release()
            wakeLock = null
        }
    }

    /** Still listening, to the right account and the right instance. */
    fun check() {
        if (!BackgroundAlerts.shouldRun(this)) return
        if (!statusShown && BackgroundAlerts.canNotify(this)) goForeground()
        attach()
    }

    fun onAppVisible() {
        // They opened it to try again.
        if (BackgroundAlerts.inApp && !working) {
            detach()
            retries = 0
            refusals.clear()
            check()
        }
        threads.values.toList().forEach(Thread::decide)
        // Opening Guardian again closes the instance a little later than this.
        main.postDelayed(::check, REOPEN_MS)
    }

    /** One connection's newest alerts, messages and photo request. */
    private inner class Thread(private val me: String, var connection: Connection) {
        private var state = ThreadState(photoAskedAt = if (connection.protectsMe) null else 0)
        private val registrations = mutableListOf<ListenerRegistration>()
        /** Which of them the server has answered. */
        private val answered = mutableSetOf<Int>()
        private var seenInApp = emptySet<String>()
        private var settledUpTo = 0L
        private var waitingFor: Long? = null
        private var closed = false

        fun open() = ifOpen {
            val doc = db!!.collection("guardian_relationships").document(connection.id)
            watch(doc.collection("alerts").orderBy("createdAt", Query.Direction.DESCENDING).limit(20)) { s ->
                state = state.copy(alerts = s.documents.mapNotNull(::alert))
            }
            watch(doc.collection("messages").orderBy("sentAt", Query.Direction.DESCENDING).limit(10)) { s ->
                state = state.copy(messages = s.documents.mapNotNull { d ->
                    val sender = d.get("senderUid") as? String
                    // Null while this phone's own message is being sent.
                    val at = micros(d, "sentAt")
                    if (sender == null || at == 0L) null else MessageItem(sender, at)
                })
            }
            watch(doc.collection("reads").document(me)) { d ->
                // Read on this phone counts before the server has it.
                if (d.exists() || !d.metadata.isFromCache) {
                    state = state.copy(readUpTo = maxOf(state.readUpTo ?: 0, micros(d, "lastReadAt")))
                }
            }
            if (connection.protectsMe) {
                watch(doc.collection("photos").document("request")) { d ->
                    if (!d.metadata.isFromCache) {
                        state = state.copy(
                            photoAskedAt = if (d.get("status") == "pending") micros(d, "requestedAt") else 0,
                        )
                    }
                }
            }
        }

        fun close() {
            closed = true
            registrations.forEach(ListenerRegistration::remove)
            registrations.clear()
        }

        private fun answered(which: Int) {
            if (!answered.add(which) || answered.size < registrations.size) return
            refusals -= connection.id
            outOfTrouble(connection.id)
        }

        private fun watch(query: Query, apply: (QuerySnapshot) -> Unit) {
            val which = registrations.size
            registrations += query.addSnapshotListener(MetadataChanges.INCLUDE) { s, error ->
                when {
                    closed -> {}
                    error != null -> failed(error)
                    // What is only cached may have been answered since.
                    s != null && !s.metadata.isFromCache -> {
                        answered(which)
                        apply(s)
                        decide()
                    }
                }
            }
        }

        private fun watch(doc: DocumentReference, apply: (DocumentSnapshot) -> Unit) {
            val which = registrations.size
            registrations += doc.addSnapshotListener(MetadataChanges.INCLUDE) { s, error ->
                when {
                    closed -> {}
                    error != null -> failed(error)
                    s != null -> {
                        if (!s.metadata.isFromCache) answered(which)
                        apply(s)
                        decide()
                    }
                }
            }
        }

        /** Refused right after a connection ends, before its removal arrives. */
        private fun failed(error: FirebaseFirestoreException) {
            BackgroundAlerts.log("Listening to a connection failed: ${error.code}")
            close()
            inTrouble(connection.id)
            val before = refusals[connection.id] ?: 0
            refusals[connection.id] = before + 1
            main.postDelayed({
                if (threads[connection.id] === this) {
                    Thread(me, connection).also { it.seenInApp = seenInApp; threads[connection.id] = it }.open()
                }
            }, backoff(before))
        }

        private fun alert(d: DocumentSnapshot): AlertItem? {
            return AlertItem(
                id = d.id,
                senderUid = d.get("senderUid") as? String ?: return null,
                message = d.get("message") as? String ?: return null,
                at = micros(d, "createdAt"),
                acknowledged = d.get("acknowledgedAt") is Timestamp,
                hasLocation = d.get("latitude") is Number && d.get("longitude") is Number,
            )
        }

        private fun micros(d: DocumentSnapshot, field: String): Long {
            val at = d.get(field) as? Timestamp ?: return 0
            return at.seconds * 1_000_000 + at.nanoseconds / 1_000
        }

        fun decide() {
            if (closed || uid != me) return
            val before = store.markers(me, connection.id)
                ?: (if (store.isBaselined(me)) Markers() else NoticeLogic.baseline(connection, state, store.since(me)))
                ?: return
            val decision = NoticeLogic.decide(
                me, connection, state, before,
                inApp = BackgroundAlerts.inApp, seenInApp = seenInApp, settledUpTo = settledUpTo,
            )
            seenInApp = decision.seenInApp
            if (decision.markers != store.markers(me, connection.id)) {
                store.setMarkers(me, connection.id, decision.markers)
            }
            checkBaselined()

            for (alert in AlertCenter.alerts.filter { it.connectionId == connection.id }) {
                if (NoticeLogic.alertTag(alert.id) !in decision.open && state.alerts != null) {
                    val answered = state.alerts?.any { it.id == alert.id && it.acknowledged } == true
                    AlertCenter.settle(alert.id, answered)
                }
            }
            if (state.alerts != null && state.messages != null && state.readUpTo != null && state.photoAskedAt != null) {
                BackgroundAlerts.cancelAllBut(this@BackgroundAlertsService, connection.id, decision.open)
            }
            val lastAlert = decision.show.lastOrNull { it.kind == NoticeKind.ALERT }
            for (notice in decision.show) {
                BackgroundAlerts.show(
                    this@BackgroundAlertsService, me, connection, notice,
                    last = notice.kind != NoticeKind.ALERT || notice === lastAlert,
                )
            }

            // Guardian shows them itself while it is open.
            if (state.alerts != null && !BackgroundAlerts.inApp && reminded.add(connection.id)) {
                val showing = BackgroundAlerts.showing(this@BackgroundAlertsService)
                for (notice in NoticeLogic.reminders(state, decision, showing)) {
                    BackgroundAlerts.show(this@BackgroundAlertsService, me, connection, notice)
                }
            }

            // Time for an open conversation to mark it as read.
            val wait = decision.waitingFor
            if (wait != null && wait != waitingFor) {
                waitingFor = wait
                main.postDelayed({
                    settledUpTo = maxOf(settledUpTo, wait)
                    decide()
                }, READING_MS)
            }
        }
    }

    companion object {
        private const val STATUS_ID = 41
        private const val READING_MS = 2_500L
        private const val OFFLINE_AFTER_MS = 20_000L
        private const val RETRY_MS = 30_000L
        private const val RETRY_MAX_MS = 10 * 60_000L
        private const val TROUBLE_AFTER_MS = 60_000L
        private const val REOPEN_MS = 5_000L
        private const val CONNECTIONS = "connections"

        var running: BackgroundAlertsService? = null
            private set
    }
}
