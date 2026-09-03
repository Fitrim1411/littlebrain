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
        try? await Task.sleep(for: .milliseconds(900))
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

    private func setUpLayout() {
        view.backgroundColor = .systemBackground

        messageLabel.text = "Menyimpan…"
        messageLabel.numberOfLines = 0
        messageLabel.textAlignment = .center
        messageLabel.font = .preferredFont(forTextStyle: .body)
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
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32),
            closeButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }
}
