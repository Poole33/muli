import EventKit
import SwiftUI
import WidgetKit
#if os(macOS)
import AppKit
#endif

@MainActor
@Observable
final class CalendarSession {
    var today = CalendarDay.today
    private var selection: CalendarDay?
    var appearance = SharedState.appearance {
        didSet {
            guard appearance != oldValue else { return }
            SharedState.saveAppearance(appearance)
            WidgetCenter.shared.reloadTimelines(ofKind: SharedState.widgetKind)
        }
    }
    var festivalPreferences = SharedState.festivalPreferences {
        didSet {
            guard festivalPreferences != oldValue else { return }
            SharedState.saveFestivalPreferences(festivalPreferences)
            WidgetCenter.shared.reloadTimelines(ofKind: SharedState.widgetKind)
        }
    }
    let systemCalendar = SystemCalendar()
    let holidayUpdates = HolidayUpdates()
    var sheet: Sheet?

    enum Sheet: Identifiable {
        case date(CalendarDay, syncWidget: Bool)
        case settings

        var id: String {
            switch self {
            case .date: "date"
            case .settings: "settings"
            }
        }
    }

    var selected: CalendarDay { selection ?? today }

    func select(_ date: CalendarDay) {
        guard date.isSupported else { return }
        let previousMonth = selected.monthStart
        selection = date == today ? nil : date
        if selected.monthStart != previousMonth {
            systemCalendar.showMonth(containing: selected, today: today)
        }
    }

    func refreshCalendar() {
        today = .today
        systemCalendar.refresh(showing: selected, today: today)
    }

    func refreshHolidays() async {
        while !Task.isCancelled {
            await holidayUpdates.refresh(around: CalendarDay(.now, in: CalendarDay.civilCalendar).year)
            do {
                try await Task.sleep(for: .seconds(3_600))
            } catch {
                return
            }
        }
    }

    func open(_ url: URL) {
        guard let route = CalendarRoute(url: url) else { return }
        today = .today
        select(route.date)
        switch route {
        case .day(let date):
            sheet = nil
            updateWidgetSelection(date)
        case .picker(let date):
            sheet = .date(date, syncWidget: true)
        }
    }

    func updateWidgetSelection(_ date: CalendarDay) {
        SharedState.saveWidgetSelection(date, today: today)
        WidgetCenter.shared.reloadTimelines(ofKind: SharedState.widgetKind)
    }
}

