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

    @State private var draft = ReceiptDraft()
    @State private var isScanning: Bool = false
    @State private var hasResult: Bool = false
    @State private var goToAdd = false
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
                
                if hasResult {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Preview")
                            .font(.headline)
                        
                        Text("Merchant: \(draft.merchant)")
                        Text("Amount: \(draft.amount ?? "-")")
                        Text("Date: \(draft.date?.formatted() ?? "-")")
                        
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
                    
                    Button {
                        goToAdd = true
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
        .navigationDestination(isPresented: $goToAdd) {
            // Let the user review and edit recognized values before saving a record.
            AddTransactionView(prefill: draft, onSave: onSave)
        }
    }

    // MARK: - Receipt Recognition

    /// Replaces the preview only after a selected image produces recognized text.
    @MainActor
    private func scanReceipt(from url: URL) async {
        guard !isScanning else {
            return
        }

        isScanning = true
        hasResult = false

        defer {
            isScanning = false
        }

        do {
            draft = try await ReceiptOCRService().creatDraft(from: url)
            hasResult = true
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
