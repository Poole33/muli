import SwiftUI
#if os(macOS)
import ServiceManagement
#endif

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var session: CalendarSession
    #if os(macOS)
    var menuBarPreferences: MenuBarPreferences? = nil
    #endif

    private var date: CalendarDay { session.selected }
    private var calendar: SystemCalendar { session.systemCalendar }

    var body: some View {
        #if os(macOS)
        settingsForm
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 12)
            .background(SystemGlassBackground())
        #else
        NavigationStack {
            settingsForm
                .navigationTitle("设置")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { dismiss() }
                    }
                }
        }
        #endif
    }

    private var settingsForm: some View {
        Form {
            #if os(macOS)
            if let menuBarPreferences { MenuBarSettingsSection(preferences: menuBarPreferences) }
            #endif
            Section("外观") {
                #if os(iOS)
                Picker("底色", selection: $session.appearance.paper) {
                    ForEach(Appearance.Paper.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                #endif
                Picker("选中颜色", selection: $session.appearance.accent) {
                    ForEach(Appearance.Accent.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
            }
            Section("节日显示") {
                Toggle("中国节日及纪念日", isOn: $session.festivalPreferences.chineseObservances)
                Toggle("西方及国际节日", isOn: $session.festivalPreferences.internationalFestivals)
            }
            Section("提醒事项") {
                switch calendar.reminderAccess {
                case .requestable:
                    Button("连接系统提醒事项") {
                        Task { await calendar.requestReminderAccess(showing: date) }
                    }
                    .disabled(calendar.isRequestingReminders)
                case .restricted:
                    Text("请在系统设置的提醒事项隐私选项中允许木历访问。")
                        .foregroundStyle(.secondary)
                case .available:
                    LabeledContent("计划的提醒事项", value: "已连接")
                }
            }
            Section("日程") {
                switch calendar.access {
                case .requestable:
                    Button("连接系统日历") {
                        Task { await calendar.requestAccess(showing: date) }
                    }
                    .disabled(calendar.isRequesting)
                case .restricted:
                    Text("请在系统设置的日历隐私选项中允许木历访问日历。")
                        .foregroundStyle(.secondary)
                case .available:
                    if calendar.sources.isEmpty {
                        Text("系统日历中暂无可用日历").foregroundStyle(.secondary)
                    } else {
                        ForEach(calendar.sources) { source in
                            Toggle(isOn: Binding(
                                get: { calendar.isEnabled(source) },
                                set: { calendar.setEnabled($0, for: source, showing: date) }
                            )) {
                                HStack(spacing: 8) {
                                    Circle().fill(source.color.color).frame(width: 7, height: 7)
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading) {
                                        Text(source.title)
                                        Text(source.account).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

#if os(macOS)
private struct MenuBarSettingsSection: View {
    @Bindable var preferences: MenuBarPreferences

    var body: some View {
        Section("菜单栏") {
            TextField("日期格式", text: $preferences.format)
                .font(.system(.body, design: .monospaced))
            LabeledContent("预览") {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(MenuBarDateFormat(preferences.format).string(from: context.date))
                        .monospacedDigit()
                        .textSelection(.enabled)
                }
            }
            Text("YYYY 年 · MM 月 · DD 日 · ddd 周几 · dddd 星期几\nHH 时 · mm 分 · ss 秒 · M/D 可省略前导零\n使用反斜杠可直接显示格式字符")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("恢复默认格式") { preferences.format = MenuBarDateFormat.defaultPattern }
            Toggle("开机启动", isOn: Binding(
                get: { preferences.launchesAtLogin },
                set: { preferences.setLaunchAtLogin($0) }
            ))
            if preferences.loginStatus == .requiresApproval {
                Button("在系统设置中允许登录项") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let error = preferences.loginError {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
#endif
