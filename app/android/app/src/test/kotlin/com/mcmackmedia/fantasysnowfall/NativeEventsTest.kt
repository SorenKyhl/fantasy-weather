package com.mcmackmedia.fantasysnowfall

import android.service.chooser.ChooserResult
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Exercise the actual reply and failure mappings without contacting a target or tile provider. */
class NativeEventsTest {
    @Test fun cancelledAndUnknownChoicesCarryNoActivity() {
        for (type in listOf(null, ChooserResult.CHOOSER_RESULT_UNKNOWN, Int.MAX_VALUE)) {
            val missing = ShareChoice.classify(type, false)
            assertNull(missing)
            assertEquals(mapOf("completed" to false), ShareChoice.outcome(false, missing))
            assertEquals(mapOf("completed" to true), ShareChoice.outcome(true, missing))
        }
    }

    @Test fun bothChooserGenerationsReturnOnlyBoundedCategories() {
        val copy = mapOf("completed" to true, "activity" to "copy")
        val other = mapOf("completed" to true, "activity" to "other")
        for (ok in listOf(false, true)) {
            // Android can signal a selection and still return RESULT_CANCELED.
            assertEquals(other, ShareChoice.outcome(ok, ShareChoice.classify(null, true)))
            for (legacy in listOf(false, true)) {
                assertEquals(copy, ShareChoice.outcome(ok,
                    ShareChoice.classify(ChooserResult.CHOOSER_RESULT_COPY, legacy)))
                for (type in listOf(ChooserResult.CHOOSER_RESULT_SELECTED_COMPONENT,
                                    ChooserResult.CHOOSER_RESULT_EDIT)) {
                    assertEquals(other, ShareChoice.outcome(ok, ShareChoice.classify(type, legacy)))
                }
            }
        }
    }

    @Test fun resetCodesKeepSignsAndSimulationsSeparate() {
        for ((kind, code) in mapOf("device" to -4, "surface" to -1000000000, "clock" to 0)) {
            assertEquals(code, GraphicsLoss(kind).gpuCode)
            assertFalse(GraphicsLoss(kind).simulated)
            val rehearsal = GraphicsLoss(kind + "_test")
            assertEquals(code, rehearsal.gpuCode)
            assertTrue(rehearsal.simulated)
            assertEquals(GraphicsLoss(kind).reason, rehearsal.reason)
        }
        assertEquals("surface_lost", GraphicsLoss("surface").reason)
        assertEquals("command_error", GraphicsLoss("device").reason)
        assertEquals("no_frame", GraphicsLoss("timeout").reason)
        assertEquals(2, GraphicsLoss("timeout").gpuCode)
    }

    @Test fun fallbackAndPowerStatusesKeepTheGlobeVocabulary() {
        assertEquals(listOf(-1, 0, 1, 1, 2, 3, 3, 3, -1), (-1..7).map(::thermalClass))
    }

    @Test fun tileFailuresHaveNoServerNameOrLocation() {
        assertEquals("tile_eox", MapKey(0, 8, 128, 127).source)
        assertEquals("tile_gibs", MapKey(0, 7, 12, 12).source)
        for (layer in 1..2) assertEquals("tile_gibs", MapKey(layer, 8, 11, 19).source)
        assertEquals("invalid", tileFailure(200))
        assertEquals("rate_limit", tileFailure(429))
        for (code in listOf(301, 404, 500, 503)) assertEquals("http", tileFailure(code))
    }
}
