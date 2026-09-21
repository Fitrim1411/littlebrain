//
//  ScheduleAgent.swift
//  littlebrain
//

import FoundationModels
import SwiftData
import Foundation
import OSLog

/// Loop 2: decide what the user should review today, and why (2).
///
/// The strongest agentic claim in the app, because nobody asked for it. Leitner
/// alone says "these forty are due"; this says "these three, and here is what
/// went wrong in your last week".
///
/// **Nothing the user wrote reaches the model here.** Not a question, not a
/// topic name, not a note title. Cards are numbers and topics are labels, and
/// the mapping back is this file's job. Two reasons, and the second is the one
/// that decided it:
///
/// - A 3B model asked for a UUID returns a mangled or invented one, and the
///   app would then look up a card that does not exist. A number is either in
///   range or it is not.
/// - Foundation Models refuses the **whole** request when any part of it is a
///   language it does not have, and Indonesian is not among its 23. That is
///   17.5, measured: eight of twelve evaluation cases produced nothing because
///   one quoted note title was Indonesian. A prompt built only from numbers
///   cannot fail that way, in any language, ever.
struct ScheduleAgent {
    let container: ModelContainer

    @MainActor
    private var provider: FoundationModelsProvider { FoundationModelsProvider() }

    init(container: ModelContainer) {
        self.container = container
    }

    // MARK: - Result

    /// What the agent decided, after checking. Never the model's raw output.
    struct Plan: Sendable, Equatable {
        /// In send order.
        let cards: [CardSnapshot]
        /// One line per chosen card, parallel to `cards`. Shown in the trace,
        /// never in a notification banner.
        let reasons: [String]
        /// A topic the user is failing as a concept rather than card by card
        /// (8B.2). The app demotes every card on it, including cards not due.
        let strugglingTopic: String?
        /// A topic answered right as a definition and wrong as a choice: the
        /// words are recognised but not distinguished (8B.7).
        let shallowTopic: String?

        var isEmpty: Bool { cards.isEmpty }

        static let none = Plan(cards: [], reasons: [], strugglingTopic: nil, shallowTopic: nil)
    }

    // MARK: - Run

    /// Chooses today's cards. Always returns something usable: when the model
    /// cannot run, or answers with nothing this file can verify, the plan
    /// falls back to Leitner order — which is what the app did before this
    /// agent existed, and is never a dead end (20).
    @MainActor
    func run(limit: Int = ReviewSettings.cardsPerSession) async -> Plan {
        let store = NoteStore(modelContainer: container)
        let clock = ContinuousClock()
        let started = clock.now

        guard let due = try? await store.dueCards(), !due.isEmpty else {
            AppLog.agent.notice("Schedule: nothing due")
            return .none
        }

        // Fewer cards due than we are allowed to send: there is nothing to
        // choose between, and asking a model to rank three out of three spends
        // twenty seconds to reach the order already in hand.
        guard due.count > limit else {
            AppLog.agent.notice("Schedule: \(due.count) due, within limit \(limit), sending all")
            return Plan(
                cards: due, reasons: due.map { _ in Self.dueReason },
                strugglingTopic: nil, shallowTopic: nil
            )
        }

        guard provider.availability.isReady else {
            AppLog.agent.notice("Schedule: model unavailable, using Leitner order")
            return fallback(due, limit: limit)
        }

        let candidates = Array(due.prefix(Self.maximumCandidates))
        let topics = TopicLabels(cards: candidates)
        let history = (try? await store.recallHistory(since: Self.historyStart())) ?? []

        let ask = prompt(candidates: candidates, topics: topics, history: history, limit: limit)

        for attempt in 1...Self.scheduleAttempts {
            do {
                // A fresh session per attempt, not a reused one. A session
                // that has just produced output the decoder rejected has
                // that turn in its context, and asking again inside it is
                // asking for the same shape back.
                let session = LanguageModelSession(
                    instructions: try AgentInstructions.schedule(replyIn: Self.reasonLanguage)
                )
                let response = try await session.respond(
                    to: ask, generating: GeneratedSchedule.self
                )
                let plan = SchedulePlan.accept(
                    response.content, candidates: candidates, topics: topics, limit: limit
                )
                if attempt > 1 {
                    // Says the retry earned its place, or that it did not.
                    AppLog.agent.notice("Schedule parsed on attempt \(attempt)")
                }
                trace(plan: plan, started: started, clock: clock, dueCount: due.count)
                // Every choice rejected is not a reason to send nothing: the
                // cards are still due and the user is still expecting them.
                return plan.isEmpty ? fallback(due, limit: limit) : plan
            } catch {
                let mapped = (error as? AgentError)
                    ?? (error as? LanguageModelSession.GenerationError).map(CaptureAgent.mapped)
                    ?? .failed("scheduleFailed")
                // The only failure a second ask can fix. A refusal, a
                // context window, a missing model: those are answers, and
                // asking them twice spends the user's battery to hear the
                // same thing. `decodingFailure` is not an answer — it is
                // the sampler landing on a token sequence the schema
                // cannot take, and the next draw is independent of it.
                guard mapped == .failed("decodingFailure"),
                      attempt < Self.scheduleAttempts
                else {
                    AppLog.agent.error("Schedule failed: \(mapped.logLabel, privacy: .public)")
                    return fallback(due, limit: limit)
                }
                AppLog.agent.notice("Schedule output would not parse, asking again (\(attempt))")
            }
        }
        return fallback(due, limit: limit)
    }

