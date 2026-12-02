import SwiftUI
import SquadKit

/// The ten-second picker: tap the mornings, afternoons and nights you're free.
struct TimePickerView: View {
    @EnvironmentObject private var store: SquadStore
    @Environment(\.dismiss) private var dismiss
    let requestID: String

    @State private var answeringFor: String = ""
    @State private var picked: Set<SlotKey> = []
    @State private var calendarNote: String?
    @State private var loadingCalendar = false
    private let calendar = CalendarService()

    private var forMe: Bool { answeringFor == store.meID }

    var body: some View {
        NavigationStack {
            if let r = store.request(requestID) {
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("\(r.title) · \(store.name(r.organizerID)) asked about \(store.shortDay(r.firstDay ?? "")) – \(store.shortDay(r.lastDay ?? ""))")
                                .font(.subheadline).foregroundStyle(.secondary)

                            if let partner = store.partner {
                                Picker("Answering for", selection: $answeringFor) {
                                    Text("For me").tag(store.meID)
                                    Text("For \(partner.name) (partner)").tag(partner.id)
                                }
                                .pickerStyle(.segmented)
                                .onChange(of: answeringFor) { _ in load(r) }
                            }

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(QuickFill.allCases.filter { $0.applies(to: r) }, id: \.self) { fill in
                                        Button(fill.label) { picked = fill.slots(for: r, using: store.days) }
                                            .buttonStyle(ChipStyle(isOn: false))
                                    }
                                    if forMe {
                                        Button {
                                            Task { await fillFromCalendar(r) }
                                        } label: {
                                            Label("From my calendar", systemImage: "calendar")
                                        }
                                        .buttonStyle(ChipStyle(isOn: false))
                                        .disabled(loadingCalendar)
                                    }
                                }
                            }

                            Text(calendarNote ?? "Tap when you're free. Tap a date to flip the whole day." + (forMe ? " Calendar suggestions stay on your phone." : ""))
                                .font(.footnote).foregroundStyle(.secondary)

                            ForEach(r.days(using: store.days), id: \.self) { day in
                                dayRow(day, request: r)
                            }
                        }
                        .padding()
                    }
                    Button(picked.isEmpty ? "I can't make any of these" : "Send \(picked.count) time\(picked.count == 1 ? "" : "s")") {
                        store.update(requestID) { $0.setTimes(picked, for: answeringFor, using: store.days) }
                        dismiss()
                    }
                    .buttonStyle(BigButtonStyle(tint: Theme.blue))
                    .padding()
                    .background(.bar)
                }
                .navigationTitle(forMe ? "Your times" : "\(store.member(answeringFor)?.name ?? "Partner")'s times")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
                .onAppear {
                    if answeringFor.isEmpty { answeringFor = store.meID }
                    load(r)
                }
            }
        }
    }

    private func dayRow(_ day: String, request r: HangoutRequest) -> some View {
        HStack(spacing: 8) {
            Button {
                let slots = r.parts.map { SlotKey(day: day, part: $0) }
                if slots.allSatisfy(picked.contains) {
                    slots.forEach { picked.remove($0) }
                } else {
                    slots.forEach { picked.insert($0) }
                }
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(store.days.date(forDay: day)?.formatted(.dateTime.weekday(.abbreviated)) ?? "")
                        .font(.caption)
                        .foregroundStyle(store.days.isWeekend(day) ? Theme.accent : .secondary)
                    Text(store.shortDay(day)).font(.subheadline.weight(.semibold))
                }
                .frame(width: 64, alignment: .leading)
            }
            .buttonStyle(.plain)

            ForEach(r.parts) { part in
                let slot = SlotKey(day: day, part: part)
                if r.parts.contains(part) {
                    let isOn = picked.contains(slot)
                    Button {
                        if isOn { picked.remove(slot) } else { picked.insert(slot) }
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: Theme.icon(for: part))
                            Text(part.label).font(.caption2.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                        .background(isOn ? Theme.blue : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(store.dayLabel(day)) \(part.label)")
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                } else {
                    Color.clear.frame(maxWidth: .infinity, minHeight: 52)
                }
            }
        }
    }

    private func load(_ r: HangoutRequest) {
        picked = r.times[answeringFor] ?? []
        calendarNote = nil
    }

    private func fillFromCalendar(_ r: HangoutRequest) async {
        loadingCalendar = true
        defer { loadingCalendar = false }
        do {
            let free = try await calendar.freeSlots(for: r, days: store.days)
            picked = free
            calendarNote = "Filled \(free.count) free time\(free.count == 1 ? "" : "s") from your calendar. Only your picks are shared."
        } catch {
            calendarNote = error.localizedDescription
        }
    }
}
