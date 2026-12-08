package com.horizonloop.openui

import com.horizonloop.openui.lang.OpenUIObject
import com.horizonloop.openui.lang.OpenUIValue
import kotlin.test.assertEquals

/**
 * Children in list items (Tabs `tabs[].child`, Accordion `items[].content`) and Blueprint flows (`{id, label, steps}`):
 * what OpenUI's Swift runtime 1.3.0 dropped (HorizonOpenUI's RuntimeLimitTests). The platform tests draw [PROGRAM] and
 * find each text.
 */
internal object ListItemChildren {
    const val MENU = "Tagliatelle al ragù"
    const val DIRECTIONS = "Via Roma 12, second floor"
    const val SHIPPING = "Ships within two days"
    const val FLOW = "Render a reply"
    const val STEP = "The model hands the reply to the SDK"

    val PROGRAM = """
        root = Column([tabs, faq, diagram])
        tabs = Tabs([{title: "Menu", child: Text("$MENU")}, {title: "Directions", child: Text("$DIRECTIONS")}])
        faq = Accordion([{value: "ship", title: "Shipping", content: Text("$SHIPPING")}, {value: "ret", title: "Returns", content: Text("Free returns")}], "single", "card", ["ship"])
        diagram = Blueprint("Reply path", [{id: "model", label: "Model"}, {id: "sdk", label: "SDK"}], [{from: "model", to: "sdk"}], null, [{id: "render", label: "$FLOW", steps: [{from: "model", to: "sdk", text: "$STEP"}]}])
    """.trimIndent()
}

/**
 * A two-way prop bound to a `$variable` and actions as the web client reports them: the platform tests type "Maria"
 * into the field, press Send and activate the tree's README.md row, then [check] the events and the state.
 */
internal object Interactions {
    val PROGRAM = """
        ${'$'}name = ""
        root = Column([field, send, files])
        field = TextField(${'$'}name, "Name")
        send = Button(@ToAssistant("Hello", {name: ${'$'}name}), null, "primary", "Send")
        files = Tree([{id: "readme", label: "README.md"}], null, null, null, {type: "continue_conversation"})
    """.trimIndent()

    fun check(events: List<OpenUIActionEvent>, state: OpenUIStateSnapshot) {
        assertEquals("Maria", (state["\$name"] as? OpenUIValue.Str)?.value, "the field writes \$name")
        val described = events.map { e -> "${e.type} ${e.humanFriendlyMessage} ${e.params.toJson()}" }
        assertEquals(
            listOf(
                "continue_conversation Hello {\"context\":{\"name\":\"Maria\"}}",
                // react-lang's legacy action object, labelled `<Component>.<prop> <JSON args>` as the web's views label it.
                "continue_conversation Tree.onActivate {\"nodeId\":\"readme\"} {}",
            ),
            described,
        )
        assertEquals(OpenUIObject.of("\$name" to OpenUIValue.of("Maria")), events.first().formState?.value)
    }
}