    /// How many times the schedule is asked for before Leitner order takes
    /// over.
    ///
    /// Three, and no delay between them. `TranslationService` backs off
    /// because it is waiting on a language pack to finish installing —
    /// there, time is the thing that changes. Here nothing is waiting:
    /// a `decodingFailure` is one unlucky sample, and the next one is
    /// drawn fresh whether it comes a second later or immediately.
    ///
    /// This runs once a day in the background, so two extra calls on a
    /// prompt of about 700 characters cost nothing anyone will feel.
    static let scheduleAttempts = 3

    /// How many due cards the model is shown. Each line is a handful of
    /// numbers, so twenty costs about 700 characters beside instructions of
    /// 2,600 — comfortable inside the window. Beyond twenty the extra lines
    /// buy nothing: the list is ordered by due date, so the twenty-first is
    /// the least urgent of a backlog today will not clear anyway.
    static let maximumCandidates = 20

    /// How far back the forgetting history is read. Matches the tool's own
    /// default so the two agree about what "recently" means.
    static let historyDays = 30

    private static func historyStart() -> Date? {
        Calendar.current.date(byAdding: .day, value: -historyDays, to: Date())
    }

    /// The reasons come back in the user's language while the prompt stays
    /// numeric, so this is the one place a language is named. Indonesian
    /// because that is who this app is for; `schedule.txt` says the same in
    /// its own words, and this keeps the two from disagreeing silently.
    static let reasonLanguage = Locale.Language(identifier: "id")

    static var dueReason: String { .inAppLanguage("Jatuh tempo hari ini.") }
    static var fallbackReason: String { .inAppLanguage("Dipilih menurut urutan jatuh tempo.") }

    /// Leitner order — what the app did before this agent existed. Not so much
    /// an error path as the floor underneath one.
    private func fallback(_ due: [CardSnapshot], limit: Int) -> Plan {
        let chosen = Array(due.prefix(limit))
        return Plan(
            cards: chosen, reasons: chosen.map { _ in Self.fallbackReason },
            strugglingTopic: nil, shallowTopic: nil
        )
    }

    // MARK: - The prompt, in numbers only

    private func prompt(
        candidates: [CardSnapshot],
        topics: TopicLabels,
        history: [TopicRecall],
        limit: Int
    ) -> String {
        let now = Date()
        let cardLines = candidates.enumerated().map { index, card in
            // Through `TimeScale`, like every other date in the app (15D.3).
            // Hardcoded seconds-per-day here disagreed with `factual` below,
            // which does scale — so in debug mode the prompt said "overdue 0d"
            // for a card the reason described as waiting 15,840 days.
            let overdue = card.nextReviewAt.map {
                max(0, Int(now.timeIntervalSince($0) / TimeScale.current.unit))
            } ?? 0
            return "\(index + 1). box \(card.leitnerBox), "
                + "\(card.format == .flashcard ? "flashcard" : "choice"), "
                + "topic \(topics.label(for: card)), overdue \(overdue)d"
        }

        let historyLines = history.compactMap { recall -> String? in
            guard let label = topics.label(forTopic: recall.topic) else { return nil }
            return "\(label): forgotten \(recall.forgotten) of \(recall.reviewed)"
        }

        let historyBlock = historyLines.isEmpty
            ? "No review history yet."
            : historyLines.joined(separator: "\n")

        return """
            Recall over the last \(Self.historyDays) days, by topic:
            \(historyBlock)

            Cards due, numbered. Choose at most \(limit), by number.
            \(cardLines.joined(separator: "\n"))
            """
    }

