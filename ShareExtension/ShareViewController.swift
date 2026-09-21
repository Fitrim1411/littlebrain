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
        let capture: PendingCapture
        do {
            guard let found = try await extractCapture() else {
                // No dead ends: say what happened and offer a way out.
                show(.inAppLanguage("Tidak ada teks yang bisa disimpan.\nBlok teksnya dulu, lalu bagikan lagi."), showClose: true)
                return
            }
            capture = found
        } catch is OCRService.Failure {
            show(.inAppLanguage("Tidak ada teks yang terbaca di gambar itu.\nCoba screenshot yang tulisannya lebih besar."), showClose: true)
            return
        } catch {
            AppLog.capture.error("Share extension failed: \(error.localizedDescription)")
            show(.inAppLanguage("Gagal membaca yang kamu bagikan.\nCoba lagi, ya."), showClose: true)
            return
        }

        // Checked, not assumed. `enqueue` reads the entry back, so a failure
        // here means the material genuinely is not in the queue — and the one
        // thing this sheet must never do is say it saved something it did
        // not (20).
        guard CaptureQueue.enqueue(capture) else {
            show(.inAppLanguage("Gagal menyimpan ke littlebrain.\nBuka apnya sekali, lalu bagikan lagi."), showClose: true)
            return
        }
        show(.inAppLanguage("Tersimpan di littlebrain"), showClose: false)

        // Count the confirmation from when the sheet is actually on screen,
        // otherwise it is spent on the presentation animation.
        await waitUntilVisible()
        try? await Task.sleep(for: .milliseconds(550))
        await dismissCard()
        extensionContext?.completeRequest(returningItems: nil)
    }

    /// Bounded: if `viewDidAppear` never arrives — the sheet is dismissed
    /// early, or the system never presents it — an unbounded loop would mean
    /// `completeRequest` is never called and the share sheet hangs until the
    /// user force-quits. Waiting is a nicety; finishing is not.
    private func waitUntilVisible() async {
        let deadline = ContinuousClock().now + .seconds(1)
        while !didAppear, ContinuousClock().now < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// Text wins over images: if both are offered, the selection the user
    /// made is always cleaner than OCR.
    private func extractCapture() async throws -> PendingCapture? {
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        var imageProviders: [NSItemProvider] = []

        for item in items {
            for provider in item.attachments ?? [] {
                if let capture = textCapture(await loadText(from: provider)) {
                    return capture
                }
                if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    imageProviders.append(provider)
                }
            }
            if let capture = textCapture(item.attributedContentText?.string) {
                return capture
            }
        }

        for provider in imageProviders {
            guard let data = await loadImageData(from: provider) else { continue }
            // Only the recognised text is kept; the image is never stored.
            let text = try await OCRService.text(from: data)
            return PendingCapture(rawText: clean(text), sourceType: .screenshot)
        }
        return nil
    }

    /// Emptiness is judged *after* trimming. Checking first let a selection
    /// of pure whitespace through: it saved a blank note and still told the
    /// user "Tersimpan".
    private func textCapture(_ text: String?) -> PendingCapture? {
        guard let text else { return nil }
        let cleaned = clean(text)
        guard !cleaned.isEmpty else { return nil }
        return PendingCapture(rawText: cleaned, sourceType: .text)
    }

    /// Screenshots go through the same cleaner: a captured article carries the
    /// same footer, and OCR reads it as faithfully as it reads the body.
    private func clean(_ text: String) -> String {
        CapturedText.withoutAttribution(text)
    }

    private func loadImageData(from provider: NSItemProvider) async -> Data? {
        do {
            let item = try await provider.loadItem(forTypeIdentifier: UTType.image.identifier)
            switch item {
            case let data as Data: return data
            case let url as URL: return try? Data(contentsOf: url)
            case let image as UIImage: return image.pngData()
            default: return nil
            }
        } catch {
            AppLog.capture.error("Share extension image load failed: \(error.localizedDescription)")
            return nil
        }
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

    /// Actually waits for the fade. The previous `await UIView.animate(...)`
    /// bound to the synchronous overload, so it returned immediately and
    /// `completeRequest` tore the sheet down mid-animation — the fade never
    /// showed.
    private func dismissCard() async {
        await withCheckedContinuation { continuation in
            UIView.animate(withDuration: 0.2) { [card] in
                card.alpha = 0
            } completion: { _ in
                continuation.resume()
            }
        }
    }

    /// A share extension is always presented as a sheet, so the closest thing
    /// to a HUD is a clear background with a small card in the middle.
    private func setUpLayout() {
        view.backgroundColor = .clear

        messageLabel.text = .inAppLanguage("Membaca…")
        messageLabel.numberOfLines = 0
        messageLabel.textAlignment = .center
        messageLabel.font = .preferredFont(forTextStyle: .callout)
        messageLabel.adjustsFontForContentSizeCategory = true

        closeButton.setTitle(.inAppLanguage("Tutup"), for: .normal)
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