struct CalendarScreen: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var session: CalendarSession
    var compact = false
    @ViewState private var compactPickerPresented = false

    private var today: CalendarDay { session.today }
    private var selected: CalendarDay { session.selected }
    private var systemCalendar: SystemCalendar { session.systemCalendar }
    private var holidayUpdates: HolidayUpdates { session.holidayUpdates }
    private var palette: CalendarPalette {
        #if os(macOS)
        CalendarPalette(appearance: session.appearance, scheme: colorScheme, usesSystemAppearance: true)
        #else
        CalendarPalette(appearance: session.appearance, scheme: colorScheme)
        #endif
    }

    #if os(iOS)
    private static let months = CalendarDay.supportedYears.flatMap { year in
        (1...12).map { month in CalendarDay(year, month, 1)! }
    }
    #endif

    var body: some View {
        #if os(macOS)
        macCalendar
            .background(SystemGlassBackground())
        #else
        calendar
        #endif
    }

    #if os(macOS)
    private var activePicker: CalendarSession.Sheet? {
        if compact { return compactPickerPresented ? .date(selected, syncWidget: false) : nil }
        return session.sheet
    }

    private var macCalendar: some View {
        VStack(spacing: 0) {
            monthHeader
                .padding(.horizontal, 14)
                .padding(.top, AgendaView.compactVerticalPadding)
                .padding(.bottom, 8)

            if case .date(let date, let syncWidget) = activePicker {
                DateJumpSheet(initialDate: date, today: today, onClose: closePicker) { date in
                    select(date)
                    if syncWidget { session.updateWidgetSelection(date) }
                }
                .id(date)
                .frame(maxWidth: .infinity)
                .frame(height: compact ? 290 : nil)
                .frame(maxHeight: compact ? nil : .infinity)
            } else {
                monthGrid(in: selected.monthStart, rowHeight: compact ? 38 : 44)
                    .padding(.horizontal, 14)
                    .background(MonthSwipe { offset in moveMonth(offset) })
                    .padding(.bottom, 10)
                Divider()
                agenda
                    .background { palette.panel.ignoresSafeArea(edges: .bottom) }
            }
        }
        .frame(maxWidth: 550, maxHeight: compact ? nil : .infinity, alignment: .top)
        .frame(maxWidth: .infinity, maxHeight: compact ? nil : .infinity)
    }
    #else
    private var calendar: some View {
        ScrollView {
            VStack(spacing: 0) {
                monthHeader
                    .padding(.bottom, 7)
                monthPager
                    .padding(.bottom, 8)
                agenda
                    .padding(.horizontal, -14)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .frame(maxWidth: 550)
            .frame(maxWidth: .infinity)
        }
        .background(palette.paper.ignoresSafeArea())
        .tint(palette.accent)
        .sheet(item: $session.sheet) { sheet in
            sheetContent(sheet)
        }
        .onOpenURL(perform: session.open)
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
            session.refreshCalendar()
        }
        .task(id: phase) {
            guard phase == .active else { return }
            await session.refreshHolidays()
        }
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                session.refreshCalendar()
                let midnight = today.addingDays(1).start(in: CalendarDay.gregorian())
                do {
                    try await Task.sleep(for: .seconds(max(1, midnight.timeIntervalSinceNow)))
                } catch {
                    return
                }
            }
        }
    }
    #endif

    @ViewBuilder
    private func sheetContent(_ sheet: CalendarSession.Sheet) -> some View {
        switch sheet {
        case .date(let date, let syncWidget):
            DateJumpSheet(initialDate: date, today: today) { date in
                select(date)
                if syncWidget { session.updateWidgetSelection(date) }
            }
        case .settings:
            SettingsSheet(session: session)
        }
    }

    private var agenda: some View {
        AgendaView(date: selected, palette: palette, calendar: systemCalendar,
                   holidaySchedules: holidayUpdates.schedules, festivalPreferences: session.festivalPreferences,
                   compact: compact)
    }

    private func monthGrid(in month: CalendarDay, rowHeight: CGFloat) -> some View {
        let pageSelection = selection(in: month)
        return MonthGrid(dates: month.monthGrid(), palette: palette, rowHeight: rowHeight) { date in
            let cell = CalendarCell(
                date: date, selected: pageSelection, today: today,
                dots: systemCalendar.dots(on: date), holidaySchedules: holidayUpdates.schedules,
                festivalPreferences: session.festivalPreferences,
                palette: palette, compact: compact
            )
            if date.isSupported {
                Button { select(date) } label: { cell }
                    .buttonStyle(.plain)
            } else {
                cell
            }
        }
    }

    #if os(iOS)
    private var monthPager: some View {
        let rowHeight: CGFloat = compact ? 38 : 44
        let position = Binding<CalendarDay?>(
            get: { selected.monthStart },
            set: { month in
                if let month, month != selected.monthStart {
                    select(selection(in: month))
                }
            }
        )

        return ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Self.months, id: \.self) { month in
                    monthGrid(in: month, rowHeight: rowHeight)
                    .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: position, anchor: .center)
        .frame(height: MonthGridMetrics.height(rowHeight: rowHeight))
    }

    #endif

    private func selection(in month: CalendarDay) -> CalendarDay {
        let lastDay = CalendarDay.daysInMonth(year: month.year, month: month.month)
        return month.addingDays(min(selected.day, lastDay) - 1)
    }

    private var monthHeader: some View {
        MonthHeader {
            monthButton(-1)
        } title: {
            #if os(macOS)
            Button(action: openPicker) {
                MonthTitle(date: selected, palette: palette, compact: compact)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .help("跳转日期")
            .accessibilityLabel("\(selected.monthTitle)，跳转日期")
            #else
            MonthTitle(date: selected, palette: palette, compact: compact)
                .gesture(
                    LongPressGesture(minimumDuration: 0.55).exclusively(before: TapGesture())
                        .onEnded { gesture in
                            switch gesture {
                            case .first: select(today)
                            case .second: openPicker()
                            }
                        }
                )
                .focusable()
                .onKeyPress(.return) {
                    openPicker()
                    return .handled
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { openPicker() }
                .accessibilityAction(named: Text("回到今天")) { select(today) }
            #endif
        } next: {
            monthButton(1)
        } trailing: {
            #if os(macOS)
            Button {
                closePicker()
                select(today)
            } label: {
                if compact {
                    Text("今")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                } else {
                    Text("今")
                }
            }
            .modifier(CalendarToolbarControl(plain: compact))
            .help("回到今天")
            .accessibilityLabel("回到今天")
            #else
            Button {
                if selected == today { session.sheet = .settings }
                else { select(today) }
            } label: {
                Text(selected == today ? "木历" : "今")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .frame(minWidth: 38, minHeight: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(selected == today ? "木历，打开设置" : "今，回到今天")
            #endif
        }
    }

    @ViewBuilder
    private func monthButton(_ offset: Int) -> some View {
        let date = selected.addingMonths(offset)
        #if os(macOS)
        Button { moveMonth(offset) } label: {
            Image(systemName: offset < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: compact ? 14 : 12, weight: .medium))
                .frame(width: compact ? 30 : 18, height: compact ? 32 : 18)
                .contentShape(Rectangle())
        }
        .modifier(CalendarToolbarControl(plain: compact))
        .disabled(!date.isSupported)
        .help(offset < 0 ? "上个月" : "下个月")
        .accessibilityLabel(offset < 0 ? "上个月" : "下个月")
        #else
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) { select(date) }
        } label: {
            MonthArrow(previous: offset < 0, palette: palette, compact: compact)
        }
        .buttonStyle(.plain)
        .disabled(!date.isSupported)
        #endif
    }

    private func moveMonth(_ offset: Int) {
        closePicker()
        select(selected.addingMonths(offset))
    }

    private func closePicker() {
        if compact { compactPickerPresented = false }
        else { session.sheet = nil }
    }

    private func openPicker() {
        if compact { compactPickerPresented.toggle() }
        else {
            #if os(macOS)
            if session.sheet != nil {
                closePicker()
                return
            }
            #endif
            session.sheet = .date(selected, syncWidget: false)
        }
    }

    private func select(_ date: CalendarDay) {
        session.select(date)
    }
}

