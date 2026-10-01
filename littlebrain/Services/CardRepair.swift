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
        // Before the rebalance, not after: a picker sent back here is a
        // flashcard the balancer is then free to pick up again, this time
        // under a rule that holds across every pair.
        demoteUnevenChoices(context: context)
        rebalanceUntouched(context: context)
    }

    /// Gives cards cut before today's format share a picker, when the note
    /// they belong to can supply the options.
    ///
    /// `FormatBalancer` only ever runs inside capture, so it only ever reaches
    /// a note while that note is being made. Every card already in the store
    /// was balanced by whatever share shipped the day it was cut, and that
    /// share has now moved three times. Someone asking why their reviews are
    /// still flashcards is not looking at new notes — they are looking at the
    /// deck they already have, and nothing in the app ever went back to it.
    ///
    /// Only cards the user has never been shown are rewritten. That is the
    /// same line `balance(_:existing:)` draws around an older card, for the
    /// same reason: changing the format of a card someone is midway through
    /// learning is not a rebalance, it is a different card. A card with no
    /// `ReviewLog` has never been answered, so there is nothing to be midway
    /// through — and the log is the only honest record of that, since
    /// `leitnerBox` stays 1 whether a card was never seen or answered wrong.
    ///
    /// Idempotent, which is what lets it sit beside the other repairs and run
    /// on every foreground: `balance` converts only up to the target, so a
    /// second run finds the target already met and writes nothing.
    @discardableResult
    static func rebalanceUntouched(context: ModelContext) -> Int {
        guard let notes = try? context.fetch(FetchDescriptor<Note>()) else { return 0 }

        var changed = 0
        for note in notes {
            let active = note.cards.filter { $0.state == .active }
            let untouched = active.filter { $0.reviewLogs.isEmpty }
            guard !untouched.isEmpty else { continue }
            let reviewed = active.filter { !$0.reviewLogs.isEmpty }
            changed += FormatBalancer.balance(untouched, existing: reviewed).toChoice
        }
        guard changed > 0 else { return 0 }

        do {
            try context.save()
        } catch {
            AppLog.queue.error("Rebalancing old cards failed: \(error.localizedDescription)")
            return 0
        }
        // Counts only, never the text (16).
        AppLog.queue.notice("Rebalanced \(changed) unreviewed card(s) into multiple choice")
        return changed
    }

    /// Sends back to flashcard the pickers whose options never held together.
    ///
    /// The length rule is enforced where options are built, and a card
    /// already in the store was built by whatever version shipped that day.
    /// The version that compared each candidate to the answer alone left
    /// sets spread three times apart — a phrase beside a paragraph, which
    /// gives its answer away by shape and teaches nothing. Those cards were
    /// written by this app, onto this device, and no later rule reached them.
    ///
    /// Only cards never reviewed, the same line `rebalanceUntouched` draws
    /// and for the same reason: changing the format of a card someone is
    /// midway through learning is not a repair.
    ///
    /// Idempotent. Whatever the balancer builds next passes
    /// `isEvenInLength`, so a second run finds nothing to demote.
    @discardableResult
    static func demoteUnevenChoices(context: ModelContext) -> Int {
        guard let cards = try? context.fetch(FetchDescriptor<Card>()) else { return 0 }

        let uneven = cards.filter {
            $0.format == .multipleChoice
                && $0.reviewLogs.isEmpty
                && !FormatBalancer.isEvenInLength($0.options)
        }
        guard !uneven.isEmpty else { return 0 }

        for card in uneven {
            card.format = .flashcard
            card.options = []
        }

        do {
            try context.save()
        } catch {
            AppLog.queue.error("Demoting uneven pickers failed: \(error.localizedDescription)")
            return 0
        }
        // Counts only, never the text (16).
        AppLog.queue.notice("Sent back \(uneven.count) picker(s) whose options were uneven")
        return uneven.count
    }

    /// Removes cards whose note has been gone for a week.
    ///
    /// Every screen reaches a card through `note.cards`, so one without a note
    /// is invisible: it cannot be reviewed, edited, or deleted by hand. Two
    /// arrived inside a queued answer and did exactly that.
    ///
    /// iCloud added an innocent way to be one (15J.5). Records arrive in
    /// batches, and a relationship is linked only once both ends are here, so
    /// a synced card can sit without its note for a while. Deleting it then
    /// deletes it on every device — the loss sync exists to prevent. So a card
    /// goes only after it has been an orphan on this device for a week, far
    /// longer than any delivery takes. The first sighting lives in `defaults`,
    /// per device, because it is this device's observation.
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
    static func removeOrphans(
        context: ModelContext,
        now: Date = Date(),
        defaults: UserDefaults = .standard
    ) -> Int {
        guard let cards = try? context.fetch(FetchDescriptor<Card>()) else { return 0 }

        // Rebuilt from the current orphans only, so a card whose note arrived
        // is forgotten and starts from zero if it is ever orphaned again.
        let seen = defaults.dictionary(forKey: orphanSightingsKey) as? [String: Date] ?? [:]
        var sightings: [String: Date] = [:]
        for card in cards where card.note == nil {
            sightings[card.id.uuidString] = seen[card.id.uuidString] ?? now
        }
        defer { defaults.set(sightings, forKey: orphanSightingsKey) }

        let expired = cards.filter { card in
            sightings[card.id.uuidString].map { now.timeIntervalSince($0) >= orphanGrace } ?? false
        }
        guard !expired.isEmpty else { return 0 }

        // Read before deleting: a deleted model's fields are gone after save.
        let expiredIDs = expired.map(\.id.uuidString)
        for card in expired { context.delete(card) }
        do {
            try context.save()
        } catch {
            AppLog.queue.error("Removing orphan cards failed: \(error.localizedDescription)")
            return 0
        }
        for id in expiredIDs { sightings[id] = nil }
        AppLog.queue.notice("Removed \(expiredIDs.count) card(s) with no parent note")
        return expiredIDs.count
    }

    private static let orphanGrace: TimeInterval = 7 * 24 * 60 * 60
    private static let orphanSightingsKey = "orphanSightings"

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
    /// Also strips the lettering the material brought with it, since that has
    /// to come off the answer and the options in the same pass or the
    /// equality this method exists to protect breaks again.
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
            // Lettering copied out of the material comes off first, answer
            // and options together, for the reason `Verifier.unnumbered`
            // gives. New cards lose it in `Verifier`; cards already in the
            // store were written before that existed, and a shuffled D, B,
            // A, C down the page is what the user actually sees.
            let plain = Verifier.unnumbered(
                answer: card.answer.trimmingCharacters(in: .whitespacesAndNewlines),
                options: card.options
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            )
            let answer = plain.answer
            let options = plain.options
            // Already sound: leave it exactly as it is rather than rewriting
            // every card on every foreground.
            if options.count >= Verifier.minimumOptions,
               options.filter({ $0 == answer }).count == 1,
               options == card.options, answer == card.answer {
                continue
            }

            let repaired = options.map {
                Verifier.normalise($0) == Verifier.normalise(answer) ? answer : $0
            }

            card.answer = answer
            if repaired.filter({ $0 == answer }).count == 1,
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
