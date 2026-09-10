//
//  CardRepair.swift
//  littlebrain
//

import Foundation
import SwiftData
import OSLog

/// Fixes multiple choice cards whose answer is not, literally, one of their
/// own options.
///
/// Five places decide whether the user picked correctly with `option ==
/// card.answer` — plain string equality, in `ReviewView` and in the
/// notification. `Verifier` compared them normalised and stored the options
/// untrimmed, so "Empat" beside "Empat." passed every rule and then marked the
/// right answer wrong and dropped its card to box one.
///
/// `Verifier` no longer stores them that way, but cards already in the store
/// were written by the version that did, and one of them crashed the app on a
/// device the moment it was answered — the DEBUG invariant fired inside
/// `ReviewService.record`. New rules do not reach old rows, so this does.
///
/// Runs when the app comes forward, beside the other things that repair state
/// there. It reads every card once, which is the same thing the DEBUG
/// invariants already do, and writes only when something is actually wrong.
@MainActor
enum CardRepair {
    /// Everything the store needs done before a card can be shown or answered.
    static func run(context: ModelContext) {
        removeOrphans(context: context)
        activateWaitingCards(context: context)
        alignOptions(context: context)
    }

    /// Removes cards whose note is gone.
    ///
    /// Every screen reaches a card through `note.cards`, so one without a note
    /// is invisible: it cannot be reviewed, edited, or deleted by hand, and it
    /// fails the invariant that every card belongs to a note — which in DEBUG
    /// takes the app down the moment anything touches it. Two arrived inside a
    /// queued answer and did exactly that.
    ///
    /// Its history is not lost with it. `ReviewLog` keeps its own `cardID` and
    /// outlives the card on purpose (15D.6), which is the same reason deleting
    /// a note keeps its logs.
    ///
    /// Safe to run even while a capture is in flight, and that is worth
    /// stating because it looks unsafe. `CaptureAgent.save` builds its cards
    /// and sets `card.note` with no `await` in between, and both it and this
    /// are on the main actor — so a card halfway through being made can never
    /// be what this fetch returns.
    @discardableResult
    static func removeOrphans(context: ModelContext) -> Int {
        guard let cards = try? context.fetch(FetchDescriptor<Card>()) else { return 0 }

        let orphans = cards.filter { $0.note == nil }
        guard !orphans.isEmpty else { return 0 }

        for card in orphans { context.delete(card) }
        do {
            try context.save()
        } catch {
            AppLog.queue.error("Removing orphan cards failed: \(error.localizedDescription)")
            return 0
        }
        AppLog.queue.notice("Removed \(orphans.count) card(s) with no parent note")
        return orphans.count
    }

    /// Lets in cards left waiting by the approval gate that no longer exists.
    ///
    /// For a few hours the app held cards cut from the material in
    /// `CardState.pending` until the user tapped to approve them. It was built,
    /// used on a device, and taken out again — an inbox of not-quite-cards
    /// moved work back to the user on the screen that was supposed to be
    /// finished.
    ///
    /// Taking the gate out took the only way past it with it. Every screen,
    /// the notification, the Leitner boxes and the schedule agent all filter on
    /// `.active`, so a card left `pending` is a card that exists, is counted
    /// nowhere, and can never be reviewed — made and then buried. Rule 20
    /// forbids exactly that, and these rows are the app's own doing.
    ///
    /// The review clock starts now rather than when the card was cut, for the
    /// same reason the approve button used to set it: a card let in today
    /// should not arrive already overdue.
    @discardableResult
    static func activateWaitingCards(context: ModelContext) -> Int {
        guard let cards = try? context.fetch(FetchDescriptor<Card>()) else { return 0 }

        var activated = 0
        for card in cards where card.state == .pending {
            card.state = .active
            card.nextReviewAt = LeitnerScheduler.nextReviewDate(forBox: card.leitnerBox)
            activated += 1
        }
        guard activated > 0 else { return 0 }

        do {
            try context.save()
        } catch {
            AppLog.queue.error("Activating waiting cards failed: \(error.localizedDescription)")
            return 0
        }
        AppLog.queue.notice("Let in \(activated) card(s) left waiting by the removed gate")
        return activated
    }

    /// Aligns options with answers, and says how many cards it touched.
    ///
    /// Two outcomes per broken card, and the second is the honest one. If an
    /// option matches the answer once the two are compared the way every rule
    /// compares them, that option becomes the answer, character for
    /// character. If *none* does, the card cannot be answered correctly at all
    /// — no tap on it would ever be right — so it becomes the flashcard it
    /// should have been, keeping the question and the answer, which are the
    /// parts worth anything.
    @discardableResult
    static func alignOptions(context: ModelContext) -> (aligned: Int, demoted: Int) {
        guard let cards = try? context.fetch(FetchDescriptor<Card>()) else { return (0, 0) }

        var aligned = 0
        var demoted = 0

        for card in cards where card.format == .multipleChoice {
            let options = card.options
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            // Already sound: leave it exactly as it is rather than rewriting
            // every card on every foreground.
            if options.count >= Verifier.minimumOptions,
               options.filter({ $0 == card.answer }).count == 1,
               options == card.options {
                continue
            }

            let repaired = options.map {
                Verifier.normalise($0) == Verifier.normalise(card.answer) ? card.answer : $0
            }

            if repaired.filter({ $0 == card.answer }).count == 1,
               repaired.count >= Verifier.minimumOptions {
                card.options = repaired
                aligned += 1
            } else {
                card.format = .flashcard
                card.options = []
                demoted += 1
            }
        }

        guard aligned > 0 || demoted > 0 else { return (0, 0) }

        do {
            try context.save()
        } catch {
            AppLog.queue.error("Card repair failed: \(error.localizedDescription)")
            return (0, 0)
        }
        // Counts only, never the text (16).
        AppLog.queue.notice("Card repair: \(aligned) aligned, \(demoted) demoted to flashcard")
        return (aligned, demoted)
    }
}
