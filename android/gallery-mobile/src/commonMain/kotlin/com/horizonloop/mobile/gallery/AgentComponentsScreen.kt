package com.horizonloop.mobile.gallery

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.horizonloop.core.HzAgentSamples
import com.horizonloop.core.HzQuestionOption
import com.horizonloop.mobile.HzBlueprint
import com.horizonloop.mobile.HzDecisionCard
import com.horizonloop.mobile.HzNavBar
import com.horizonloop.mobile.HzQuestion
import com.horizonloop.mobile.HzReviewFinding
import com.horizonloop.mobile.HzSectionLabel
import com.horizonloop.mobile.HzTheme

/** The agent components, one story across them: the Blueprint, the Question, the ReviewFinding and a DecisionCard. */
@Composable
fun AgentComponentsScreen(safe: PaddingValues, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize().background(HzTheme.colors.bg).padding(top = safe.calculateTopPadding())) {
        HzNavBar(title = "Agent components", onBack = onBack)
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState())
                .padding(start = 16.dp, end = 16.dp, bottom = safe.calculateBottomPadding() + 32.dp),
        ) {
            HzSectionLabel("Blueprint")
            DemoBlueprint()
            HzSectionLabel("Question")
            DemoQuestion()
            HzSectionLabel("Tell me more")
            DemoTellMeMore()
            HzSectionLabel("Review finding")
            DemoReviewFinding()
            HzSectionLabel("Decision card")
            HzDecisionCard(HzAgentSamples.decisionTitle, HzAgentSamples.decisions)
        }
    }
}

/** The demo Blueprint on step 3 of "Render a reply", at [level] (the web's narrow story opens Client app). */
@Composable
fun DemoBlueprint(level: String = "client") = with(HzAgentSamples) {
    HzBlueprint(
        blueprintTitle, blueprintNodes, groups = blueprintGroups, edges = blueprintEdges, flows = blueprintFlows,
        defaultStep = 2, defaultLevel = level,
    )
}

/** The demo Question: one answer, Other and Tell me more, the conversation and the reply field. */
@Composable
fun DemoQuestion() = with(HzAgentSamples) {
    HzQuestion(
        questionTitle, questionOptions, description = questionDescription, allowOther = true, allowMore = true,
        defaultValue = questionValue, thread = questionThread, onReply = {},
    )
}

/** The web story `TellMeMore`: Tell me more picked, its question typed in. */
@Composable
fun DemoTellMeMore() = HzQuestion(
    "Where should notes live?",
    listOf(HzQuestionOption("sqlite", "SQLite", recommended = true), HzQuestionOption("json", "JSON files")),
    description = "Recommend SQLite: search stays fast past a few thousand notes.", allowMore = true,
    defaultValue = listOf("more"), moreText = "How much slower is search with JSON files at 5,000 notes?",
)

/** The demo findings. */
@Composable
fun DemoReviewFinding() = HzReviewFinding(HzAgentSamples.findings)

/** The web repo's phone shots of the agent components (`screenshots/agent-components/<name>-phone-<theme>.png`). */
enum class AgentShot(val id: String, val height: Int) {
    Blueprint("blueprint-phone", 624),
    BlueprintOverview("blueprint-phone-overview", 624),
    Question("question-phone", 856),
    Finding("finding-phone", 1031),
    DecisionRecommended("decisioncard-recommended-phone", 482),
    DecisionOther("decisioncard-other-phone", 482),
}

/** One phone shot's content: the component on the canvas, 16 from the sides and 14 from the top (390 wide). */
@Composable
fun AgentShotContent(shot: AgentShot) {
    Column(
        Modifier.fillMaxSize().background(HzTheme.colors.bg).padding(start = 16.dp, end = 16.dp, top = 14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        val m = Modifier.fillMaxWidth()
        when (shot) {
            AgentShot.Blueprint -> DemoBlueprint()
            AgentShot.BlueprintOverview -> DemoBlueprint(level = "")
            AgentShot.Question -> DemoQuestion()
            AgentShot.Finding -> DemoReviewFinding()
            AgentShot.DecisionRecommended -> HzDecisionCard(HzAgentSamples.decisionTitle, HzAgentSamples.decisions, m)
            AgentShot.DecisionOther -> HzDecisionCard(HzAgentSamples.decisionTitle, HzAgentSamples.decisions, m, defaultValue = "integration")
        }
    }
}