    // MARK: - Trace

    /// Summary only, never the transcript (15H.2).
    @MainActor
    private func trace(
        plan: Plan,
        started: ContinuousClock.Instant,
        clock: ContinuousClock,
        dueCount: Int
    ) {
        let elapsed = clock.now - started
        let seconds = Double(elapsed.components.seconds)
            + Double(elapsed.components.attoseconds) / 1e18
        AgentTraceStore.record(
            AgentTrace(
                // Loop 2 spans many notes, so there is no single note it
                // belongs to. The first chosen card's note is the closest true
                // answer; a zero UUID would read as a bug in the trace view.
                noteID: plan.cards.first?.noteID ?? UUID(),
                duration: seconds,
                loop: "schedule",
                // Empty, and honestly so: the due list and the forgetting
                // history are computed here, not fetched by the model. See
                // the type comment for why they cannot be tools.
                toolCalls: [],
                cardsProposed: dueCount,
                cardsKept: plan.cards.count,
                instructionsVersion: AgentInstructions.version(of: "schedule"),
                outcome: plan.isEmpty
                    ? .inAppLanguage("Tidak ada yang dipilih dari \(dueCount) kartu")
                    : .inAppLanguage("\(plan.cards.count) dari \(dueCount) kartu dipilih"),
                reasons: plan.reasons
            ),
            context: ModelContext(container)
        )
        AppLog.agent.notice("Schedule done due=\(dueCount) chosen=\(plan.cards.count)")
    }
}

// MARK: - Topics as labels

/// Topic names, replaced by `T1`, `T2`… on the way in and restored on the way
/// out.
///
/// The same trick as numbering the cards, for the same two reasons: a label
/// cannot be hallucinated into something that exists, and a label carries no
/// language. A topic called "jaringan" would otherwise put Indonesian into a
/// prompt that must not have any (17.5).
struct TopicLabels: Sendable, Equatable {
    private let ordered: [String]

    init(cards: [CardSnapshot]) {
        var seen: [String] = []
        for topic in cards.map(\.topic) where !topic.isEmpty && !seen.contains(topic) {
            seen.append(topic)
        }
        ordered = seen
    }

    /// `T0` for a card with no topic at all. Named rather than omitted so the
    /// model sees that those cards are grouped, not missing.
    func label(for card: CardSnapshot) -> String {
        label(forTopic: card.topic) ?? "T0"
    }

    func label(forTopic topic: String) -> String? {
        guard let index = ordered.firstIndex(of: topic) else { return nil }
        return "T\(index + 1)"
    }

    /// The way back. Only labels this instance handed out resolve, so an
    /// invented `T9` becomes nothing rather than someone else's topic.
    func topic(forLabel label: String) -> String? {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard trimmed.hasPrefix("T"), let number = Int(trimmed.dropFirst()) else { return nil }
        let index = number - 1
        guard ordered.indices.contains(index) else { return nil }
        return ordered[index]
    }
}

// MARK: - What the model returns

/// The shape the model must answer in (13).
///
/// Small on purpose. Every field is another thing that can be wrong, and
/// everything here is checked before it is used.
@Generable
struct GeneratedSchedule {
    @Guide(description: "The chosen cards, in the order they should be sent. Fewer is fine.", .count(0...10))
    var choices: [GeneratedChoice]

    /// 8B.2. A label, not a name, so it can be matched rather than believed.
    @Guide(description: "If three or more cards were answered wrong across ONE topic, that topic's label, for example T2. Otherwise empty.")
    var strugglingTopic: String

    /// 8B.7. The other half of the same reading.
    @Guide(description: "If one topic has flashcards answered right but choices answered wrong, that topic's label. Otherwise empty.")
    var shallowTopic: String
}

@Generable
struct GeneratedChoice {
    @Guide(description: "The number of the card from the numbered list.")
    var number: Int

    @Guide(description: "One short sentence on why this card now.")
    var reason: String
}

// MARK: - The guard

