import SwiftUI

struct DateJumpSheet: View {
    @Environment(\.dismiss) private var dismiss
    #if os(macOS)
    @ViewState private var pickedDate: Date
    #else
    @ViewState private var year: Int
    @ViewState private var month: Int
    @ViewState private var day: Int
    #endif

    let today: CalendarDay
    let onClose: (() -> Void)?
    let onSelect: (CalendarDay) -> Void

    init(initialDate: CalendarDay, today: CalendarDay, onClose: (() -> Void)? = nil, onSelect: @escaping (CalendarDay) -> Void) {
        #if os(macOS)
        _pickedDate = State(initialValue: initialDate.start(in: CalendarDay.gregorian()))
        #else
        _year = State(initialValue: initialDate.year)
        _month = State(initialValue: initialDate.month)
        _day = State(initialValue: initialDate.day)
        #endif
        self.today = today
        self.onClose = onClose
        self.onSelect = onSelect
    }

    var body: some View {
        Group {
            if onClose != nil {
                VStack(spacing: 20) {
                    Text("跳转日期").font(.headline)
                    fields
                    HStack {
                        Button("取消", action: close)
                        Spacer()
                        Button("今天") { finish(today) }
                        Button("跳转", action: confirm)
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(20)
            } else {
                NavigationStack {
                    VStack(spacing: 14) {
                        fields
                        Button("今天") { finish(today) }
                            .buttonStyle(.bordered)
                    }
                    .padding()
                    .navigationTitle("跳转日期")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消", action: close)
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("跳转", action: confirm)
                        }
                    }
                }
                #if os(macOS)
                .frame(width: 420, height: 165)
                #else
                .presentationDetents([.medium])
                #endif
            }
        }
        #if os(iOS)
        .onChange(of: lastDay) { day = min(day, lastDay) }
        #endif
    }

    private var fields: some View {
        #if os(macOS)
        DatePicker("日期", selection: $pickedDate, in: dateRange, displayedComponents: .date)
            .environment(\.calendar, CalendarDay.gregorian())
            .datePickerStyle(.field)
            .labelsHidden()
            .controlSize(.large)
        #else
        HStack(spacing: 3) {
            field("年", values: CalendarDay.supportedYears, value: $year)
            field("月", values: 1...12, value: $month)
            field("日", values: 1...lastDay, value: $day)
        }
        #endif
    }

    private func confirm() {
        #if os(macOS)
        finish(CalendarDay(pickedDate))
        #else
        if let date = CalendarDay(year, month, min(day, lastDay)) { finish(date) }
        #endif
    }

    #if os(macOS)
    private var dateRange: ClosedRange<Date> {
        let calendar = CalendarDay.gregorian()
        let first = CalendarDay(CalendarDay.supportedYears.lowerBound, 1, 1)!
        let last = CalendarDay(CalendarDay.supportedYears.upperBound, 12, 31)!
        return first.start(in: calendar)...last.start(in: calendar)
    }
    #else
    private var lastDay: Int { CalendarDay.daysInMonth(year: year, month: month) }

    private func field(_ suffix: String, values: ClosedRange<Int>, value: Binding<Int>) -> some View {
        Picker(suffix, selection: value) {
            ForEach(values, id: \.self) { value in
                Text(String(value) + suffix).tag(value)
            }
        }
        .labelsHidden()
        .pickerStyle(.wheel)
        .frame(maxWidth: .infinity)
        .clipped()
    }
    #endif

    private func finish(_ date: CalendarDay) {
        onSelect(date)
        close()
    }

    private func close() {
        if let onClose { onClose() }
        else { dismiss() }
    }
}
