package com.lacaprichosa.app

import android.app.Application
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.net.SocketTimeoutException

// Explicit network probe only; never run automatically in the ordinary suite.
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24], application = Application::class, instrumentedPackages = ["com.lacaprichosa.app"])
class CreditIndexLiveProbe {
    @Test fun productionNativeDirectAndReader() {
        assumeTrue(System.getenv("SIN_RIAL_LIVE_UVC") == "1")
        val now = System.currentTimeMillis()
        var directTransport = ""
        val direct = CreditIndexService.fetchQuotes(now, read = { endpoint, reader ->
            try { CreditIndexService.readHtml(endpoint, reader) }
            catch (error: Exception) {
                println("LIVE actual route=${if (reader) "reader" else "direct"} error=${error.javaClass.name}: ${error.message}")
                throw error
            }
        }, onTransport = { directTransport = it })
        var fallbackTransport = ""
        val fallback = CreditIndexService.fetchQuotes(now, read = { endpoint, reader ->
            if (!reader) throw SocketTimeoutException("Controlled failure of direct path")
            CreditIndexService.readHtml(endpoint, reader)
        }, onTransport = { fallbackTransport = it })
        val a = CreditIndexPolicy.active(direct, now)!!
        val b = CreditIndexPolicy.active(fallback, now)!!
        assertEquals(a.getString("date"), b.getString("date"))
        assertEquals(a.getString("index"), b.getString("index"))
        assertEquals("reader", fallbackTransport)
        println("LIVE native primary=$directTransport fallback=$fallbackTransport date=${b.getString("date")} index=${b.getString("index")} quotes=${fallback.length()}")
    }
}
