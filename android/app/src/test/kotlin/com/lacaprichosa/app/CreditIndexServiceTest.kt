package com.lacaprichosa.app

import android.app.Application
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.util.Calendar
import java.util.TimeZone

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24], application = Application::class, instrumentedPackages = ["com.lacaprichosa.app"])
class CreditIndexServiceTest {
    @Before fun secureStore() { installTestCipher() }
    private val context get() = RuntimeEnvironment.getApplication()
    private fun at(day: Int, hour: Int = 0): Long = Calendar.getInstance(BcvRatePolicy.zone).apply {
        clear(); set(2026, Calendar.DECEMBER, day, hour, 0)
    }.timeInMillis
    private fun quote(day: Int, value: String) = JSONObject()
        .put("date", "2026-12-${day.toString().padStart(2, '0')}").put("index", value)
    private fun seed(): JSONObject = JSONObject().put("accounts", JSONArray().put(JSONObject()
        .put("id", "credit").put("kind", "credit").put("creditBasis", "uvc")
        .put("balance", -100).put("creditLimit", 1000).put("creditUnits", "-50")))
        .put("movements", JSONArray()).put("creditIndexQuotes", JSONArray().put(quote(1, "4.54673687")))

    @Test fun realOfficialTableSelectsCurrentExpressionAndCaracasDate() {
        val source = javaClass.getResource("/bcv-index-2026-12-02.html")!!.readText()
        val quotes = CreditIndexPolicy.parse(source)
        assertEquals(50, quotes.length())
        val previous = TimeZone.getDefault()
        try {
            TimeZone.setDefault(TimeZone.getTimeZone("Asia/Tokyo"))
            assertEquals("4.54673687", CreditIndexPolicy.active(quotes, at(1, 23))!!.getString("index"))
            assertEquals("4.55692153", CreditIndexPolicy.active(quotes, at(2))!!.getString("index"))
        } finally { TimeZone.setDefault(previous) }
    }

    @Test fun backgroundQuoteSurvivesStaleFlutterSaveWithoutLedgerMutation() {
        val original = seed()
        NativeJsonStore.writeState(context, original.toString())
        assertTrue(CreditIndexService.update(context, at(2, 13)) { JSONArray().put(quote(2, "4.55692153")) })
        // A foreground snapshot prepared before the worker must not erase it.
        NativeJsonStore.writeState(context, original.toString())
        val saved = NativeJsonStore.readState(context)
        assertEquals("4.55692153", CreditIndexPolicy.active(saved.getJSONArray("creditIndexQuotes"), at(2, 14))!!.getString("index"))
        assertEquals(1, saved.getJSONArray("accounts").length())
        val expectedCard = original.getJSONArray("accounts").getJSONObject(0)
        val savedCard = saved.getJSONArray("accounts").getJSONObject(0)
        assertEquals(expectedCard.keys().asSequence().toSet(), savedCard.keys().asSequence().toSet())
        for (key in expectedCard.keys()) assertEquals(key, expectedCard.get(key), savedCard.get(key))
        assertEquals(0, saved.getJSONArray("movements").length())
        assertEquals("ok", saved.getString("creditIndexFetchStatus"))
        assertEquals(2, saved.getJSONArray("creditIndexQuotes").length())
        var called = false
        assertTrue(CreditIndexService.update(context, at(2, 17)) { called = true; JSONArray() })
        assertFalse(called)
    }

    @Test fun offlineRetainsLastQuoteAndRetriesAfterCooldown() {
        NativeJsonStore.writeState(context, seed().toString())
        assertFalse(CreditIndexService.update(context, at(2, 10)) { throw IllegalStateException("offline") })
        val offline = NativeJsonStore.readState(context)
        assertEquals("error", offline.getString("creditIndexFetchStatus"))
        assertEquals("4.54673687", CreditIndexPolicy.active(offline.getJSONArray("creditIndexQuotes"), at(2, 10))!!.getString("index"))
        assertFalse(offline.has("creditIndexCheckedAt"))
        assertFalse(CreditIndexPolicy.shouldFetch(offline, at(2, 10) + 4 * 60 * 1000))
        assertTrue(CreditIndexPolicy.shouldFetch(offline, at(2, 10) + 5 * 60 * 1000))
        assertTrue(CreditIndexService.update(context, at(2, 11)) { JSONArray().put(quote(2, "4.55692153")) })
        val saved = NativeJsonStore.readState(context)
        assertEquals("ok", saved.getString("creditIndexFetchStatus"))
        assertTrue(CreditIndexPolicy.shouldFetch(saved, at(3)))
    }

    @Test fun lateOlderResponseNeverReplacesNewerNativeOrForegroundCache() {
        NativeJsonStore.writeState(context, seed().toString())
        NativeJsonStore.updateCreditIndexFields(context, JSONObject().put("creditIndexLastAttemptMillis", at(2, 13))
            .put("creditIndexQuotes", JSONArray().put(quote(2, "4.55692153"))))
        NativeJsonStore.updateCreditIndexFields(context, JSONObject().put("creditIndexLastAttemptMillis", at(2, 12))
            .put("creditIndexQuotes", JSONArray().put(quote(2, "1"))))
        val saved = NativeJsonStore.readMain(context)
        assertEquals("4.55692153", CreditIndexPolicy.active(saved.getJSONArray("creditIndexQuotes"), at(2, 14))!!.getString("index"))
        assertEquals(at(2, 13), saved.getLong("creditIndexLastAttemptMillis"))
        val merged = CreditIndexPolicy.merge(saved.getJSONArray("creditIndexQuotes"), JSONArray().put(quote(1, "4.54673687")))
        assertEquals("4.55692153", CreditIndexPolicy.active(merged, at(2, 14))!!.getString("index"))
    }

    @Test fun invalidAndFutureOnlyResponseCannotBecomeCurrentQuote() {
        NativeJsonStore.writeState(context, seed().toString())
        assertFalse(CreditIndexService.update(context, at(2, 10)) { JSONArray().put(quote(3, "9")) })
        val invalid = JSONArray().put(JSONObject().put("date", "2026-02-30").put("index", "5"))
            .put(quote(2, "NaN")).put(quote(2, "0"))
        assertEquals(0, CreditIndexPolicy.merge(invalid).length())
        assertEquals("4.54673687", CreditIndexPolicy.active(NativeJsonStore.readMain(context).getJSONArray("creditIndexQuotes"), at(2, 10))!!.getString("index"))
    }
}
