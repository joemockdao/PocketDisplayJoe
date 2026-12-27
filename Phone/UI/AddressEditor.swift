import SwiftUI

/// Indirizzo scritto a mano (IP o nome Tailscale), per quando quelli ricevuti dal Mac non bastano.
struct AddressEditor: View {
    let mac: PairedMac
    let save: (String) -> Void
    @State private var text: String
    @Environment(\.dismiss) private var dismiss

    init(mac: PairedMac, save: @escaping (String) -> Void) {
        self.mac = mac
        self.save = save
        _text = State(initialValue: mac.customAddress ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $text) { Text(verbatim: mac.addresses.first ?? "100.x.y.z") }
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityLabel("address.title")
                        .accessibilityIdentifier("address-field")
                } footer: { Text("address.note") }
            }
            .navigationTitle("address.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("action.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("action.save") { save(text); dismiss() } }
            }
        }
        .presentationDetents([.medium])
        .preferredColorScheme(.dark)
    }
}
