import SwiftUI

struct AgendaView: View {
    let date: CalendarDay
    let palette: CalendarPalette
    let calendar: SystemCalendar
    let holidaySchedules: MainlandHolidays.DownloadedSchedules
    let festivalPreferences: FestivalPreferences
    var compact = false

    private static let maxVisibleEvents = 5
    private static let compactRowHeight: CGFloat = 44
    static let compactVerticalPadding: CGFloat = 12

    private var gregorianTitle: String { "\(date.month)月\(date.day)日 · \(date.weekdayName)" }

    var body: some View {
        let info = DayInformation(date, holidaySchedules: holidaySchedules, festivalPreferences: festivalPreferences)
        #if os(macOS)
        macAgenda(for: info)
        #else
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                gregorianHeading
                Spacer(minLength: 6)
                if let mark = info.holiday {
                    Text(mark.detail)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                }
            }
            Text(detail(for: info))
                .font(.subheadline)
                .foregroundStyle(palette.secondary)
            agendaHeading
                .padding(.top, 4)
            agenda
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(palette.panel)
        #endif
    }

    private var gregorianHeading: some View {
        Text(gregorianTitle)
            .font(.system(size: compact ? 17 : 19, weight: .semibold))
            .foregroundStyle(palette.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private var agendaHeading: some View {
        Text("当日日程")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(palette.ink)
            .accessibilityAddTraits(.isHeader)
    }

    #if os(macOS)
    private func macAgenda(for info: DayInformation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            dateHeading(for: info)
            agendaHeading
            if compact {
                compactAgenda
            } else {
                ScrollView(.vertical) { agenda }
                    .scrollIndicators(.automatic)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, compact ? Self.compactVerticalPadding : 16)
    }

    private func dateHeading(for info: DayInformation) -> some View {
        var labels = info.detailLabels
        if let mark = info.holiday {
            if case .rest(let name) = mark { labels.removeAll { $0 == name } }
            labels.insert(mark.detail, at: 0)
        }
        let extra = labels.joined(separator: " · ")
        let dateAndLunar = HStack(alignment: .firstTextBaseline, spacing: 8) {
            gregorianHeading
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .layoutPriority(1)
            Text(info.lunar.detail)
                .font(.caption)
                .foregroundStyle(palette.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .layoutPriority(1)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                dateAndLunar.fixedSize(horizontal: true, vertical: false)
                if !extra.isEmpty {
                    Text(extra)
                        .font(.caption)
                        .foregroundStyle(palette.secondary)
                        .fixedSize()
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                dateAndLunar
                if !extra.isEmpty {
                    Text(extra)
                        .font(.caption)
                        .foregroundStyle(palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help([gregorianTitle, detail(for: info), info.holiday?.detail].compactMap { $0 }.joined(separator: " · "))
        .accessibilityElement(children: .combine)
    }

    private var compactAgenda: some View {
        let events = calendar.events(on: date)
        return VStack(alignment: .leading, spacing: 8) {
            permissionControls
            if events.count > Self.maxVisibleEvents {
                ScrollView(.vertical) { eventRows(events) }
                    .scrollIndicators(.automatic)
                    .frame(height: Self.compactRowHeight * CGFloat(Self.maxVisibleEvents) + CGFloat(Self.maxVisibleEvents - 1))
            } else if !events.isEmpty {
                eventRows(events)
            } else {
                emptyState
            }
        }
    }
    #endif

    private var agenda: some View {
        let events = calendar.events(on: date)
        return VStack(alignment: .leading, spacing: 8) {
            permissionControls
            if !events.isEmpty { eventRows(events) }
            else { emptyState }
        }
    }

    @ViewBuilder private var permissionControls: some View {
        if calendar.access == .requestable {
            Button("连接系统日历") {
                Task { await calendar.requestAccess(showing: date) }
            }
            .buttonStyle(.bordered)
            .disabled(calendar.isRequesting)
        } else if calendar.access == .restricted {
            Text("请在系统设置中允许木历访问日历。")
                .font(.subheadline)
                .foregroundStyle(palette.secondary)
        }

        if calendar.reminderAccess == .requestable {
            Button("连接系统提醒事项") {
                Task { await calendar.requestReminderAccess(showing: date) }
            }
            .buttonStyle(.bordered)
            .disabled(calendar.isRequestingReminders)
        } else if calendar.reminderAccess == .restricted {
            Text("请在系统设置中允许木历访问提醒事项。")
                .font(.subheadline)
                .foregroundStyle(palette.secondary)
        }
    }

    @ViewBuilder private var emptyState: some View {
        if calendar.isLoadingReminders {
            Text("正在读取提醒事项…")
                .font(.subheadline)
                .foregroundStyle(palette.secondary)
        } else if calendar.access != .requestable, calendar.reminderAccess != .requestable,
                  calendar.access == .available || calendar.reminderAccess == .available {
            Text("当天没有日程")
                .font(.subheadline)
                .foregroundStyle(palette.secondary)
        }
    }

    private func eventRows(_ events: [AgendaEvent]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(events) { event in
                eventRow(event)
                if event.id != events.last?.id {
                    Rectangle().fill(palette.divider).frame(height: 1)
                }
            }
        }
    }

    private func detail(for info: DayInformation) -> String {
        ([info.lunar.detail] + info.detailLabels).joined(separator: " · ")
    }

    private func eventRow(_ event: AgendaEvent) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Group {
                if event.isReminder {
                    Image(systemName: event.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 10))
                        .foregroundStyle(event.color.color)
                } else {
                    Circle().fill(event.color.color).frame(width: 6, height: 6)
                }
            }
            .frame(width: 10)
            .accessibilityHidden(true)
            Text(event.timeLabel(on: date))
                .font(.caption.monospacedDigit())
                .foregroundStyle(palette.secondary)
                .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.subheadline)
                    .strikethrough(event.isCompleted)
                    .foregroundStyle(event.isCompleted ? palette.secondary : palette.ink)
                    .lineLimit(compact ? 1 : nil)
                Text(event.isReminder ? "提醒事项 · \(event.calendarTitle)" : event.calendarTitle)
                    .font(.caption)
                    .foregroundStyle(palette.secondary)
                    .lineLimit(compact ? 1 : nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, compact ? 0 : 7)
        .frame(height: compact ? Self.compactRowHeight : nil, alignment: .leading)
        .accessibilityElement(children: .combine)
        #if os(macOS)
        .help(event.title)
        #endif
    }
}
