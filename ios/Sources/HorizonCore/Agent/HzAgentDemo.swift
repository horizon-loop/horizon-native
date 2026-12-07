import Foundation

/// The web's demo data for the agent components (web `fixtures.ts`): one story across them. The agent explains how an
/// A2UI reply reaches the screen (Blueprint), asks how the payment client should retry (Question), reviews the retry
/// change (ReviewFinding) and asks how to fix a flaky test (DecisionCard). The galleries and screenshot tests draw
/// these, as the web's playground and screenshots do.
public enum HzAgentDemo {
    // MARK: Blueprint

    public static let blueprint = HzBlueprintDiagram(
        title: "How a reply reaches the screen",
        nodes: [
            HzBlueprintNode(id: "model", label: "Model", detail: "tool use", kind: .agent, group: "host"),
            HzBlueprintNode(id: "sdk", label: "A2UI SDK", detail: "catalog", kind: .service, group: "host"),
            HzBlueprintNode(id: "tools", label: "Tool server", detail: "MCP", kind: .external),
            HzBlueprintNode(id: "stream", label: "SSE stream", detail: "JSONL", kind: .stream),
            HzBlueprintNode(id: "processor", label: "Processor", detail: "messages", kind: .function, group: "renderer"),
            HzBlueprintNode(id: "registry", label: "Registry", detail: "by type", kind: .service, group: "renderer"),
            HzBlueprintNode(id: "data", label: "Data model", detail: "bindings", kind: .store, group: "client"),
            HzBlueprintNode(id: "views", label: "HorizonUI", detail: "67 views", kind: .library, group: "client"),
        ],
        groups: [
            HzBlueprintGroup(id: "host", label: "Agent host"),
            HzBlueprintGroup(id: "client", label: "Client app"),
            HzBlueprintGroup(id: "renderer", label: "Renderer", parent: "client"),
        ],
        edges: [
            HzBlueprintEdge(from: "model", to: "sdk", label: "emit()"),
            HzBlueprintEdge(from: "sdk", to: "stream", label: "JSONL"),
            HzBlueprintEdge(from: "model", to: "tools", label: "call", kind: .async),
            HzBlueprintEdge(from: "stream", to: "processor", label: "createSurface"),
            HzBlueprintEdge(from: "processor", to: "registry", label: "type"),
            HzBlueprintEdge(from: "registry", to: "views", label: "Question", kind: .dependency),
            HzBlueprintEdge(from: "processor", to: "data", label: "update"),
            HzBlueprintEdge(from: "data", to: "stream", label: "userAction", kind: .async),
        ],
        flows: [
            HzBlueprintFlow(id: "render", label: "Render a reply", steps: [
                HzBlueprintStep(from: "model", to: "sdk",
                                text: "The model answers with a tool call; the SDK turns it into A2UI messages."),
                HzBlueprintStep(from: "sdk", to: "stream",
                                text: "The SDK writes the messages to the stream, one JSON line each."),
                HzBlueprintStep(from: "stream", to: "processor",
                                text: "The processor takes the stream's message and opens a surface."),
                HzBlueprintStep(from: "processor", to: "registry",
                                text: "The registry finds each component's view by its type."),
                HzBlueprintStep(from: "registry", to: "views", text: "HorizonUI draws the Question with its own view."),
            ]),
            HzBlueprintFlow(id: "answer", label: "Send an answer", steps: [
                HzBlueprintStep(from: "processor", to: "data",
                                text: "The user's pick is written to the bound path in the data model."),
                HzBlueprintStep(from: "data", to: "stream",
                                text: "The action goes back up the stream with the answer in its context."),
            ]),
        ])

    /// The demo's step (step 3 of 5: the processor opens a surface).
    public static let blueprintStep = 2

    // MARK: Question

    public static let questionTitle = "Which retry policy should the payment client use?"
    public static let questionDescription = "Recommend exponential backoff: the gateway rate-limits bursts of retries."
    public static let questionOptions = [
        HzQuestionOption(id: "backoff", label: "Exponential backoff, 3 tries",
                         description: "Waits 0.5 s, 1 s, then 2 s; a failed checkout shows its error after at most 3.5 s.",
                         pros: ["Stays under the gateway's 10-per-second limit", "Recovers from the usual 1–2 s blips"],
                         cons: ["Slowest failure: 3.5 s of spinner", "Needs jitter to avoid synced retries"],
                         recommended: true, effort: .low, detail: "12 lines in `retry.ts`"),
        HzQuestionOption(id: "fixed", label: "Fixed 1 s, 5 tries",
                         description: "Simple and predictable; up to 5 s before the error shows, and bursts hit the rate limit.",
                         effort: .low),
        HzQuestionOption(id: "none", label: "Fail fast, no retry",
                         description: "The error shows at once; on flaky networks about 2 % of checkouts fail.",
                         effort: .low),
    ]
    public static let questionValue = ["backoff"]
    public static let questionThread = [
        HzThreadReply(id: "q1", author: "You", text: "Does backoff keep the checkout spinner up longer?", meta: "rev 1"),
        HzThreadReply(id: "q2", author: "Agent",
                      text: "Only when a try fails: the spinner reads “Retrying…” after the first timeout, and the error shows by 3.5 s.",
                      meta: "rev 2", agent: true),
    ]

