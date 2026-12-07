#if os(iOS)
import HorizonMobile
import SwiftUI

// The HorizonUI catalog components drawn with HorizonMobile. The phone kit is small, so most of them are composed
// from its primitives in the phone's language (rows, flat cards, tinted tags, pills); `horizonSubstitutes` names
// what stands in for each.

extension MobileViews {
    static let horizon: [String: HzViewBuilder] = [
        // Layout and actions
        "Tray": { AnyView(MobileTray(node: $0)) },
        "IconButton": { AnyView(MobileIconButton(node: $0)) },
        "ButtonGroup": { AnyView(MobileButtonGroup(node: $0)) },
        "SegmentedControl": { AnyView(MobileSegmentedControl(node: $0)) },
        "Link": { AnyView(MobileLink(node: $0)) },
        "FormField": { AnyView(MobileFormField(node: $0)) },
        // Inputs
        "TextArea": { AnyView(MobileTextArea(node: $0)) },
        "NumberField": { AnyView(MobileNumberField(node: $0)) },
        "RadioGroup": { AnyView(MobileRadioGroup(node: $0)) },
        "Switch": { AnyView(MobileSwitchRow(node: $0)) },
        "Select": { AnyView(MobileSelect(node: $0)) },
        "TagInput": { AnyView(MobileTagInput(node: $0)) },
        "FileDrop": { AnyView(MobileFileDrop(node: $0)) },
        // Labels, people, metrics, data
        "Badge": { AnyView(MobileBadge(node: $0)) },
        "Tag": { AnyView(MobileTagChip(node: $0)) },
        "ResourceChip": { AnyView(MobileResourceChip(node: $0)) },
        "Avatar": { AnyView(MobileAvatar(node: $0)) },
        "AvatarStack": { AnyView(MobileAvatarStack(node: $0)) },
        "StatusPill": { AnyView(MobileStatusPill(node: $0)) },
        "DeltaPill": { AnyView(MobileDeltaPill(node: $0)) },
        "Stat": { AnyView(MobileStat(node: $0)) },
        "Sparkline": { AnyView(MobileSparklineView(node: $0)) },
        "PropertyGrid": { AnyView(MobilePropertyGrid(node: $0)) },
        "Timeline": { AnyView(MobileTimeline(node: $0)) },
        "Tree": { AnyView(MobileTree(node: $0)) },
        "ResourceTable": { AnyView(MobileResourceTable(node: $0)) },
        "DataGrid": { AnyView(MobileDataGrid(node: $0)) },
        // Feedback, disclosure, content
        "Banner": { AnyView(MobileBanner(node: $0)) },
        "InlineAlert": { AnyView(MobileInlineAlert(node: $0)) },
        "ProgressBar": { AnyView(MobileProgressBar(node: $0)) },
        "ProgressSteps": { AnyView(MobileProgressSteps(node: $0)) },
        "EmptyState": { AnyView(MobileEmptyState(node: $0)) },
        "ErrorCard": { AnyView(MobileErrorCard(node: $0)) },
        "Accordion": { AnyView(MobileAccordion(node: $0)) },
        "Stepper": { AnyView(MobileStepper(node: $0)) },
        "Markdown": { AnyView(MobileMarkdown(node: $0)) },
        "CodeBlock": { AnyView(MobileCodeBlockView(node: $0)) },
        // Agent work
        "ToolRun": { AnyView(MobileToolRun(node: $0)) },
        "PlanChecklist": { AnyView(MobilePlanChecklist(node: $0)) },
        "PermissionPrompt": { AnyView(MobilePermissionPrompt(node: $0)) },
        "DiffReview": { AnyView(MobileDiffReview(node: $0)) },
        // The agent components (A2UIAgentViews.swift): the kit's own Blueprint, Question, ReviewFinding, DecisionCard.
        "Blueprint": { AnyView(A2UIBlueprint(node: $0)) },
        "Question": { AnyView(A2UIQuestion(node: $0)) },
        "ReviewFinding": { AnyView(A2UIReviewFinding(node: $0)) },
        "DecisionCard": { AnyView(A2UIDecisionCard(node: $0)) },
        "AgentStatus": { AnyView(MobileAgentStatus(node: $0)) },
        "TokenUsage": { AnyView(MobileTokenUsage(node: $0)) },
        "WorkflowGraph": { AnyView(MobileWorkflowGraph(node: $0)) },
        "InsightCarousel": { AnyView(MobileInsightCarousel(node: $0)) },
    ]

