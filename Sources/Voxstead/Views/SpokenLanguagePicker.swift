import Speech
import SwiftUI

struct SpokenLanguagePicker: View {
    @Binding var selection: String
    var allowsSameAsMicrophone = false
    @State private var supported: [String] = []

    var body: some View {
        Picker("Spoken language", selection: $selection) {
            if allowsSameAsMicrophone { Text("Same as microphone").tag("") }
            ForEach(Array(Set(supported + [selection])).filter { !$0.isEmpty }.sorted(), id: \.self) { code in
                Text(Self.name(for: code)).tag(code)
            }
        }
        .task { supported = await SpeechTranscriber.supportedLocales.map { $0.identifier(.bcp47) } }
    }

    static func name(for identifier: String) -> String {
        Locale(identifier: "en").localizedString(forIdentifier: identifier) ?? identifier
    }
}
