// Ported from upstream kotlin-lang's openui-compose 1.3.0 (runtime/Actions.kt; lang/Provenance.kt). HorizonUI's views
// label their presses themselves (`<Component>.<prop>`, plus ` <JSON args>` for an item), as the web does, so the
// list-row item context upstream adds is not here; a press never validates a form first (the web's views do not).
package com.horizonloop.openui.runtime

import com.horizonloop.openui.OpenUIActionEvent
import com.horizonloop.openui.OpenUIStateSnapshot
import com.horizonloop.openui.OpenUiSession
import com.horizonloop.openui.lang.ActionStep
import com.horizonloop.openui.lang.OpenUIActionPlanValue
import com.horizonloop.openui.lang.OpenUIArray
import com.horizonloop.openui.lang.OpenUIObject
import com.horizonloop.openui.lang.OpenUIValue
import com.horizonloop.openui.lang.RefType
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.launch

/**
 * What a press runs (react-lang useOpenUIState triggerAction): an action plan step by step, or with no plan a
 * continue-conversation event with the label. Form state is read when each step runs, so an earlier @Set is visible. A
 * mutation step awaits its tool and halts the plan on failure; a plan stops for good when its message is replaced or
 * leaves (the session generation moved). Store writes of one synchronous stretch are one refresh.
 */
internal class Actions(private val session: OpenUiSession) {
    fun press(label: String, action: OpenUIValue?, formName: String?) {
        // Nothing runs after the message left. While it streams a press still runs (react-lang triggerAction).
        if (!session.isActive) return
        if (action is OpenUIObject && action["steps"] == null) {
            session.transaction { legacy(label, action, formName) }
            return
        }
        val steps = steps(action)
        if (steps == null) {
            session.transaction { emit(OpenUIActionEvent.ContinueConversation(label, null, formName, payload(formName))) }
            return
        }
        val generation = session.generation
        session.scope.launch(start = CoroutineStart.UNDISPATCHED) { run(steps, formName, generation) }
    }

    /**
     * react-lang's legacy action object (`{type?, params?, url?, context?}`, what the library's optional action props
     * print in their signatures): one event labelled with the press. A type the library declares as an action is not
     * delivered (only a real call is).
     */
    private fun legacy(label: String, action: OpenUIObject, formName: String?) {
        val type = (action["type"] as? OpenUIValue.Str)?.value?.takeIf { it.isNotEmpty() } ?: "continue_conversation"
        if (session.library.declaresAction(type)) return
        val params = LinkedHashMap<String, OpenUIValue>()
        (action["params"] as? OpenUIObject)?.let { p -> for (k in p.keys) p[k]?.let { params[k] = it } }
        action["url"]?.takeIf { it.isTruthy }?.let { params["url"] = it }
        action["context"]?.takeIf { it.isTruthy }?.let { params["context"] = it }
        val state = payload(formName)
        val event = when (type) {
            "continue_conversation" -> OpenUIActionEvent.ContinueConversation(label, params["context"], formName, state)
            "open_url" -> webUrl(params["url"]?.toJsString().orEmpty())?.let { OpenUIActionEvent.OpenUrl(it, formName, state, label) } ?: return
            else -> OpenUIActionEvent.Custom(type, OpenUIObject(params.toList()), formName, state, label)
        }
        emit(event)
    }

    /** A plan's steps; a plain list of plans (spec 1.0, section 6.3: data the component receives) runs them in order. */
    private fun steps(action: OpenUIValue?): List<ActionStep>? = when (action) {
        is OpenUIActionPlanValue -> action.steps
        is OpenUIArray -> action.items.filterIsInstance<OpenUIActionPlanValue>().flatMap { it.steps }.takeIf { action.items.isNotEmpty() }
        else -> null
    }

    private suspend fun run(steps: List<ActionStep>, formName: String?, generation: Int) {
        var i = 0
        while (i < steps.size) {
            var mutation: ActionStep.Run? = null
            session.transaction {
                while (i < steps.size) {
                    val step = steps[i++]
                    if (step is ActionStep.Run && step.refType == RefType.Mutation) {
                        mutation = step
                        break
                    }
                    runStep(step, formName)
                }
            }
            val m = mutation ?: return
            // A callback of the stretch above may have replaced or removed the message.
            if (generation != session.generation) return
            val args = session.mutationArgs(m.statementId) ?: return
            val ok = session.queries.fireMutation(m.statementId, args)
            if (!ok || generation != session.generation) return
        }
    }

    /** One step that does not await. An unknown step does nothing (react-lang's switch has no default). */
    private fun runStep(step: ActionStep, formName: String?) {
        when (step) {
            is ActionStep.Run -> session.queries.invalidate(listOf(step.statementId))
            is ActionStep.ContinueConversation ->
                emit(OpenUIActionEvent.ContinueConversation(step.message, step.context, formName, payload(formName)))
            // http and https only: any other link is skipped silently and the plan goes on.
            is ActionStep.OpenUrl -> webUrl(step.url)?.let { emit(OpenUIActionEvent.OpenUrl(it, formName, payload(formName))) }
            is ActionStep.Custom -> emit(OpenUIActionEvent.Custom(step.name, step.params, formName, payload(formName)))
            is ActionStep.SetState -> session.writeState(step.target, session.evaluate(step.valueAst))
            is ActionStep.Reset -> for (t in step.targets) session.writeState(t, session.declaredDefault(t), pristine = true)
            is ActionStep.Unknown -> Unit
        }
    }

    private fun emit(event: OpenUIActionEvent) = session.queueAction(event)

    /**
     * react-lang getFormPayload: `{form: entry}` when the form has an entry, else the whole state (a form whose fields
     * are all bound to `$variables` has no entry: its values are in the variables).
     */
    private fun payload(formName: String?): OpenUIStateSnapshot {
        val snapshot = session.store.snapshot
        if (!formName.isNullOrEmpty()) {
            val entry = snapshot[formName]
            if (entry is OpenUIObject) return OpenUIStateSnapshot(OpenUIObject.of(formName to entry))
        }
        return OpenUIStateSnapshot(snapshot)
    }
}
