//
//  ShareViewController.swift
//  ShareExtension
//

import UIKit
import UniformTypeIdentifiers
import OSLog

/// Writes shared text to the App Group queue and gets out of the way.
/// Never opens SwiftData — extensions are killed mid-write (15D.1).
final class ShareViewController: UIViewController {
    private let messageLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private let card = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterial))

    private var didAppear = false

    override func viewDidLoad() {
        super.viewDidLoad()
        setUpLayout()
        Task { await handleShare() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        didAppear = true
    }

    private func handleShare() async {
        guard let text = await sharedText(), !text.isEmpty else {
            // No dead ends: say what happened and offer a way out.
            show("Tidak ada teks yang bisa disimpan.\nBlok teksnya dulu, lalu bagikan lagi.", showClose: true)
            return
        }

        CaptureQueue.enqueue(PendingCapture(rawText: text, sourceType: .text))
        AppLog.capture.notice("Share extension captured text, length \(text.count)")
        show("Tersimpan di me.boost", showClose: false)

        // Count the confirmation from when the sheet is actually on screen,
        // otherwise it is spent on the presentation animation.
        await waitUntilVisible()
        try? await Task.sleep(for: .milliseconds(550))
        await dismissCard()
        extensionContext?.completeRequest(returningItems: nil)
    }

    private func waitUntilVisible() async {
        while !didAppear {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private func sharedText() async -> String? {
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        for item in items {
            for provider in item.attachments ?? [] {
                if let text = await loadText(from: provider) {
                    return text.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            if let text = item.attributedContentText?.string, !text.isEmpty {
                return text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    private func loadText(from provider: NSItemProvider) async -> String? {
        let type = UTType.plainText.identifier
        guard provider.hasItemConformingToTypeIdentifier(type) else { return nil }
        do {
            let item = try await provider.loadItem(forTypeIdentifier: type)
            switch item {
            case let text as String: return text
            case let data as Data: return String(data: data, encoding: .utf8)
            case let attributed as NSAttributedString: return attributed.string
            default: return nil
            }
        } catch {
            AppLog.capture.error("Share extension load failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func show(_ message: String, showClose: Bool) {
        messageLabel.text = message
        closeButton.isHidden = !showClose
    }

    private func dismissCard() async {
        await UIView.animate(withDuration: 0.2) { [card] in
            card.alpha = 0
        }
    }

    /// A share extension is always presented as a sheet, so the closest thing
    /// to a HUD is a clear background with a small card in the middle.
    private func setUpLayout() {
        view.backgroundColor = .clear

        messageLabel.text = "Menyimpan…"
        messageLabel.numberOfLines = 0
        messageLabel.textAlignment = .center
        messageLabel.font = .preferredFont(forTextStyle: .callout)
        messageLabel.adjustsFontForContentSizeCategory = true

        closeButton.setTitle("Tutup", for: .normal)
        closeButton.isHidden = true
        closeButton.addAction(
            UIAction { [weak self] _ in
                self?.extensionContext?.completeRequest(returningItems: nil)
            },
            for: .touchUpInside
        )

        let stack = UIStackView(arrangedSubviews: [messageLabel, closeButton])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        card.translatesAutoresizingMaskIntoConstraints = false
        card.layer.cornerRadius = 20
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        card.contentView.addSubview(stack)
        view.addSubview(card)

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.7),
            stack.topAnchor.constraint(equalTo: card.contentView.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: card.contentView.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: card.contentView.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: card.contentView.trailingAnchor, constant: -24),
            closeButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }
}
