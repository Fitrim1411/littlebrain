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

        // TEMPORARY, diagnostic: a visible colour answers the one question
        // logs cannot reach on device — does this view controller ever load?
        // Removed once the banner is confirmed working.
        view.backgroundColor = .systemIndigo
        progressLabel.textColor = .white
        questionLabel.textColor = .white
        feedbackLabel.textColor = .white
        progressLabel.font = .preferredFont(forTextStyle: .caption1)
        progressLabel.textColor = .secondaryLabel

        questionLabel.font = .preferredFont(forTextStyle: .headline)
        questionLabel.numberOfLines = 0
        questionLabel.text = "me.boost siap"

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
                ? "Tidak ada kartu di notifikasi ini. Buka me.boost untuk review."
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
        addButton("Lupa") { [weak self] in self?.answer(card, .forgot) }
        addButton("Ingat") { [weak self] in self?.answer(card, .remembered) }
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
    private func addButton(_ title: String, action: @escaping () -> Void) {
        var configuration = UIButton.Configuration.bordered()
        configuration.title = title
        configuration.titleLineBreakMode = .byWordWrapping
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)

        let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in action() })
        button.contentHorizontalAlignment = .leading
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