/// The Verifier's counterpart for loop 2 (17.3).
///
/// Loop 1 checks cards against the material they came from. There is no
/// material here, and the check is easier for it: the model chose from a list
/// this app wrote, so every claim it makes is decidable by construction. A
/// number is in range or it is not. A label was handed out or it was not.
///
/// A separate type, callable from a test with no model at all, for the same
/// reason `Verifier` is one: the rules are the part that must not drift.
enum SchedulePlan {
    /// Why a choice was dropped. Counted and logged, never shown as jargon.
    enum Rejection: String, CaseIterable {
        case numberOutOfRange
        case alreadyChosen
        case tooManyFromOneNote
        case overLimit
    }

    /// No more than this many cards from one note, however good the model
    /// thinks they are. Variety is what keeps a three-card session from
    /// feeling like one long question (schedule.txt, "Balance").
    static let maximumPerNote = 2

    static let maximumReasonLength = 140

    static func accept(
        _ generated: GeneratedSchedule,
        candidates: [CardSnapshot],
        topics: TopicLabels,
        limit: Int
    ) -> ScheduleAgent.Plan {
        var cards: [CardSnapshot] = []
        var reasons: [String] = []
        var perNote: [UUID: Int] = [:]
        var rejections: [Rejection: Int] = [:]

        for choice in generated.choices {
            guard let card = card(at: choice.number, in: candidates) else {
                rejections[.numberOutOfRange, default: 0] += 1
                continue
            }
            guard !cards.contains(where: { $0.id == card.id }) else {
                rejections[.alreadyChosen, default: 0] += 1
                continue
            }
            guard perNote[card.noteID, default: 0] < maximumPerNote else {
                rejections[.tooManyFromOneNote, default: 0] += 1
                continue
            }
            guard cards.count < limit else {
                rejections[.overLimit, default: 0] += 1
                continue
            }
            cards.append(card)
            reasons.append(clean(choice.reason, for: card))
            perNote[card.noteID, default: 0] += 1
        }

        reasons = distinct(reasons, for: cards)

        for (reason, count) in rejections.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            AppLog.agent.notice(
                "Schedule dropped \(count) choice(s): \(reason.rawValue, privacy: .public)"
            )
        }