    static let horizonSubstitutes: [String: String] = [
        "Tray": "the kit's raised tray recipe (theme.depths.tray) around the children (HorizonMobile's trays are the tab bar, composer and action bar)",
        "IconButton": "HzIconButton's 44pt circle drawn with a HorizonUI icon name (HzIconButton takes the kit's own icon set)",
        "ButtonGroup": "buttons in a row; attached: inside the HzSegmented sunken pill well",
        "Link": "accent underlined text with a 44pt target (no HorizonMobile link)",
        "FormField": "the field frame of the basic inputs: footnote label, the input, a caption hint or tinted validation line",
        "TextArea": "the HzField sunken r14 well with a multi-line field",
        "NumberField": "a sunken HzField well with the number between 44pt − / + keys (the phone stepper, no stacked chevrons)",
        "RadioGroup": "an HzListGroup-style group of HzRows with a check on the choice (vertical), HzChips (horizontal)",
        "Select": "a sunken field that opens an hzSheet with the options as HzRows (no HorizonMobile picker)",
        "TagInput": "removable 36pt chips and a field in a sunken well, suggestions as HzChips",
        "FileDrop": "a dashed r16 zone with a large lead tile and a Choose files button opening the document picker (no drag and drop on the phone)",
        "Badge": "HzTag metrics (24pt tinted pill) with solid and outline variants and an optional icon",
        "Tag": "HzTag with a categorical dot (tone colours stand in for cat-1…8); removable: a 36pt chip with a remove key",
        "ResourceChip": "a 36pt hover chip with a categorical monogram tile",
        "Avatar": "a circle with initials on the AI gradient (the settings screen's avatar), bot glyph, status dot",
        "AvatarStack": "overlapping avatar circles ringed in the background colour and a +N chip",
        "StatusPill": "HzTag with the status dot (the busy arc while syncing), label and mono detail",
        "DeltaPill": "the value in mono and the change as a tinted HzTag",
        "Stat": "the components card's metric layout (footnote label, title value, caption delta) with a sparkline, flat",
        "Sparkline": "a 1.75pt line (and fading area) in the tone colour",
        "PropertyGrid": "HzListGroup rows of muted key and trailing value, grouped under HzSectionLabels",
        "Timeline": "status marks on a 1pt hairline rail with title, mono time and description",
        "Tree": "44pt indented rows with folder chevrons and file icons in a flat card",
        "ResourceTable": "HzListGroup of HzRows: status-tinted lead tile, name, mono type · updated · size, status tag",
        "DataGrid": "HzListGroup of HzRows (first column as title, the rest as the subtitle, a right-aligned column trailing), sort chips, check boxes for selection (no columns on a phone)",
        "Banner": "a tinted r16 strip with the tone icon, the action and a 44pt close key",
        "InlineAlert": "a tinted r14 callout with the tone icon",
        "ProgressBar": "a sunken capsule track with the tone fill",
        "ProgressSteps": "status marks joined by connectors (a rail when vertical)",
        "EmptyState": "the large lead tile, title and description centred, actions below",
        "ErrorCard": "HzCard with a risk lead tile, a disclosure for the stack in a sunken well, small Retry / Report / Copy buttons",
        "Accordion": "HzRows with chevrons in a flat card group opening their content",
        "Stepper": "numbered dots on a connector, the step title and child, Back / Next full-width buttons",
        "Markdown": "the basic Text's Markdown blocks plus HzCodeBlock fences and tables as row groups",
        "CodeBlock": "HzCodeBlock (diff variant: HzDiffLine) with small Copy / Insert / Apply buttons below",
        "ToolRun": "the session screen's tool row: lead tile, title over the mono call, status tag and duration, chevron disclosure",
        "PlanChecklist": "HzListGroup rows with status marks (check circle, busy arc, ring, cross); capsules: HzTags",
        "PermissionPrompt": "the approve sheet as a flat card: large risk tile, title, command in a dark code well, Always allow switch row, Allow once (primary) over Deny (ghost)",
        "DiffReview": "the review screen's file cards: file header row, HzDiffHunk + numbered HzDiffLines, Accept / Reject bars; unified view only",
        "AgentStatus": "the session screen's agent header: AI tile, name, state tag, detail, mono model · elapsed",
        "TokenUsage": "cost in title type, a budget bar, mono token totals and a sparkline",
        "WorkflowGraph": "the nodes as HzRows in flow order joined by connectors with edge labels (no canvas on a phone)",
        "InsightCarousel": "flat metric cards a page at a time with 44pt previous / next keys and page dots",
    ]
}
#endif
