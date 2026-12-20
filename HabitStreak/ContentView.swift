import SwiftUI
import HabitKit

struct ContentView: View {
    let store: HabitStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingAdd = false

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Today")
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showingAdd = true
                        } label: {
                            Label("Add habit", systemImage: "plus")
                        }
                    }
                }
                .sheet(isPresented: $showingAdd) {
                    AddHabitView(store: store)
                }
                .alert("Something went wrong", isPresented: errorShown) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(store.lastError ?? "")
                }
        }
        // Reload whenever the app comes to the front: the day may have changed, or another
        // device may have changed the habits.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                Task { await store.load() }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch store.state {
        case .failed(let message):
            ContentUnavailableView {
                Label("Can't load habits", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") {
                    Task { await store.retry() }
                }
                .buttonStyle(.borderedProminent)
            }
        case .idle:
            ProgressView()
        case .loading where store.habits.isEmpty:
            // A reload with habits on screen keeps the list; only the first load shows a spinner.
            ProgressView()
        case .loaded where store.habits.isEmpty:
            ContentUnavailableView {
                Label("No habits yet", systemImage: "flame")
            } description: {
                Text("Add a habit and tick it off each day to build a streak.")
            } actions: {
                Button("Add a habit") { showingAdd = true }
                    .buttonStyle(.borderedProminent)
            }
        default:
            habitList
        }
    }

    private var habitList: some View {
        List {
            Section {
                ForEach(store.habits) { habit in
                    HabitRow(habit: habit) {
                        Task { await store.toggle(habit) }
                    }
                }
                .onDelete { offsets in
                    let habits = offsets.map { store.habits[$0] }
                    for habit in habits {
                        Task { await store.delete(habit) }
                    }
                }
            } header: {
                Text("\(store.doneTodayCount) of \(store.habits.count) done today")
            }
        }
        .refreshable { await store.load() }
    }

    /// Shows the alert while `store.lastError` is set; dismissing it clears the error.
    private var errorShown: Binding<Bool> {
        Binding(
            get: { store.lastError != nil },
            set: { if !$0 { store.lastError = nil } }
        )
    }
}

struct HabitRow: View {
    let habit: Habit
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(habit.emoji)
                .font(.largeTitle)

            VStack(alignment: .leading, spacing: 4) {
                Text(habit.name)
                    .font(.headline)
                Text(streakText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                WeekDots(days: habit.lastSevenDays)
            }
            // Take all the width between the emoji and the check, so names and the streak
            // line don't wrap early.
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: toggle) {
                Image(systemName: habit.doneToday ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 34))
                    .foregroundStyle(habit.doneToday ? Color.green : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(habit.doneToday ? "Mark \(habit.name) not done" : "Mark \(habit.name) done")
            .sensoryFeedback(.success, trigger: habit.doneToday) { _, isDone in isDone }
        }
        .padding(.vertical, 4)
        .animation(.snappy, value: habit.doneToday)
    }

    private var streakText: String {
        let streak = habit.currentStreak
        return streak == 0
            ? "No streak yet"
            : "🔥 \(streak) day\(streak == 1 ? "" : "s") · best \(habit.bestStreak)"
    }
}

/// The last seven days from the server, oldest on the left, today on the right.
struct WeekDots: View {
    let days: [DayStatus]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(days.enumerated()), id: \.element.date) { index, day in
                VStack(spacing: 2) {
                    Circle()
                        .fill(day.done ? Color.green : Color.secondary.opacity(0.25))
                        .frame(width: 12, height: 12)
                    Text(weekdayLetter(day.date))
                        .font(.system(size: 9))
                        .foregroundStyle(index == days.count - 1 ? .primary : .secondary)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(days.filter(\.done).count) of the last 7 days done")
    }

    private func weekdayLetter(_ day: String) -> String {
        DayFormat.date(from: day, calendar: .current)?.formatted(.dateTime.weekday(.narrow)) ?? ""
    }
}
