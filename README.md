# littlebrain

An iPhone app that turns what you read (an article, an AI answer, a screenshot) into flashcards, then brings them back on a Leitner schedule through interactive notifications and a widget. Every model call runs on device with Apple's Foundation Models.

![littlebrain](littlebrain.png)

## How it works

- **Capture.** Share selected text or a screenshot from any app. The note is saved right away; screenshots are read with on-device OCR.
- **Cards.** Foundation Models writes the cards in the background. Indonesian material goes through Apple's Translation framework first, because the model doesn't accept Indonesian input, and the cards come back in Indonesian.
- **Verifier.** Rules that code can decide live in Swift (`littlebrain/Agent/Verifier.swift`), not in the prompt: no yes/no answers, no duplicate options, no answers that repeat the question, no over-long questions.
- **Review.** Five Leitner boxes space each card from 1 to 30 days. Cards come back through notifications you can answer without opening the app, a widget, and the app itself.

## Evaluation

Measured on an iPhone 17 with 12 test notes (Indonesian, English, long, conceptual, throwaway, duplicate, broken OCR, mixed, empty). Foundation Models fails every request in the simulator, so evaluation runs on a device.

Each card is scored by hand on five criteria (source, depth, clarity, worth remembering, format), 1–3 each, so 5–15 per card. Four defects are also checked by code on every run and must stay at zero.

| Change | Average score | Yes/no cards |
|---|---|---|
| Baseline prompt | 9.5 | 5 |
| Prompt forbids yes/no more firmly | 9.41 | 6 |
| Same rule in the Swift Verifier | **10.38** | **0** |

Running identical code twice gave 11.08 and 9.44, a bigger swing than the fix itself. Since then every change is judged over at least three runs, and gaps under 1.5 points count as unmeasured. All 15 experiments, including the rolled-back ones, are in [EVAL.md](EVAL.md) (Indonesian).

## Run it

Requires Xcode 26, an iPhone with Apple Intelligence (iOS 26), and your own development team in Signing & Capabilities.

```bash
open littlebrain.xcodeproj    # scheme: littlebrain
```

Tests (406):

```bash
xcodebuild test -scheme littlebrainTests -destination 'platform=iOS Simulator,name=iPhone 17'
```

The on-device evaluation (`EvalRunnerTests`) is skipped in the simulator; run it on an iPhone to get scores.

## Stack

SwiftUI, Foundation Models, Translation, Vision, SwiftData, App Intents, WidgetKit.