#if os(macOS)
struct SystemGlassBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Color(nsColor: .windowBackgroundColor)
            .opacity(reduceTransparency ? 1 : 0.68)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}

private struct CalendarToolbarControl: ViewModifier {
    let plain: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder func body(content: Content) -> some View {
        if plain {
            content.buttonStyle(.plain).foregroundStyle(.primary).focusEffectDisabled()
        } else if #available(macOS 26.0, *), !reduceTransparency {
            content.buttonStyle(.glass).controlSize(.small).focusEffectDisabled()
        } else {
            content.buttonStyle(.bordered).controlSize(.small).focusEffectDisabled()
        }
    }
}

// The calendar renders one month at a time. A horizontal trackpad gesture changes it
// directly without creating a scroll view or binding its position back into selection.
private struct MonthSwipe: NSViewRepresentable {
    let onMove: (Int) -> Void

    func makeNSView(context: Context) -> Attachment { Attachment() }
    func updateNSView(_ view: Attachment, context: Context) { view.onMove = onMove }
    static func dismantleNSView(_ view: Attachment, coordinator: ()) { view.stopObserving() }

    final class Attachment: NSView {
        var onMove: ((Int) -> Void)?
        private var monitor: Any?
        private var distance: CGFloat = 0
        private var handled = false

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopObserving()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                self?.handle(event) == true ? nil : event
            }
        }

        func stopObserving() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            distance = 0
            handled = false
        }

        private func handle(_ event: NSEvent) -> Bool {
            guard let window, window.isVisible, event.window === window,
                  !isHiddenOrHasHiddenAncestor,
                  bounds.contains(convert(event.locationInWindow, from: nil)) else { return false }

            if event.phase.contains(.began) || event.phase.contains(.mayBegin) {
                distance = 0
                handled = false
            }
            if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
                let consumed = handled
                distance = 0
                return consumed
            }
            guard abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return false }
            if !event.momentumPhase.isEmpty { return true }
            if event.phase.isEmpty {
                onMove?(event.scrollingDeltaX > 0 ? -1 : 1)
                return true
            }
            if !handled {
                distance += event.scrollingDeltaX
                if abs(distance) >= 45 {
                    handled = true
                    onMove?(distance > 0 ? -1 : 1)
                }
            }
            return true
        }
    }
}
#endif
