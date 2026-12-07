//
//  ReceiptScanView.swift
//  AutoLedger
//
//  Created by Akari on 2026-04-07.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Imports a receipt image, previews recognized text, and prefills a transaction.
struct ReceiptScanView: View {
    /// Forwarded to the prefilled form so Save can close the entire creation sheet.
    let onSave: () -> Void

    // MARK: - Scan State

    /// The current scan result. The preview is hidden while this is nil.
    @State private var draft: ReceiptDraft?
    @State private var isScanning = false
    @State private var isPresentingPrefilledForm = false
    @State private var isPresentingImporter = false
    @State private var isPresentingError = false
    @State private var errorMessage = ""

    // MARK: - Scan Layout

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // MARK: - Scan Button

                Button {
                    isPresentingImporter = true
                } label: {
                    Label("Choose Receipt Image", systemImage: "photo")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isScanning)

                if isScanning {
                    ProgressView("Scanning…")
                        .progressViewStyle(.circular)
                }

                // MARK: - Result Preview

                if let draft {
                    receiptPreview(draft)

                    Button {
                        isPresentingPrefilledForm = true
                    } label: {
                        Text("Use This Result")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    Button("Scan Again") {
                        isPresentingImporter = true
                    }
                    .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding()
        }
        .navigationTitle("Scan Receipt")
        .fileImporter(
            isPresented: $isPresentingImporter,
            allowedContentTypes: [.png, .jpeg]
        ) { Result in
            switch Result {
            case .success(let url):
                Task {
                    await scanReceipt(from: url)
                }
            case .failure(let error):
                errorMessage = error.localizedDescription
                isPresentingError = true
            }
        }
        .alert(
            "Unable to Read Receipt",
            isPresented: $isPresentingError
        ) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage) }
        .navigationDestination(isPresented: $isPresentingPrefilledForm) {
            if let draft {
                // Let the user review and edit recognized values before saving a record.
                AddTransactionView(prefill: draft, onSave: onSave)
            }
        }
    }

    /// Shows estimated fields alongside the recognized text so the user can compare them.
    private func receiptPreview(_ draft: ReceiptDraft) -> some View {
        let amountText = draft.amount.map { String(format: "%.2f", $0) } ?? "-"
        let dateText = draft.date?.formatted() ?? "-"

        return VStack(alignment: .leading, spacing: 8) {
            Text("Preview")
                .font(.headline)

            Text("Merchant: \(draft.merchant)")
            Text("Amount: \(amountText)")
            Text("Date: \(dateText)")

            Divider()

            Text("Raw Text")
                .font(.subheadline)

            Text(draft.rawText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.systemGray))
        .cornerRadius(12)
    }

    // MARK: - Receipt Recognition

    /// Clears the previous preview on a rescan and shows the new result on success.
    @MainActor
    private func scanReceipt(from url: URL) async {
        guard !isScanning else {
            return
        }

        isScanning = true
        draft = nil

        defer {
            isScanning = false
        }

        do {
            draft = try await ReceiptOCRService().createDraft(from: url)
        } catch {
            errorMessage = error.localizedDescription
            isPresentingError = true
        }
    }
}

#Preview {
    NavigationStack {
        ReceiptScanView(onSave: {})
    }
    .modelContainer(for: Transaction.self, inMemory: true)
}
