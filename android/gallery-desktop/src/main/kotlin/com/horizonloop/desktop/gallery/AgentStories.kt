package com.horizonloop.desktop.gallery

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.horizonloop.core.HzAgentSamples
import com.horizonloop.core.HzQuestionOption
import com.horizonloop.core.HzQuestionStatus
import com.horizonloop.core.HzThreadReply
import com.horizonloop.desktop.HzBlueprint
import com.horizonloop.desktop.HzDecisionCard
import com.horizonloop.desktop.HzQuestion
import com.horizonloop.desktop.HzReviewFinding
import com.horizonloop.desktop.HzTheme

/**
 * The web repo's agent component shots (`screenshots/agent-components/<name>-desktop-<theme>.png`, copied as the
 * references): the components on the page canvas, 28 in from the sides and 22 from the top, stacked 12 apart.
 */
@Composable
private fun AgentPage(content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier.fillMaxSize().background(HzTheme.colors.canvas).padding(start = 28.dp, end = 28.dp, top = 22.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        content = content,
    )
}

/** The demo Blueprint on step 3 of "Render a reply", at [level]. */
@Composable
fun DemoBlueprint(level: String = "") = with(HzAgentSamples) {
    HzBlueprint(
        blueprintTitle, blueprintNodes, groups = blueprintGroups, edges = blueprintEdges, flows = blueprintFlows,
        defaultStep = 2, defaultLevel = level, onNodeClick = {},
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

/** The demo findings with every action wired. */
@Composable
fun DemoReviewFinding() = with(HzAgentSamples) {
    HzReviewFinding(findings, applyHint = applyHint, onApplyFix = {}, onReply = { _, _ -> }, onDismiss = {}, onReopen = {})
}

/** Stories: Blueprint, Question, ReviewFinding and DecisionCard (`playground/src/sections/ai.tsx`). */
val agentStories: List<Story>
    get() = listOf(
        Story("blueprint", 840, 574) { AgentPage { DemoBlueprint() } },
        Story("blueprint-opened", 840, 580) { AgentPage { DemoBlueprint("client") } },
        Story("question", 776, 1054) {
            AgentPage {
                DemoQuestion()
                HzQuestion(
                    "Which platforms get the fix first?", HzAgentSamples.platformOptions,
                    description = "Recommend web and Android: 80 % of checkouts. Pick any.", multiple = true,
                    defaultValue = listOf("web", "android"), onSubmit = { _, _ -> },
                )
                HzQuestion(
                    "Ship the fix behind a feature flag?", HzAgentSamples.flagOptions, value = listOf("ship"),
                    status = HzQuestionStatus.Answered, thread = listOf(HzThreadReply("You", "Ship it.")),
                )
            }
        },
        // The web story `TellMeMore` (no desktop reference yet): Tell me more picked, its question typed in.
        Story("question-tell-me-more", 776, 330, referenced = false) {
            AgentPage {
                HzQuestion(
                    "Where should notes live?",
                    listOf(HzQuestionOption("sqlite", "SQLite", recommended = true), HzQuestionOption("json", "JSON files")),
                    description = "Recommend SQLite: search stays fast past a few thousand notes.", allowMore = true,
                    defaultValue = listOf("more"), moreText = "How much slower is search with JSON files at 5,000 notes?",
                    onSubmit = { _, _ -> },
                )
            }
        },
        Story("review-finding", 776, 989) { AgentPage { DemoReviewFinding() } },
        Story("decision-card", 776, 408) { AgentPage { HzDecisionCard(HzAgentSamples.decisionTitle, HzAgentSamples.decisions) } },
        Story("decision-card-other", 776, 408) {
            AgentPage { HzDecisionCard(HzAgentSamples.decisionTitle, HzAgentSamples.decisions, defaultValue = "integration") }
        },
    )
