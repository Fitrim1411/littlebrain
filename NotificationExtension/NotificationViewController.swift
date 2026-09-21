//
//  NotificationViewController.swift
//  NotificationExtension
//

import UIKit
import UserNotifications
import UserNotificationsUI
import OSLog

/// Cards answered inside the banner (4.1). Nothing here reads SwiftData: the
/// whole session arrives in `userInfo`, and answers leave through the App
/// Group queue (15D.1, 3E).
final class NotificationViewController: UIViewController, UNNotificationContentExtension {
    private var cards: [NotificationCard] = []
    private var index = 0

    private let stack = UIStackView()
    private let progressLabel = UILabel()
    private let questionLabel = UILabel()
    private let sourceLabel = UILabel()
    private let feedbackLabel = UILabel()
    private let buttons = UIStackView()

    /// iOS gives the extension a short life and little memory, so the layout
    /// is built once and only its contents change.
    override func viewDidLoad() {
        super.viewDidLoad()

        // The banner supplies its own material behind this view.
        view.backgroundColor = .clear
        progressLabel.font = .preferredFont(forTextStyle: .caption1)
        progressLabel.textColor = .secondaryLabel

        questionLabel.font = .preferredFont(forTextStyle: .headline)
        questionLabel.textColor = .label
        questionLabel.numberOfLines = 0

        // Under the question, not above it: the question is what the banner
        // is for, and this only says what it is about.
        sourceLabel.font = .preferredFont(forTextStyle: .caption2)
        sourceLabel.textColor = .secondaryLabel
        sourceLabel.numberOfLines = 1
        sourceLabel.isHidden = true

        feedbackLabel.font = .preferredFont(forTextStyle: .footnote)
        feedbackLabel.textColor = .secondaryLabel
        feedbackLabel.numberOfLines = 0
        feedbackLabel.isHidden = true

        buttons.axis = .vertical
        buttons.spacing = 8
        buttons.distribution = .fillEqually

        stack.axis = .vertical
        stack.spacing = 12
        // The caption belongs to the question above it, so it sits closer to
        // it than the stack's own spacing would put it.
        stack.setCustomSpacing(4, after: questionLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        [progressLabel, questionLabel, sourceLabel, feedbackLabel, buttons]
            .forEach(stack.addArrangedSubview)
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -16)
        ])

        // didReceive is what fills this in, but rendering something first
        // means the banner is never blank while waiting for it.
        showCurrentCard()
    }

    func didReceive(_ notification: UNNotification) {
        cards = NotificationPayload.decoded(from: notification.request.content.userInfo)?.cards ?? []
        AppLog.notif.notice("Banner opened with \(self.cards.count) cards")
        showCurrentCard()
    }

    // MARK: - One card at a time

    private func showCurrentCard() {
        feedbackLabel.isHidden = true
        clearButtons()

        sourceLabel.isHidden = true

        guard let card = cards[safe: index] else {
            progressLabel.text = nil
            questionLabel.text = cards.isEmpty
                ? .inAppLanguage("Tidak ada kartu di notifikasi ini. Buka littlebrain untuk review.")
                : .inAppLanguage("Selesai. Jawabanmu tersimpan.")
            resize()
            return
        }

        progressLabel.text = .inAppLanguage("Kartu \(index + 1) dari \(cards.count)")
        questionLabel.text = card.question
        // Absent on reminders scheduled by an older version, which is a
        // missing line rather than an empty one.
        if let source = card.source, !source.isEmpty {
            sourceLabel.text = .inAppLanguage("Materi: \(source)")
            sourceLabel.isHidden = false
        }

        switch card.format {
        case .flashcard:
            addButton(.inAppLanguage("Lihat jawaban")) { [weak self] in self?.revealAnswer(of: card) }
        case .multipleChoice:
            for option in card.options {
                addButton(option) { [weak self] in self?.choose(option, on: card) }
            }
        }
        resize()
    }

    private func revealAnswer(of card: NotificationCard) {
        clearButtons()
        showFeedback(card.answer, extra: card.explanation)
        // Same order, same colours, same side as the widget.
        addButtonPair(
            makeButton(.inAppLanguage("Ingat"), tint: .systemGreen, symbol: "checkmark") { [weak self] in
                self?.answer(card, .remembered)
            },
            makeButton(.inAppLanguage("Lupa"), tint: .systemOrange, symbol: "arrow.uturn.left") { [weak self] in
                self?.answer(card, .forgot)
            }
        )
        resize()
    }

    private func choose(_ option: String, on card: NotificationCard) {
        clearButtons()
        // Icon and words, and now colour as well — never colour alone
        // (15J.3), but never colour missing either. The two colours are the
        // widget's, the same ones "Ingat" and "Lupa" carry everywhere.
        //
        // Only the verdict takes the colour. The answer is carried in the
        // detail below it at the label's own colour, because orange means
        // "not this one" and putting the right answer in orange says the
        // opposite of what it is.
        let correct = option == card.answer
        let detail = correct ? "" : String.inAppLanguage("Jawabannya: \(card.answer)")
        showFeedback(
            correct ? .inAppLanguage("✓ Benar") : .inAppLanguage("✕ Belum tepat"),
            extra: [detail, card.explanation].filter { !$0.isEmpty }.joined(separator: "\n\n"),
            tint: correct ? .systemGreen : .systemOrange
        )
        answer(card, correct ? .remembered : .forgot, advance: false)
        addButton(index + 1 < cards.count ? .inAppLanguage("Lanjut") : .inAppLanguage("Selesai")) { [weak self] in
            self?.advance()
        }
        resize()
    }

    /// Writing to the queue takes milliseconds, so it finishes long before
    /// iOS stops this process (3E).
    private func answer(_ card: NotificationCard, _ result: ReviewResult, advance moveOn: Bool = true) {
        AnswerQueue.enqueue(
            PendingAnswer(cardID: card.id, result: result, surface: .notification)
        )
        if moveOn { advance() }
    }

    private func advance() {
        index += 1
        showCurrentCard()
    }

    // MARK: - Building blocks

    /// `tint` colours the verdict line and nothing else. `extra` keeps the
    /// label's own colour, so the answer shown after "Belum tepat" is not
    /// printed in the colour that means "not this one".
    private func showFeedback(_ text: String, extra: String, tint: UIColor? = nil) {
        let whole = extra.isEmpty ? text : "\(text)\n\n\(extra)"
        guard let tint else {
            feedbackLabel.attributedText = nil
            feedbackLabel.text = whole
            feedbackLabel.isHidden = false
            return
        }
        let styled = NSMutableAttributedString(
            string: whole,
            attributes: [
                .font: feedbackLabel.font as Any,
                .foregroundColor: UIColor.secondaryLabel
            ]
        )
        styled.addAttribute(
            .foregroundColor, value: tint, range: NSRange(location: 0, length: (text as NSString).length)
        )
        feedbackLabel.attributedText = styled
        feedbackLabel.isHidden = false
    }

    private func clearButtons() {
        buttons.arrangedSubviews.forEach { $0.removeFromSuperview() }
    }

    /// 44 points minimum, so an answer can be tapped without aiming.
    /// One button. `tint` and `symbol` are for the pair that says how the
    /// recall went, which the widget has always coloured and this had not —
    /// the same two words, in the same two colours, in the same order on both
    /// surfaces, so a glance means the same thing wherever the card turned up.
    ///
    /// Nothing else takes either. "Lihat jawaban", the options of a multiple
    /// choice, and "Lanjut" are all plain: colouring what carries no verdict
    /// only spends the meaning these two have.
    ///
    /// Colour is never the only signal (15J.3): the word carries it on its
    /// own, and the symbol carries it again for anyone the colour fails.
    private func makeButton(
        _ title: String,
        tint: UIColor? = nil,
        symbol: String? = nil,
        action: @escaping () -> Void
    ) -> UIButton {
        var configuration = UIButton.Configuration.bordered()
        configuration.title = title
        configuration.titleLineBreakMode = .byWordWrapping
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)
        if let symbol {
            configuration.image = UIImage(systemName: symbol)
            configuration.imagePadding = 8
        }
        if let tint {
            // The widget's look, reproduced rather than approximated: the
            // label takes the colour fully and the fill takes it faintly.
            //
            // `baseBackgroundColor` is not the way to get there. UIKit's
            // `.bordered()` fills it solid, unlike SwiftUI's, and setting it
            // alongside a matching `baseForegroundColor` put green on green
            // and orange on orange — two blank bars, which is how they
            // reached a phone. The fill has to be set on the background
            // directly, at the opacity SwiftUI uses.
            configuration.baseForegroundColor = tint
            configuration.background.backgroundColor = tint.withAlphaComponent(0.2)
        }

        let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in action() })
        // Centred for the coloured pair, which is one word on its own button,
        // and leading for everything else — a multiple choice option is a
        // sentence, and centred sentences are harder to scan down.
        button.contentHorizontalAlignment = tint == nil ? .leading : .center
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return button
    }

    /// One button on a line of its own, which is what everything except the
    /// verdict pair wants.
    private func addButton(
        _ title: String,
        tint: UIColor? = nil,
        symbol: String? = nil,
        action: @escaping () -> Void
    ) {
        buttons.addArrangedSubview(makeButton(title, tint: tint, symbol: symbol, action: action))
    }

    /// The verdict pair, side by side on one line.
    ///
    /// A row of its own rather than two more entries in the vertical stack.
    /// Vertical space is what a notification's question, answer and
    /// explanation are already competing for, and stacking two words spends a
    /// whole line of it. Side by side each button is around 170pt against a
    /// 44pt floor, so nothing is given up to buy that line back.
    ///
    /// It also puts them where the widget keeps them. A card turns up on
    /// either surface, and a pair that moves from beside to below trains the
    /// thumb towards the wrong one.
    ///
    /// Multiple choice options are deliberately *not* laid out this way: they
    /// are sentences, and they stay full width and stacked. The two controls
    /// look different because they are different — choosing an answer is not
    /// the same act as saying how well you knew it.
    private func addButtonPair(_ first: UIButton, _ second: UIButton) {
        let row = UIStackView(arrangedSubviews: [first, second])
        row.axis = .horizontal
        row.spacing = 8
        row.distribution = .fillEqually
        buttons.addArrangedSubview(row)
    }

    private func resize() {
        view.layoutIfNeeded()
        let height = stack.systemLayoutSizeFitting(
            CGSize(width: view.bounds.width - 32, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        preferredContentSize = CGSize(width: view.bounds.width, height: height + 32)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
