//
//  ReceiptOCRService.swift
//  AutoLedger
//
//  Created by Akari on 2026-05-11.
//

import Foundation
import Vision

/// Recognizes receipt text with Vision and creates a draft using basic parsing.
/// Merchant and amount detection are estimates; date detection is not implemented yet.
struct ReceiptOCRService {
    // MARK: - Text Recognition

    /// Runs Vision's synchronous text recognition on a background queue.
    private func recognizeText(from url: URL) async throws -> [String] {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                // Keep access to the imported file open until Vision finishes reading it.
                let hasAccess = url.startAccessingSecurityScopedResource()

                defer {
                    if hasAccess {
                        url.stopAccessingSecurityScopedResource()
                    }
                }

                do {
                    let request = VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate
                    request.usesLanguageCorrection = true

                    let handler = VNImageRequestHandler(url: url, options: [:])

                    try handler.perform([request])

                    let lines = (request.results ?? []).compactMap {
                        $0.topCandidates(1).first?.string
                    }
                    continuation.resume(returning: lines)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - Draft Creation

    /// Uses the first non-blank line as the merchant and keeps the original lines for review.
    func createDraft(from url: URL) async throws -> ReceiptDraft {
        let lines = try await recognizeText(from: url)

        guard let merchant = lines.first(where: {
            line in !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) else {
            throw ReceiptOCRError.noTextFound
        }

        let rawText = lines.joined(separator: "\n")

        return ReceiptDraft(
            merchant: merchant,
            amount: detectAmount(from: lines),
            currencyCode: CurrencySettings.currencyCode,
            rawText: rawText,
            recognizedLines: lines
        )
    }

    // MARK: - Basic Parsing Helpers

    /// Uses the largest number with two decimal places as an estimate of the total.
    /// Cash tendered can exceed the actual total.
    private func detectAmount(from lines: [String]) -> Double? {
        let text = lines.joined(separator: " ")
        let pattern = #"\d+\.\d{2}"#

        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }

        let textRange = NSRange(text.startIndex ..< text.endIndex, in: text)
        let matches = regex.matches(in: text, range: textRange)

        let amounts = matches.compactMap { match -> Double? in
            guard let matchRange = Range(match.range, in: text) else {
                return nil
            }

            return Double(text[matchRange])
        }

        return amounts.max()
    }
}

// MARK: - Errors

/// User-facing errors for receipt recognition.
enum ReceiptOCRError: LocalizedError {
    case noTextFound

    var errorDescription: String? {
        switch self {
        case .noTextFound:
            return "No text was found. Choose a clearer receipt image and try again"
        }
    }
}
