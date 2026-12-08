package com.horizonloop.openui

import com.horizonloop.openui.conformance.data.HorizonFixtures
import com.horizonloop.openui.lang.OpenUIArray
import com.horizonloop.openui.lang.OpenUIElement
import com.horizonloop.openui.lang.OpenUIError
import com.horizonloop.openui.lang.OpenUIValue
import kotlinx.coroutines.Dispatchers
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The session as a host feeds it: streamed text, the end of the stream, replaced text, a restored state. */
class OpenUiSessionTest {
    private val program = HorizonFixtures.byPath.getValue("program/001-approval-card/input.oui")

    private fun session(errors: MutableList<List<OpenUIError>> = ArrayList(), initial: OpenUIStateSnapshot? = null) =
        OpenUiSession(initialState = initial, onError = { errors += it }, coroutineContext = Dispatchers.Unconfined)

    @Test
    fun aStreamedReplyDrawsAsItArrivesAndReportsOnceItEnds() {
        val errors = ArrayList<List<OpenUIError>>()
        val s = session(errors)
        val chunks = program.chunked(37)
        var text = ""
        for (chunk in chunks.dropLast(1)) {
            text += chunk
            s.update(text, isStreaming = true)
            assertTrue(s.isStreaming)
        }
        assertNotNull(s.root, "the root draws before the stream ends")
        assertEquals(emptyList(), errors, "nothing is reported while the reply streams")
        s.update(text + chunks.last(), isStreaming = false)
        assertTrue(!s.isStreaming)
        assertEquals("Column", s.root?.typeName)
        assertEquals(listOf(emptyList()), errors, "one report once it ends: no errors")
        val whole = session().apply { update(program, isStreaming = false) }
        assertEquals(whole.root, s.root, "streamed equals whole")
    }

    @Test
    fun textThatDoesNotExtendTheLastReplacesIt() {
        val s = session()
        s.update("root = Column([Text(\"one\")])", isStreaming = false)
        s.update("root = Column([Text(\"two\")])", isStreaming = false)
        assertEquals(listOf("two"), texts(s))
    }

    @Test
    fun anErrorIsReportedOnceTheStreamEnds() {
        val errors = ArrayList<List<OpenUIError>>()
        val s = session(errors)
        s.update("root = Column([Nope(1)])", isStreaming = true)
        assertEquals(emptyList(), errors)
        s.update("root = Column([Nope(1)])", isStreaming = false)
        assertEquals(listOf("unknown-component"), errors.last().map { it.code.wire })
        assertEquals(errors.last(), s.errors)
    }

    @Test
    fun aSavedStateIsRestored() {
        val s = session(initial = OpenUIStateSnapshot.fromJson("""{"${'$'}name":"Ana","field.value":{"value":"x"}}"""))
        s.update("${'$'}name = \"\"\nroot = Column([Text(${'$'}name)])", isStreaming = false)
        assertEquals(OpenUIValue.of("Ana"), s.state["\$name"])
        assertEquals(listOf("Ana"), texts(s))
        assertNull(s.state["\$other"])
    }

    /** The texts of the root Column's Text children. */
    private fun texts(s: OpenUiSession): List<String?> =
        (s.root?.props?.get("children") as? OpenUIArray)?.items.orEmpty()
            .map { ((it as? OpenUIElement)?.props?.get("text") as? OpenUIValue.Str)?.value }
}
