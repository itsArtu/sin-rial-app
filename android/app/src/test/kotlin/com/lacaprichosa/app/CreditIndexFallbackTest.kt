package com.lacaprichosa.app

import android.app.Application
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.net.SocketTimeoutException
import java.util.Calendar
import javax.net.ssl.SSLHandshakeException

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24], application = Application::class, instrumentedPackages = ["com.lacaprichosa.app"])
class CreditIndexFallbackTest {
    @Before fun secureStore() { installTestCipher() }
    private val now get() = Calendar.getInstance(BcvRatePolicy.zone).apply {
        clear(); set(2026, Calendar.DECEMBER, 2, 14, 0)
    }.timeInMillis
    private fun body() = javaClass.getResource("/bcv-reader-index-2026-12-02.html")!!.readText()

    @Test fun readerReturnsSameOfficialTableWithoutInventingPublicationDate() {
        val direct = CreditIndexPolicy.parse(javaClass.getResource("/bcv-index-2026-12-02.html")!!.readText())
        val reader = CreditIndexPolicy.parse(body())
        assertEquals(direct.toString(), reader.toString())
    }

    @Test fun initialEmptyCacheCanUseReaderAfterDirectTlsFailure() {
        val calls = mutableListOf<String>()
        var transport = ""
        val quotes = CreditIndexService.fetchQuotes(now, read = { endpoint, reader ->
            calls.add(endpoint)
            if (!reader) throw SSLHandshakeException("test direct failure")
            body()
        }, onTransport = { transport = it })
        assertEquals(listOf(CreditIndexService.ENDPOINT, CreditIndexService.READER_ENDPOINT), calls)
        assertEquals("reader", transport)
        val latest = CreditIndexPolicy.active(quotes, now)!!
        assertEquals("2026-12-02T00:00:00.000", latest.getString("date"))
        assertEquals("4.55692153", latest.getString("index"))
        val context = RuntimeEnvironment.getApplication()
        NativeJsonStore.writeState(context, "{\"accounts\":[],\"movements\":[]}")
        assertTrue(CreditIndexService.update(context, now) { quotes })
        assertEquals("ok", NativeJsonStore.readMain(context).getString("creditIndexFetchStatus"))
    }

    @Test fun bothFailuresRetainSafeDiagnosticCodesWithoutAnySyntheticRate() {
        try {
            CreditIndexService.fetchQuotes(now, read = { _, reader ->
                if (!reader) throw SocketTimeoutException("test timeout")
                "<html>Unavailable</html>"
            })
            fail("Both routes must fail")
        } catch (error: CreditIndexService.FetchFailure) {
            assertEquals(listOf("direct:timeout", "reader:format"), error.reasons)
        }
        val context = RuntimeEnvironment.getApplication()
        NativeJsonStore.writeState(context, JSONObject().put("accounts", org.json.JSONArray()).toString())
        assertFalse(CreditIndexService.update(context, now) { throw CreditIndexService.FetchFailure(listOf("direct:tls", "reader:connection")) })
        val saved = NativeJsonStore.readMain(context)
        assertEquals("direct:tls,reader:connection", saved.getString("creditIndexError"))
        assertFalse(saved.has("creditIndexCheckedAt"))
        assertEquals(0, saved.getJSONArray("creditIndexQuotes").length())
    }
}