        return ScheduleAgent.Plan(
            cards: cards,
            reasons: reasons,
            strugglingTopic: topics.topic(forLabel: generated.strugglingTopic),
            shallowTopic: topics.topic(forLabel: generated.shallowTopic)
        )
    }

    /// One-based, because the prompt is one-based. An off-by-one here would
    /// send the wrong card with a confident reason attached to it, which is
    /// worse than sending nothing at all.
    private static func card(at number: Int, in candidates: [CardSnapshot]) -> CardSnapshot? {
        let index = number - 1
        guard candidates.indices.contains(index) else { return nil }
        return candidates[index]
    }

    /// A reason repeated across cards is not a reason.
    ///
    /// Measured on device: asked for three cards, the model returned the same
    /// sentence three times — true of every card, and therefore evidence for
    /// none. The stage this loop exists to pass is "chooses with a reason, not
    /// at random", and three identical sentences do not clear it.
    ///
    /// The repeats are replaced with facts about that card, in the app's own
    /// words. Not invention: the box and the wait are what the model was shown
    /// in the first place. The first use of a sentence is kept, because the
    /// model may well have meant it about that one.
    private static func distinct(
        _ reasons: [String],
        for cards: [CardSnapshot]
    ) -> [String] {
        var seen: Set<String> = []
        return reasons.enumerated().map { index, reason in
            guard seen.insert(reason.lowercased()).inserted else {
                return factual(cards[index])
            }
            return reason
        }
    }

    /// What the model was told about this card, said back plainly.
    static func factual(_ card: CardSnapshot) -> String {
        let waited = card.nextReviewAt.map {
            max(0, Int(Date().timeIntervalSince($0) / TimeScale.current.unit))
        } ?? 0
        // Through `TimeScale`, like the arithmetic above it: in debug mode a
        // unit is a minute, and "82 hari" for a note saved an hour ago is a
        // sentence the user has every reason to disbelieve.
        // One key per unit rather than `unitName` spliced in, so English can
        // say "1 day" and "3 days" — a spliced word cannot take a plural.
        let wait: String
        switch (waited > 0, TimeScale.current) {
        case (false, _): wait = ""
        case (true, .production): wait = .inAppLanguage(", menunggu \(waited) hari")
        case (true, .debug): wait = .inAppLanguage(", menunggu \(waited) menit")
        }
        let topic: String = card.topic.isEmpty ? "" : .inAppLanguage(", topik \(card.topic)")
        return .inAppLanguage("Kotak \(card.leitnerBox)\(wait)\(topic).")
    }

    /// Reasons are shown to the user, so they get the same treatment as any
    /// other model text: trimmed, capped, never allowed to be empty — and
    /// never allowed to quote the scaffolding.
    ///
    /// Measured on device: asked why it chose a card, the model answered
    /// *"Card T5 overdue 0d. Topic T5 forgotten 16 of 20. Box 5, flashcard"* —
    /// for a card in box 4. Two faults in one sentence. `T5` is an internal
    /// label that means nothing to the user, and the box number was simply
    /// wrong, because the model was reciting the prompt rather than reading
    /// it.
    ///
    /// A sentence that recites the input is not a reason, and it cannot be
    /// repaired by substituting the label back: the numbers beside it are
    /// unreliable for the same reason. So it is replaced wholesale with facts
    /// about that card, in the app's own words.
    private static func clean(_ reason: String, for card: CardSnapshot) -> String {
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return factual(card) }
        guard !recitesTheScaffolding(trimmed) else { return factual(card) }
        return String(trimmed.prefix(maximumReasonLength))
    }

    /// A topic label anywhere in the sentence gives it away. Matched as a
    /// whole word so an Indonesian sentence that happens to contain "t1"
    /// inside a longer word is left alone.
    private static func recitesTheScaffolding(_ reason: String) -> Bool {
        reason.range(of: #"\bT\d+\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

// MARK: - The whole daily pass

extension ScheduleAgent {
    /// Choose, act on what was found, and hand the result to the notifications.
    ///
    /// One function because there are two callers and they must not diverge:
    /// the background task, which may never fire, and the app coming forward,
    /// which always does. A user whose device never grants a background wake
    /// gets exactly the same behaviour a moment later.
    @MainActor
    @discardableResult
    static func runDaily(container: ModelContainer) async -> Plan {
        let plan = await ScheduleAgent(container: container).run()

        let context = ModelContext(container)
        // The one change loop 2 makes to the store, and it happens before the
        // reminders are built so the demoted cards are already in box 1 when
        // the notification decides what is due (8B.2).
        if let topic = plan.strugglingTopic {
            let moved = ReviewService.demoteTopic(topic, context: context)
            AppLog.agent.notice("Schedule demoted \(moved) card(s) on one topic")
        }

        let cards = (try? context.fetch(FetchDescriptor<Card>())) ?? []
        await NotificationService.reschedule(for: cards, preferring: plan.cards.map(\.id))
        return plan
    }
}

// MARK: - Once a day, not once a launch

extension ScheduleAgent {
    /// The in-app half of the schedule (2).
    ///
    /// Called whenever the app comes forward, and it usually does nothing: the
    /// plan is worth about a day, and a model call takes tens of seconds on a
    /// device the user is holding. Running it on every launch would put a
    /// stall in front of someone who opened the app to read one note.
    ///
    /// Scaled by `TimeScale`, so a demo in debug mode replans every minute
    /// instead of every day — the same knob the Leitner intervals use, for
    /// the same reason (15B.1).
    @MainActor
    @discardableResult
    static func runDailyIfNeeded(container: ModelContainer) async -> Plan? {
        let now = Date()
        if let last = lastPlannedAt, now.timeIntervalSince(last) < replanInterval {
            return nil
        }
        // Stamped before the run, not after. A model call that hangs or is
        // cancelled must not leave the app retrying on every foreground.
        lastPlannedAt = now
        return await runDaily(container: container)
    }

    /// One day of whatever a day currently means.
    static var replanInterval: TimeInterval { TimeScale.current.unit }

    private static let lastPlannedKey = "schedule.lastPlannedAt"

    /// In the App Group, so the value survives a reinstall of nothing and is
    /// visible to the debug panel that clears it.
    static var lastPlannedAt: Date? {
        get { AppGroup.defaults?.object(forKey: lastPlannedKey) as? Date }
        set { AppGroup.defaults?.set(newValue, forKey: lastPlannedKey) }
    }
}
