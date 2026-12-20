// Pointage/Views/PlanningView.swift
// Semaine type, 14 prochains jours (modifiables), congés et validation de la semaine.

import SwiftUI

struct PlanningView: View {
    @EnvironmentObject private var store: PlanningStore
    @State private var editing: EditTarget?
    @State private var showLeave = false

    /// Lundi → dimanche (valeurs de Calendar.weekday).
    private let weekOrder = [2, 3, 4, 5, 6, 7, 1]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if store.isWeekValidated {
                        Label("Semaine du \(Fmt.shortDate(dayKey: store.currentWeekKey)) validée", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button {
                            store.validateWeek()
                        } label: {
                            Label("Valider la semaine du \(Fmt.shortDate(dayKey: store.currentWeekKey))", systemImage: "checkmark.circle")
                        }
                    }
                } footer: {
                    Text("Un rappel te le propose chaque dimanche à 19 h.")
                }

                Section("Prochains jours") {
                    ForEach(upcoming, id: \.dayKey) { day in
                        Button {
                            editing = EditTarget(dayKey: day.dayKey, date: day.date, plan: day.plan,
                                                 hasOverride: day.isOverride)
                        } label: {
                            UpcomingRow(day: day)
                        }
                        .foregroundStyle(.primary)
                    }
                    Button {
                        showLeave = true
                    } label: {
                        Label("Poser des congés…", systemImage: "airplane")
                    }
                }

                Section {
                    ForEach(weekOrder, id: \.self) { weekday in
                        TemplateDayRow(weekday: weekday, plan: templateBinding(weekday))
                    }
                } header: {
                    Text("Semaine type")
                } footer: {
                    Text("Recopiée automatiquement chaque semaine. Les jours fériés sont déduits tout seuls.")
                }
            }
            .navigationTitle("Planning")
            .sheet(item: $editing) { target in
                DayOverrideSheet(target: target)
            }
            .sheet(isPresented: $showLeave) {
                LeaveSheet()
            }
        }
    }

    private var upcoming: [ResolvedDay] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<14).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
            .map { store.resolve($0) }
    }

    private func templateBinding(_ weekday: Int) -> Binding<DayPlan> {
        Binding(
            get: { store.planning.template.plan(forWeekday: weekday) },
            set: { store.planning.template.days[weekday - 1] = $0 }
        )
    }
}

// MARK: - Lignes

private struct UpcomingRow: View {
    let day: ResolvedDay

    var body: some View {
        HStack {
            Text(Fmt.shortDate(day.date))
                .frame(width: 110, alignment: .leading)
            if day.plan.works {
                Text("\(Fmt.hm(minutes: day.plan.startMinutes)) – \(Fmt.hm(minutes: day.plan.endMinutes))")
                    .monospacedDigit()
            } else {
                Text(day.reason ?? "Repos")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if day.isOverride {
                Image(systemName: "pencil.circle.fill").foregroundStyle(.orange)
            }
        }
    }
}

private struct TemplateDayRow: View {
    let weekday: Int
    @Binding var plan: DayPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(Fmt.weekdayName(weekday), isOn: $plan.works)
            if plan.works {
                HStack {
                    DatePicker("Début", selection: minutes(\.startMinutes), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    Text("à")
                    DatePicker("Fin", selection: minutes(\.endMinutes), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    Spacer()
                }
            }
        }
    }

    private func minutes(_ keyPath: WritableKeyPath<DayPlan, Int>) -> Binding<Date> {
        Binding(
            get: { Fmt.date(fromMinutes: plan[keyPath: keyPath]) },
            set: { plan[keyPath: keyPath] = Fmt.minutes(from: $0) }
        )
    }
}

// MARK: - Modifier un jour

struct EditTarget: Identifiable {
    let dayKey: String
    let date: Date
    let plan: DayPlan
    let hasOverride: Bool
    var id: String { dayKey }
}

private struct DayOverrideSheet: View {
    @EnvironmentObject private var store: PlanningStore
    @Environment(\.dismiss) private var dismiss
    let target: EditTarget
    @State private var plan: DayPlan

    init(target: EditTarget) {
        self.target = target
        _plan = State(initialValue: target.plan)
    }

    var body: some View {
        NavigationStack {
            Form {
                Toggle("Je travaille ce jour-là", isOn: $plan.works)
                if plan.works {
                    DatePicker("Début", selection: minutes(\.startMinutes), displayedComponents: .hourAndMinute)
                    DatePicker("Fin", selection: minutes(\.endMinutes), displayedComponents: .hourAndMinute)
                } else {
                    TextField("Motif (Congé, RTT, maladie…)", text: Binding(
                        get: { plan.note ?? "" },
                        set: { plan.note = $0.isEmpty ? nil : $0 }
                    ))
                }
                if target.hasOverride {
                    Button("Revenir à la semaine type", role: .destructive) {
                        store.clearOverride(target.dayKey)
                        dismiss()
                    }
                }
            }
            .navigationTitle(Fmt.longDate(target.date))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        var result = plan
                        if result.works {
                            result.note = nil
                        } else if result.note == nil {
                            result.note = "Congé"
                        }
                        store.setOverride(target.dayKey, plan: result)
                        dismiss()
                    }
                }
            }
        }
    }

    private func minutes(_ keyPath: WritableKeyPath<DayPlan, Int>) -> Binding<Date> {
        Binding(
            get: { Fmt.date(fromMinutes: plan[keyPath: keyPath]) },
            set: { plan[keyPath: keyPath] = Fmt.minutes(from: $0) }
        )
    }
}

// MARK: - Congés

private struct LeaveSheet: View {
    @EnvironmentObject private var store: PlanningStore
    @Environment(\.dismiss) private var dismiss
    @State private var from = Date()
    @State private var to = Date()
    @State private var note = "Congé"

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Du", selection: $from, displayedComponents: .date)
                DatePicker("Au", selection: $to, in: from..., displayedComponents: .date)
                TextField("Motif", text: $note)
            }
            .environment(\.locale, Fmt.fr)
            .navigationTitle("Poser des congés")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        store.addLeave(from: from, to: to, note: note)
                        dismiss()
                    }
                }
            }
        }
    }
}
