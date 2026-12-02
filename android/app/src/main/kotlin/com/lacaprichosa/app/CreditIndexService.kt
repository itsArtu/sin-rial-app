package com.lacaprichosa.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.math.BigDecimal
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.text.ParsePosition
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.zip.GZIPInputStream
import javax.net.ssl.SSLException

// Native work stores only public BCV quotes. The Dart UVC ledger remains the
// sole owner of debts, approved limits and movements when the app resumes.
internal object CreditIndexPolicy {
    val fields = listOf("creditIndexQuotes", "creditIndexCheckedAt",
        "creditIndexLastAttemptMillis", "creditIndexFetchStatus", "creditIndexTransport", "creditIndexError")

    private fun date(raw: String): String? = runCatching {
        require(Regex("^\\d{4}-\\d{2}-\\d{2}(?:T|$)").containsMatchIn(raw))
        val day = raw.take(10)
        val format = SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { isLenient = false; timeZone = BcvRatePolicy.zone }
        require(format.parse(day, ParsePosition(0))?.let { format.format(it) } == day)
        day
    }.getOrNull()

    fun merge(vararg sources: JSONArray): JSONArray {
        val byDate = sortedMapOf<String, JSONObject>()
        for (source in sources) for (i in 0 until source.length()) {
            val raw = source.optJSONObject(i) ?: continue
            val day = date(raw.optString("date")) ?: continue
            val index = raw.optString("index").toBigDecimalOrNull() ?: continue
            if (index <= BigDecimal.ZERO || index > BigDecimal("1000000000")) continue
            byDate[day] = JSONObject().put("date", "${day}T00:00:00.000")
                .put("index", index.stripTrailingZeros().toPlainString())
        }
        return JSONArray(byDate.values.toList())
    }

    fun active(quotes: JSONArray, now: Long): JSONObject? {
        val today = BcvRatePolicy.dateKey(now)
        val valid = merge(quotes)
        return (0 until valid.length()).map { valid.getJSONObject(it) }
            .lastOrNull { it.getString("date").take(10) <= today }
    }

    fun shouldFetch(state: JSONObject, now: Long): Boolean {
        // Dart timestamps may include six fractional digits; Android's legacy
        // parser accepts milliseconds, so trim microseconds before parsing.
        val raw = state.optString("creditIndexCheckedAt").replace(Regex("(\\.\\d{3})\\d+"), "$1")
        val checked = listOf("yyyy-MM-dd'T'HH:mm:ss.SSSX", "yyyy-MM-dd'T'HH:mm:ssX", "yyyy-MM-dd'T'HH:mm:ss.SSS")
            .firstNotNullOfOrNull { pattern -> runCatching {
                SimpleDateFormat(pattern, Locale.US).apply { isLenient = false; timeZone = BcvRatePolicy.zone }.parse(raw)?.time
            }.getOrNull() }
        if (checked != null && BcvRatePolicy.dateKey(checked) == BcvRatePolicy.dateKey(now) &&
            active(state.optJSONArray("creditIndexQuotes") ?: JSONArray(), now)
                ?.getString("date")?.take(10) == BcvRatePolicy.dateKey(now)) return false
        val previous = state.optLong("creditIndexLastAttemptMillis")
        return previous <= 0 || now < previous || now - previous >= 5 * 60 * 1000
    }

    fun parse(source: String): JSONArray {
        val scopeStart = source.indexOf("view-id-nuevo_indicador")
        require(scopeStart >= 0) { "BCV index table missing" }
        val tableEnd = source.indexOf("</table>", scopeStart)
        require(tableEnd > scopeStart) { "BCV index table incomplete" }
        val table = source.substring(scopeStart, tableEnd)
        val quotes = JSONArray()
        val rows = Regex("<tr\\b[^>]*>(.*?)</tr>", setOf(RegexOption.DOT_MATCHES_ALL, RegexOption.IGNORE_CASE))
        val cells = Regex("<td\\b[^>]*class=[\"']([^\"']*)[\"'][^>]*>(.*?)</td>", setOf(RegexOption.DOT_MATCHES_ALL, RegexOption.IGNORE_CASE))
        fun text(html: String) = html.replace(Regex("<[^>]*>"), "").trim()
        for (row in rows.findAll(table)) {
            val values = cells.findAll(row.groupValues[1]).flatMap { cell ->
                cell.groupValues[1].split(Regex("\\s+")).map { it to text(cell.groupValues[2]) }
            }.toMap()
            val rawDate = values["views-field-field-fecha-del-indicador"] ?: continue
            val pieces = rawDate.split('-')
            if (pieces.size != 3) continue
            val day = date("${pieces[2]}-${pieces[1].padStart(2, '0')}-${pieces[0].padStart(2, '0')}") ?: continue
            // Exact class: neither the USD column nor obsolete index is accepted.
            val index = values["views-field-nothing"]?.replace(".", "")?.replace(',', '.') ?: continue
            quotes.put(JSONObject().put("date", day).put("index", index))
        }
        return merge(quotes).also { require(it.length() > 0) { "BCV returned no valid index" } }
    }

