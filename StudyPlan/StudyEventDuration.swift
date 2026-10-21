import SwiftUI

struct ReferenceEventDuration: View {
    @Binding var minutes: Int
    let maximum: Int
    let title: String
    @State private var wheels = false
    @State private var typed = ""
    @FocusState private var focused: Bool
    private func setMinutes(_ value: Int) { minutes = min(maximum, max(0, value)) }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(title).font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                Spacer()
                Button(wheels ? "Type minutes" : "Hours & minutes") { focused = false; wheels.toggle() }
                    .buttonStyle(ReferenceSecondaryButtonStyle())
            }
            if wheels {
                HStack(spacing: 0) {
                    Picker("Hours", selection: Binding(get: { minutes / 60 }, set: { setMinutes($0 * 60 + minutes % 60) })) {
                        ForEach(0...(maximum / 60), id: \.self) { Text("\($0) h").tag($0) }
                    }.frame(maxWidth: .infinity).clipped()
                    Picker("Minutes", selection: Binding(get: { minutes % 60 }, set: { setMinutes(minutes / 60 * 60 + $0) })) {
                        ForEach(0...min(59, maximum - minutes / 60 * 60), id: \.self) { Text("\($0) min").tag($0) }
                    }.frame(maxWidth: .infinity).clipped()
                }.pickerStyle(.wheel).frame(height: 120)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    TextField("0", text: $typed).keyboardType(.numberPad).focused($focused)
                        .font(.system(.largeTitle, design: .rounded, weight: .medium)).monospacedDigit()
                        .accessibilityLabel(title + " in minutes")
                        .onChange(of: typed) { _, value in
                            let clean = String(value.filter { "0123456789".contains($0) }.prefix(6))
                            if clean != value { typed = clean }
                            setMinutes(Int(clean) ?? 0)
                            if let value = Int(clean), value > maximum { typed = String(maximum) }
                        }
                    Text("min").font(.subheadline).foregroundStyle(ReferenceStyle.muted)
                    if focused {
                        Button { focused = false } label: {
                            Image(systemName: "checkmark").font(.caption.weight(.semibold)).foregroundStyle(.black)
                                .frame(width: 34, height: 34).background(ReferenceStyle.orange, in: Circle()).frame(minHeight: 44)
                        }.buttonStyle(.plain).accessibilityLabel("Done editing minutes")
                    }
                }
            }
            HStack {
                Text(minutesLabel(minutes)).font(.caption).foregroundStyle(ReferenceStyle.muted)
                Spacer()
                Text("Max \(minutesLabel(maximum))").font(.caption2).foregroundStyle(ReferenceStyle.muted)
            }
        }.padding(18).background(ReferenceStyle.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 18))
            .onAppear { typed = String(minutes) }
            .onChange(of: minutes) { _, value in if !focused { typed = String(value) } }
    }
}
