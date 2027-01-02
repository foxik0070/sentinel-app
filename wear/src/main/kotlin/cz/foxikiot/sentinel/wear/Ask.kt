package cz.foxikiot.sentinel.wear

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import com.google.android.gms.wearable.Wearable
import org.json.JSONObject

/** What the watch asks the phone to do. The watch itself can change nothing and reaches no Sentinel. */
object Ask {
    const val PATH = "/sentinel/ask"
    const val OPEN = "open"
    const val ACK = "ack"
    const val REFRESH = "refresh"

    fun message(what: String, ref: String = "") = JSONObject().put("do", what).put("ref", ref).toString().toByteArray()

    /** Without an answer by then "I know about it" is said to be unconfirmed. */
    private const val PATIENCE = 45_000L
    private val main by lazy { Handler(Looper.getMainLooper()) }
    private var unanswered: Runnable? = null

    fun answered() {
        unanswered?.let(main::removeCallbacks)
        unanswered = null
    }

    fun send(context: Context, what: String, ref: String, cs: Boolean) {
        val app = context.applicationContext
        fun say(c: String, e: String) = Toast.makeText(app, if (cs) c else e, Toast.LENGTH_LONG).show()
        Wearable.getNodeClient(app).connectedNodes.addOnCompleteListener { found ->
            val nodes = if (found.isSuccessful) found.result else emptyList()
            if (nodes.isEmpty()) return@addOnCompleteListener say("Telefon není připojený.", "The phone is not connected.")
            if (what == ACK) {
                answered()
                say("Odesílám do telefonu…", "Sending to the phone…")
                unanswered = Runnable { say("Nepotvrzeno, zkontrolujte telefon.", "Not confirmed, check the phone.") }
                    .also { main.postDelayed(it, PATIENCE) }
            }
            for (n in nodes) Wearable.getMessageClient(app).sendMessage(n.id, PATH, message(what, ref))
        }
    }

    /** What the phone answered: see AskListener of the phone. */
    fun answer(code: String, cs: Boolean) = when (code) {
        "done" -> if (cs) "Telefon to vyřizuje." else "The phone is on it."
        "acked" -> if (cs) "Převzato." else "Taken over."
        "ack_key" -> if (cs) "Nepřevzato: chybí klíč API." else "Not taken over: no API key."
        "ack_off" -> if (cs) "Nepřevzato: v telefonu vypnuto." else "Not taken over: off on the phone."
        "ack_gone" -> if (cs) "Nepřevzato: nález už není." else "Not taken over: finding is gone."
        "ack_net" -> if (cs) "Nepřevzato: bez spojení." else "Not taken over: no connection."
        "ack_denied" -> if (cs) "Nepřevzato: Sentinel to nedovolil." else "Not taken over: not allowed."
        "ack_refused" -> if (cs) "Nepřevzato: server odmítl." else "Not taken over: server refused."
        "ack_unknown" -> if (cs) "Nepotvrzeno, zkontrolujte telefon." else "Not confirmed, check the phone."
        "notice" -> if (cs) "Klepněte na upozornění v telefonu." else "Tap the notification on the phone."
        "nonotice" -> if (cs) "Telefon nesmí ukázat upozornění, otevřete Sentinel." else "The phone may not notify, open Sentinel."
        else -> if (cs) "Sentinel v telefonu neběží na pozadí, otevřete ho." else "Sentinel on the phone does not run in the background, open it."
    }
}
