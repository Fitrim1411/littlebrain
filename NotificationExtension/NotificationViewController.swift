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

        feedbackLabel.font = .preferredFont(forTextStyle: .footnote)
        feedbackLabel.textColor = .secondaryLabel
        feedbackLabel.numberOfLines = 0
        feedbackLabel.isHidden = true

        buttons.axis = .vertical
        buttons.spacing = 8
        buttons.distribution = .fillEqually

        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        [progressLabel, questionLabel, feedbackLabel, buttons].forEach(stack.addArrangedSubview)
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

        guard let card = cards[safe: index] else {
            progressLabel.text = nil
            questionLabel.text = cards.isEmpty
                ? "Tidak ada kartu di notifikasi ini. Buka littlebrain untuk review."
                : "Selesai. Jawabanmu tersimpan."
            resize()
            return
        }

        progressLabel.text = "Kartu \(index + 1) dari \(cards.count)"
        questionLabel.text = card.question

        switch card.format {
        case .flashcard:
            addButton("Lihat jawaban") { [weak self] in self?.revealAnswer(of: card) }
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
        // Same order as the widget, not just the same colours. A card turns up
        // on either surface, and a pair that swaps sides between them trains
        // the thumb to hit the wrong one.
        addButton("Ingat", tint: .systemGreen, symbol: "checkmark") { [weak self] in
            self?.answer(card, .remembered)
        }
        addButton("Lupa", tint: .systemOrange, symbol: "arrow.uturn.left") { [weak self] in
            self?.answer(card, .forgot)
        }
        resize()
    }

    private func choose(_ option: String, on card: NotificationCard) {
        clearButtons()
        let correct = option == card.answer
        // Icon and words, never colour alone (15J.3).
        let verdict = correct ? "✓ Benar" : "✕ Belum tepat — \(card.answer)"
        showFeedback(verdict, extra: card.explanation)
        answer(card, correct ? .remembered : .forgot, advance: false)
        addButton(index + 1 < cards.count ? "Lanjut" : "Selesai") { [weak self] in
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

    private func showFeedback(_ text: String, extra: String) {
        feedbackLabel.text = extra.isEmpty ? text : "\(text)\n\n\(extra)"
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
    private func addButton(
        _ title: String,
        tint: UIColor? = nil,
        symbol: String? = nil,
        action: @escaping () -> Void
    ) {
        var configuration = UIButton.Configuration.bordered()
        configuration.title = title
        configuration.titleLineBreakMode = .byWordWrapping
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)
        if let symbol {
            configuration.image = UIImage(systemName: symbol)
            configuration.imagePadding = 8
        }
        if let tint {
            // The fill takes the colour; the label must not. Setting both to
            // the same colour was the first attempt, on the assumption that
            // `.bordered()` would use the background faintly the way SwiftUI's
            // does. It does not — it fills solid, so the word came out green
            // on green and orange on orange, and both buttons reached a phone
            // as blank bars.
            //
            // Black rather than `.label`, which turns white in dark mode:
            // white on systemGreen is about 2.3:1, under every contrast floor
            // there is. Black on either fill is over 9:1, and these two fills
            // stay bright in both appearances.
            configuration.baseForegroundColor = .black
            configuration.baseBackgroundColor = tint
        }

        let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in action() })
        // Centred for the coloured pair, which is one word on a full-width
        // bar, and leading for everything else — a multiple choice option is
        // a sentence, and centred sentences are harder to scan down.
        button.contentHorizontalAlignment = tint == nil ? .leading : .center
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        buttons.addArrangedSubview(button)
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