    fun mergeFields(target: JSONObject, incoming: JSONObject) {
        target.put("creditIndexQuotes", merge(target.optJSONArray("creditIndexQuotes") ?: JSONArray(),
            incoming.optJSONArray("creditIndexQuotes") ?: JSONArray()))
        for (key in fields.drop(1)) if (incoming.has(key)) target.put(key, incoming.get(key))
    }
}

internal object CreditIndexService {
    const val ENDPOINT = "https://www.bcv.org.ve/estadisticas/indice-de-inversion"
    const val READER_ENDPOINT = "https://r.jina.ai/$ENDPOINT"
    private class HttpFailure(val status: Int) : IOException("IDI HTTP $status")
    internal class FetchFailure(val reasons: List<String>) : IOException(reasons.joinToString(","))

    internal fun failureCode(error: Throwable): String = when (error) {
        is SSLException -> "tls"
        is SocketTimeoutException -> "timeout"
        is HttpFailure -> "http"
        is IOException -> "connection"
        is IllegalArgumentException -> "format"
        else -> "unknown"
    }

    @Synchronized fun update(context: Context, now: Long = System.currentTimeMillis(),
               fetch: (() -> JSONArray)? = null): Boolean {
        val state = NativeJsonStore.readMain(context)
        if (!CreditIndexPolicy.shouldFetch(state, now)) return true
        val result = JSONObject().put("creditIndexLastAttemptMillis", now)
        var transport = "direct"
        val fetched = runCatching { fetch?.invoke() ?: fetchQuotes(now = now, onTransport = { transport = it }) }
        val quotes = fetched.getOrNull()
        val success = quotes != null && CreditIndexPolicy.active(quotes, now) != null
        if (success) {
            result.put("creditIndexQuotes", quotes)
                .put("creditIndexTransport", transport).put("creditIndexError", "")
                .put("creditIndexCheckedAt", SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
                    .apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(now)))
        } else {
            val error = fetched.exceptionOrNull()
            result.put("creditIndexError", when (error) {
                is FetchFailure -> error.reasons.joinToString(",")
                null -> "format"
                else -> failureCode(error)
            })
        }
        result.put("creditIndexFetchStatus", if (success) "ok" else "error")
        NativeJsonStore.updateCreditIndexFields(context, result)
        return success
    }

    internal fun fetchQuotes(now: Long = System.currentTimeMillis(),
        read: (String, Boolean) -> String = ::readHtml,
        onTransport: (String) -> Unit = {}): JSONArray {
        val failures = mutableListOf<String>()
        for ((endpoint, transport) in listOf(ENDPOINT to "direct", READER_ENDPOINT to "reader")) {
            try {
                val quotes = CreditIndexPolicy.parse(read(endpoint, transport == "reader"))
                require(CreditIndexPolicy.active(quotes, now) != null) { "BCV has no eligible index" }
                onTransport(transport)
                return quotes
            } catch (error: Exception) {
                failures.add("$transport:${failureCode(error)}")
            }
        }
        throw FetchFailure(failures)
    }

    internal fun readHtml(endpoint: String, reader: Boolean): String {
        val connection = URL(endpoint).openConnection() as HttpURLConnection
        return try {
            val timeout = if (reader) 14000 else 8000
            val deadline = System.nanoTime() + timeout * 1000000L
            fun remaining(): Int {
                val value = (deadline - System.nanoTime()) / 1000000L
                if (value <= 0) throw SocketTimeoutException("UVC deadline")
                return value.toInt()
            }
            connection.connectTimeout = timeout
            connection.readTimeout = timeout
            connection.setRequestProperty("User-Agent", "SinRial/3.7")
            connection.setRequestProperty("Accept", "text/html")
            connection.setRequestProperty("Cache-Control", "no-cache")
            if (reader) {
                connection.setRequestProperty("X-Respond-With", "html")
                connection.setRequestProperty("X-No-Cache", "true")
            }
            connection.connect()
            connection.readTimeout = remaining()
            if (connection.responseCode != 200) throw HttpFailure(connection.responseCode)
            val limit = 2 * 1024 * 1024
            require(connection.contentLength <= limit) { "BCV response too large" }
            val stream = if (connection.contentEncoding.equals("gzip", ignoreCase = true))
                GZIPInputStream(connection.inputStream) else connection.inputStream
            val bytes = stream.use { input ->
                val output = ByteArrayOutputStream()
                val buffer = ByteArray(8192)
                while (true) {
                    connection.readTimeout = remaining()
                    val count = input.read(buffer)
                    if (count < 0) break
                    require(output.size() + count <= limit) { "BCV response too large" }
                    output.write(buffer, 0, count)
                }
                output.toByteArray()
            }
            bytes.toString(Charsets.UTF_8)
        } finally { connection.disconnect() }
    }
}
