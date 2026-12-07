//
//  ReceiptOCRService.swift
//  AutoLedger
//
//  Created by Akari on 2026-05-11.
//

import Foundation
import Vision

// #if os(iOS)
// import UIKit
//
// typealias PlatformImage = UIImage
// #elseif os(macOS)
// import AppKit
//
// typealias PlatformImage = NSImage
// #endif

/// Recognizes receipt text with Vision and creates a draft using basic parsing.
/// Merchant and amount detection are estimates; date detection is not implemented yet.
struct ReceiptOCRService {
    // MARK: - Image Sources

    private enum ImageSource:
        Sendable {
        case file(URL)
        case data(Data)
    }
    
    // MARK: - Public API

    /// Recognizes receipt text from a selected image URL without blocking UI.
    func recognizeText(from url: URL) async throws -> [String] {
        try await withCheckedThrowingContinuation { Continuation in
            DispatchQueue.global(qos: .userInitiated).async {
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
                    Continuation.resume(returning: lines)
                } catch {
                    Continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Creates a draft with estimated fields and retains the raw recognized text.
    func creatDraft(from url: URL) async throws -> ReceiptDraft {
        let lines = try await recognizeText(from: url)

        guard lines.contains(where: {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) else {
            throw ReceiptOCRError.noTextFound
        }

        let rawText = lines.joined(separator: "\n")

        return ReceiptDraft(
            merchant: detectMerchant(from: lines),
            amount: detectAmount(from: lines),
            date: detectDate(from: lines),
            tax: nil,
            currencyCode: CurrencySettings.currencyCode,
            rawText: rawText,
            recognizedLines: lines
        )
    }

    // MARK: - Basic Parsing Helpers

    /// Estimates the merchant from the first non-empty recognized line.
    private func detectMerchant(from lines: [String]) -> String {
        lines.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? ""
    }

    /// Estimates the amount from the largest decimal match in the recognized text.
    /// This heuristic does not distinguish totals from other receipt amounts.
    private func detectAmount(from lines: [String]) -> Double? {
        let text = lines.joined(separator: " ")
        let pattern = #"\d+\.\d{2}"#

        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }

        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        let matches = regex.matches(in: text, range: range)
        let amounts = matches.compactMap { matches -> Double? in
            guard let range = Range(matches.range, in: text) else {
                return nil
            }
            return Double(text[range])
        }
        return amounts.max()
    }

    /// Date parsing is a placeholder and currently returns nil.
    private func detectDate(from lines: [String]) -> Date? {
        nil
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

//// MARK: - Platform Image Helpers
//
// private extension PlatformImage {
//    /// Provides the CGImage representation required by Vision on each platform.
//    var cgImageForOCR: CGImage? {
// #if os(iOS)
//        return cgImage
// #elseif os(macOS)
//        var rect = CGRect(origin: .zero, size: size)
//        return cgImage(forProposedRect: &rect, context: nil, hints: nil)
// #endif
//    }
// }
