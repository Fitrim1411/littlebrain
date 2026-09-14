//
//  CardSchema.swift
//  littlebrain
//

import FoundationModels
import Foundation

/// What the model is asked to produce (13).
///
/// `@Generable` constrains generation to this shape, so the model cannot
/// return prose where a card was expected. It does **not** make the content
/// true — every field still passes the Verifier before reaching the user (17).
///
/// Kept deliberately small. Each extra field is another thing a small model
/// can get wrong, and another thing to check.
@Generable
struct GeneratedCardSet {
    /// The language rule lives here, not only in the instructions. Measured:
    /// with the rule stated only in the instructions the model wrote perfect
    /// Indonesian cards and then an English summary — the field-level guide is
    /// what it reads while filling this field.
    @Guide(description: "ONE OR TWO SENTENCES, in the same language as the questions below. In your own words — never copy the material back.")
    var summary: String

    @Guide(description: "Two to five topic tags, all lowercase, in the same language as the questions below.", .count(2...5))
    var tags: [String]

    @Guide(description: "The cards. May be empty when the material is not worth remembering.", .count(0...5))
    var cards: [GeneratedCard]

    /// Why the list is empty, when it is. The instructions ask for an empty
    /// list plus a reason rather than weak cards, and without somewhere to
    /// put the reason the model tends to invent cards instead.
    @Guide(description: "If there are no cards, why not, in the same language as the summary. Otherwise empty.")
    var skipReason: String
}

@Generable
struct GeneratedCard {
    @Guide(description: "flashcard or multipleChoice")
    var format: GeneratedCardFormat

    /// The depth instruction lives here rather than in `capture.txt`, and the
    /// placement is the whole point.
    ///
    /// A prohibition in the instructions was measured and it backfired:
    /// forbidding yes/no questions in prose took them from five to six, and
    /// brought back word for word the question the ban was written against
    /// (EVAL.md, percobaan 1). A field-level guide is the one thing that has
    /// worked — the summary came back English until the language rule moved
    /// into the guide above, because a guide is what the model reads while
    /// filling this field.
    ///
    /// Positive rather than prohibitive for the same reason. "Never ask what
    /// something is called" gives a small model the salient words and no
    /// shape to produce; "ask why or how" gives it one.
    ///
    /// **The clause about the material is load-bearing, not politeness.**
    /// Asking for reasons from material that states none is asking it to
    /// invent them, which is `answerNotInSource` and the commonest way a card
    /// dies. Depth and grounding pull against each other here.
    ///
    /// **The comparison clause is aimed at one measured failure.** Material
    /// that sets two things side by side — the shape the user shares most, an
    /// Instagram post comparing 2.4 GHz with 5 GHz — makes the model ask which
    /// of them wins, and `Verifier.isReversibleComparison` throws every one of
    /// those away. Checked against that rule directly:
    ///
    /// ```
    /// Frekuensi mana yang lebih cepat, 2.4 atau 5 GHz?   ditolak
    /// Manakah frekuensi dengan jangkauan terluas?        ditolak
    /// Apa yang menyebabkan 2.4 GHz lebih rendah?         lolos
    /// Mengapa sinyal 2.4 GHz menjangkau lebih jauh?      lolos
    /// ```
    ///
    /// The material is fine and the rule is right — a picked winner is the one
    /// mistake no word matching can catch, because the defect is a reversed
    /// direction. Naming one side keeps the comparison and loses the reversal.
    @Guide(description: "The question. Ask why something happens or how it works whenever the material explains that; ask what something is when it does not. When the material compares two things, ask about one of them by name, never which of them wins. Under 120 characters so it fits a notification banner.")
    var question: String

    /// Bounded in length, and the bound is aimed at `FormatBalancer` rather
    /// than at the reader.
    ///
    /// EVAL.md percobaan 12 found why almost no picker is ever built, and it
    /// is not a threshold anywhere in the balancer: the answers the model
    /// writes *inside one note* run from one word to twenty, and
    /// `optionLengthRatio` holds the three options of a picker to within a
    /// factor of two of each other. No pair of those can sit in the same
    /// question, so there is nothing to build from. `DefinitionCards` never
    /// fails for the mirror reason — its options are terms, and terms are all
    /// the same size.
    ///
    /// Three to six is chosen against that ratio, not picked for taste: six is
    /// exactly twice three, so any two answers that obey this guide are
    /// comparable in length **by construction**.
    ///
    /// Nothing is lost by shortening it. `explanation` is the field for the
    /// sentence the answer used to be, and it is what the user reads after
    /// answering — a twenty word answer was doing the explanation's job in the
    /// one field that also has to fit on a button.
    ///
    /// A guide rather than a line in `capture.txt`, because a guide is the
    /// only thing that has worked here: the summary came back English until
    /// the language rule moved into a guide, and the one prohibition put in
    /// prose made its own failure *more* common.
    ///
    /// **The risk, named before it is measured.** `Verifier.isGrounded` marks
    /// the strict branch at three significant words or fewer — a short answer
    /// has to appear in the material whole, where a long one is allowed 60%.
    /// Shorter answers land in that branch more often. The bet is that they
    /// also earn it, since a six word answer is far likelier to be a span of
    /// the material than a rewritten sentence is.
    @Guide(description: "The correct answer: a phrase of three to six words. Never a full sentence — put the reasoning in the explanation instead.")
    var answer: String

    @Guide(description: "One or two sentences on why the answer is right.")
    var explanation: String

    /// Includes the correct answer. Position is not fixed: the Verifier finds
    /// the answer by matching text, and the UI shuffles on every presentation.
    @Guide(description: "For multipleChoice, three or four options including the correct answer. Empty for flashcard.", .count(0...4))
    var options: [String]
}

@Generable
enum GeneratedCardFormat {
    case flashcard
    case multipleChoice
}

extension GeneratedCardFormat {
    var cardFormat: CardFormat {
        switch self {
        case .flashcard: return .flashcard
        case .multipleChoice: return .multipleChoice
        }
    }
}