    /// The playground's several-answers question.
    public static let platformsTitle = "Which platforms get the fix first?"
    public static let platformsDescription = "Recommend web and Android: 80 % of checkouts. Pick any."
    public static let platforms = [
        HzQuestionOption(id: "web", label: "Web", recommended: true),
        HzQuestionOption(id: "android", label: "Android", recommended: true),
        HzQuestionOption(id: "ios", label: "iOS"),
        HzQuestionOption(id: "desktop", label: "Desktop"),
    ]

    /// The playground's answered question.
    public static let flagTitle = "Ship the fix behind a feature flag?"
    public static let flag = [
        HzQuestionOption(id: "flag", label: "Behind a flag", description: "Roll out to 5 % first."),
        HzQuestionOption(id: "ship", label: "No flag, ship it", description: "One change, no cleanup later."),
    ]

    /// The web's `TellMeMore` question preview: Tell me more picked, asking about JSON files.
    public static let notesTitle = "Where should notes live?"
    public static let notesDescription = "Recommend SQLite: search stays fast past a few thousand notes."
    public static let notes = [
        HzQuestionOption(id: "sqlite", label: "SQLite", recommended: true),
        HzQuestionOption(id: "json", label: "JSON files"),
    ]
    public static let notesMoreText = "How much slower is search with JSON files at 5,000 notes?"

    // MARK: ReviewFinding

    static let retryCode = """
        export async function charge(req: ChargeRequest) {
          for (let attempt = 1; attempt <= 3; attempt++) {
            try {
              return await gateway.post("/charges", req.body, {
                timeout: 4_000,
              });
            } catch (err) {
              if (!isTimeout(err) || attempt === 3) throw err;
            }
        """

    public static let findings = [
        HzFinding(id: "double-charge", severity: .blocker, title: "A retry can charge the card twice",
                  file: "src/payments/retry.ts", line: 43, endLine: 45, reviewer: "Reviewer", category: "correctness",
                  code: retryCode, codeStart: 40,
                  reasoning: "The loop retries `gateway.post` after a timeout without an idempotency key. If the gateway took the first charge but its reply timed out, attempt 2 charges the card again. Make one key per charge, outside the loop, and send it on every attempt.",
                  fix: [
                      " export async function charge(req: ChargeRequest) {",
                      "+  const key = req.idempotencyKey ?? randomUUID();",
                      "   for (let attempt = 1; attempt <= 3; attempt++) {",
                      "     try {",
                      "       return await gateway.post(\"/charges\", req.body, {",
                      "-        timeout: 4_000,",
                      "+        timeout: 4_000, headers: { \"Idempotency-Key\": key },",
                      "       });",
                  ],
                  replies: [
                      HzThreadReply(id: "r1", author: "Dana", text: "Do refunds need the key too?", meta: "author"),
                      HzThreadReply(id: "r2", author: "Reviewer",
                                    text: "Yes: refunds call the same `post`, so this fix covers them.", agent: true),
                  ]),
        HzFinding(id: "retry-after", severity: .major, title: "Backoff ignores the gateway's Retry-After header",
                  file: "src/payments/retry.ts", line: 52, reviewer: "Reviewer", category: "correctness",
                  code: "function delay(attempt: number) {\n  return 500 * 2 ** (attempt - 1);\n}", codeStart: 50,
                  reasoning: "A 429 from the gateway says how long to wait in `Retry-After`. The fixed schedule retries sooner and gets throttled again."),
        HzFinding(id: "max-attempts", severity: .minor, title: "Max attempts 3 is written twice, on lines 41 and 47",
                  file: "src/payments/retry.ts", line: 41, reviewer: "Reviewer", category: "maintainability",
                  code: retryCode, codeStart: 40,
                  reasoning: "Name it once, `MAX_ATTEMPTS`, so the loop and the last-attempt check cannot drift apart."),
        HzFinding(id: "timeout", severity: .nit, title: "Timeout literal duplicates GATEWAY_TIMEOUT_MS",
                  file: "src/payments/retry.ts", line: 44, reviewer: "Reviewer", category: "style",
                  code: retryCode, codeStart: 40,
                  reasoning: "`4_000` is `GATEWAY_TIMEOUT_MS` from `config.ts`; use the constant."),
        HzFinding(id: "catch", severity: .minor, title: "catch swallows errors that are not Error objects",
                  file: "src/payments/retry.ts", line: 46, reviewer: "Reviewer", category: "correctness",
                  status: .resolved, resolution: "Fixed in 3f2c1a9"),
    ]

    /// The note beside the demo's actions.
    public static let applyHint = "Apply commits the fix to this branch"

    // MARK: DecisionCard

    public static let decisionTitle = "How should I fix the flaky test?"
    public static let decisions = [
        HzQuestionOption(id: "fake-clock", label: "Inject a fake clock",
                         description: "The test waits on the real clock for the retry window. A fake clock removes the race.",
                         pros: ["Fixes the cause, not the symptom", "Test runs in milliseconds"],
                         cons: ["Touches InvoiceService's constructor"], recommended: true, effort: .medium),
        HzQuestionOption(id: "retry", label: "Retry up to 3 times",
                         description: "Wrap the test in a retry rule so one slow run no longer fails the build.",
                         pros: ["One-line change"], cons: ["Hides the race", "Triples worst-case runtime"], effort: .low),
        HzQuestionOption(id: "integration", label: "Rewrite as an integration test",
                         description: "Run the scenario against a real database and message queue.",
                         pros: ["Covers the whole posting path"], cons: ["Needs a test container", "Slower CI"],
                         effort: .high),
    ]
}
