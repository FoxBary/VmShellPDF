import AppKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    GeneralSettingsPage()
                    ICloudSettingsPage()
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .background(settings.palette.panel)

            Divider()
            SettingsCopyrightFooter()
        }
        .frame(minWidth: 620, idealWidth: 860, minHeight: 560, idealHeight: 720)
        .background(settings.palette.panel)
    }
}

private struct GeneralSettingsPage: View {
    @EnvironmentObject private var settings: AppSettings

    private var language: AppLanguage { settings.resolvedLanguage }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsHeader(
                icon: "gearshape.fill",
                title: localized(language, en: "General Settings", zhHans: "通用设置", zhHant: "一般設定"),
                subtitle: localized(
                    language,
                    en: "Control the app language, appearance, and default output location.",
                    zhHans: "管理应用语言、外观主题和默认输出位置。",
                    zhHant: "管理應用語言、外觀主題和預設輸出位置。"
                )
            )

            SettingsCard(
                title: localized(language, en: "Application", zhHans: "应用", zhHant: "應用"),
                subtitle: localized(language, en: "These preferences apply to every window.", zhHans: "这些偏好会应用到所有窗口。", zhHant: "這些偏好會套用到所有視窗。"),
                icon: "app.badge"
            ) {
                PickerRow(title: L10n.text(.language, language), systemImage: "globe") {
                    Picker(L10n.text(.language, language), selection: $settings.language) {
                        ForEach(AppLanguage.allCases) { appLanguage in
                            Text(title(for: appLanguage)).tag(appLanguage)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 260)
                }

                Divider()

                PickerRow(title: L10n.text(.theme, language), systemImage: "paintpalette") {
                    Picker(L10n.text(.theme, language), selection: $settings.theme) {
                        ForEach(AppTheme.allCases) { theme in
                            Text(title(for: theme)).tag(theme)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 260)
                }
            }

            SettingsCard(
                title: L10n.text(.storage, language),
                subtitle: localized(language, en: "Choose where converted documents are written by default.", zhHans: "选择转换后文件的默认保存位置。", zhHant: "選擇轉換後檔案的預設儲存位置。"),
                icon: "externaldrive"
            ) {
                PickerRow(title: L10n.text(.output, language), systemImage: "folder") {
                    Picker(L10n.text(.storage, language), selection: $settings.storagePreference) {
                        Text(L10n.text(.localStorage, language)).tag(StoragePreference.local)
                        Text(L10n.text(.iCloudStorage, language)).tag(StoragePreference.iCloud)
                    }
                    .labelsHidden()
                    .frame(maxWidth: 260)
                }

                Divider()

                HStack(spacing: 10) {
                    StatusPill(
                        icon: StorageManager.isICloudAvailable ? "checkmark.icloud.fill" : "icloud.slash",
                        text: StorageManager.isICloudAvailable
                            ? L10n.text(.iCloudAvailable, language)
                            : L10n.text(.iCloudUnavailable, language),
                        color: StorageManager.isICloudAvailable ? settings.palette.positive : settings.palette.warning
                    )
                    Spacer()
                    Button {
                        settings.storagePreference = StorageManager.isICloudAvailable ? .iCloud : .local
                    } label: {
                        Label(
                            localized(language, en: "Use Best Available", zhHans: "使用最佳可用位置", zhHant: "使用最佳可用位置"),
                            systemImage: "wand.and.stars"
                        )
                    }
                }
            }
        }
    }

    private func title(for appLanguage: AppLanguage) -> String {
        switch appLanguage {
        case .system: L10n.text(.system, language)
        case .english: L10n.text(.english, language)
        case .simplifiedChinese: L10n.text(.simplifiedChinese, language)
        case .traditionalChinese: L10n.text(.traditionalChinese, language)
        }
    }

    private func title(for theme: AppTheme) -> String {
        switch theme {
        case .system: L10n.text(.system, language)
        case .light: L10n.text(.light, language)
        case .dark: L10n.text(.dark, language)
        case .graphite: L10n.text(.graphite, language)
        case .ocean: L10n.text(.ocean, language)
        case .forest: L10n.text(.forest, language)
        }
    }
}

private struct ICloudSettingsPage: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var iCloudSummary = StorageManager.directorySummary(at: StorageManager.iCloudDirectory)
    @State private var localSummary = StorageManager.directorySummary(at: try? StorageManager.localOutputDirectory())
    @State private var operationMessage: String?
    @State private var showingClearConfirmation = false

    private var language: AppLanguage { settings.resolvedLanguage }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsHeader(
                icon: StorageManager.isICloudAvailable ? "icloud.fill" : "icloud.slash",
                title: localized(language, en: "iCloud Data Management", zhHans: "iCloud 数据管理", zhHant: "iCloud 資料管理"),
                subtitle: localized(
                    language,
                    en: "Inspect sync state, move output files, and manage local iCloud storage without using cloud conversion.",
                    zhHans: "查看同步状态、迁移输出文件、管理本机 iCloud 缓存；转换仍默认在本地完成。",
                    zhHant: "查看同步狀態、遷移輸出檔案、管理本機 iCloud 快取；轉換仍預設在本機完成。"
                )
            )

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                MetricCard(
                    title: localized(language, en: "Availability", zhHans: "可用状态", zhHant: "可用狀態"),
                    value: StorageManager.isICloudAvailable
                        ? localized(language, en: "Ready", zhHans: "可用", zhHant: "可用")
                        : localized(language, en: "Unavailable", zhHans: "不可用", zhHant: "不可用"),
                    detail: localized(language, en: "iCloud Drive", zhHans: "iCloud 云盘", zhHant: "iCloud 雲碟"),
                    icon: "checkmark.seal"
                )

                MetricCard(
                    title: localized(language, en: "Default Output", zhHans: "默认输出", zhHant: "預設輸出"),
                    value: settings.storagePreference == .iCloud ? "iCloud" : L10n.text(.localStorage, language),
                    detail: localized(language, en: "Conversion target", zhHans: "转换保存位置", zhHant: "轉換儲存位置"),
                    icon: "folder.badge.gearshape"
                )

                MetricCard(
                    title: localized(language, en: "Cloud Files", zhHans: "云端文件", zhHant: "雲端檔案"),
                    value: "\(iCloudSummary.fileCount)",
                    detail: "\(iCloudSummary.pdfCount) PDF / \(iCloudSummary.officeCount) Office",
                    icon: "doc.on.icloud"
                )

                MetricCard(
                    title: localized(language, en: "Cloud Size", zhHans: "云端容量", zhHant: "雲端容量"),
                    value: formatBytes(iCloudSummary.totalBytes),
                    detail: lastModifiedText(iCloudSummary),
                    icon: "externaldrive.badge.icloud"
                )

                MetricCard(
                    title: localized(language, en: "Sync State", zhHans: "同步状态", zhHant: "同步狀態"),
                    value: syncStateText(iCloudSummary),
                    detail: syncDetailText(iCloudSummary),
                    icon: "arrow.triangle.2.circlepath.icloud"
                )

                MetricCard(
                    title: localized(language, en: "Local Output", zhHans: "本地输出", zhHant: "本機輸出"),
                    value: "\(localSummary.fileCount)",
                    detail: formatBytes(localSummary.totalBytes),
                    icon: "internaldrive"
                )
            }

            SettingsCard(
                title: localized(language, en: "Storage Locations", zhHans: "存储位置", zhHant: "儲存位置"),
                subtitle: localized(language, en: "Paths are shown for inspection and Finder access.", zhHans: "用于检查、定位和打开 Finder。", zhHant: "用於檢查、定位和打開 Finder。"),
                icon: "point.3.connected.trianglepath.dotted"
            ) {
                StoragePathRow(
                    title: localized(language, en: "iCloud Container", zhHans: "iCloud 容器", zhHant: "iCloud 容器"),
                    summary: iCloudSummary,
                    unavailableText: localized(language, en: "Sign in to iCloud Drive and enable the app container.", zhHans: "请登录 iCloud 云盘并启用应用容器。", zhHant: "請登入 iCloud 雲碟並啟用應用容器。")
                ) {
                    reveal(summary: iCloudSummary)
                }

                Divider()

                StoragePathRow(
                    title: localized(language, en: "Local Output Folder", zhHans: "本地输出文件夹", zhHant: "本機輸出資料夾"),
                    summary: localSummary,
                    unavailableText: localized(language, en: "Local output folder has not been created.", zhHans: "本地输出文件夹尚未创建。", zhHant: "本機輸出資料夾尚未建立。")
                ) {
                    reveal(summary: localSummary)
                }
            }

            SettingsCard(
                title: localized(language, en: "Data Operations", zhHans: "数据操作", zhHant: "資料操作"),
                subtitle: localized(language, en: "Manage sync data explicitly. Destructive actions require confirmation.", zhHans: "所有同步数据操作都需要明确触发；破坏性操作会二次确认。", zhHant: "所有同步資料操作都需要明確觸發；破壞性操作會二次確認。"),
                icon: "wrench.and.screwdriver"
            ) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], spacing: 10) {
                    Button {
                        settings.storagePreference = .iCloud
                        operationMessage = localized(language, en: "Default output changed to iCloud.", zhHans: "默认输出已切换到 iCloud。", zhHant: "預設輸出已切換到 iCloud。")
                    } label: {
                        Label(localized(language, en: "Use iCloud Output", zhHans: "使用 iCloud 输出", zhHant: "使用 iCloud 輸出"), systemImage: "icloud.and.arrow.up")
                    }
                    .disabled(!StorageManager.isICloudAvailable)

                    Button {
                        settings.storagePreference = .local
                        operationMessage = localized(language, en: "Default output changed to local storage.", zhHans: "默认输出已切换到本地。", zhHant: "預設輸出已切換到本機。")
                    } label: {
                        Label(localized(language, en: "Use Local Output", zhHans: "使用本地输出", zhHant: "使用本機輸出"), systemImage: "internaldrive")
                    }

                    Button {
                        runVoidOperation(
                            success: localized(language, en: "iCloud folder is ready.", zhHans: "iCloud 文件夹已准备好。", zhHant: "iCloud 資料夾已準備好。")
                        ) {
                            _ = try StorageManager.ensureICloudDirectory()
                        }
                    } label: {
                        Label(localized(language, en: "Create iCloud Folder", zhHans: "创建 iCloud 文件夹", zhHant: "建立 iCloud 資料夾"), systemImage: "folder.badge.plus")
                    }
                    .disabled(!StorageManager.isICloudAvailable)

                    Button {
                        runCountOperation { count in
                            localized(language, en: "Copied \(count) local item(s) to iCloud.", zhHans: "已复制 \(count) 个本地项目到 iCloud。", zhHant: "已複製 \(count) 個本機項目到 iCloud。")
                        } action: {
                            try StorageManager.copyLocalOutputsToICloud()
                        }
                    } label: {
                        Label(localized(language, en: "Copy Local to iCloud", zhHans: "复制本地输出到 iCloud", zhHant: "複製本機輸出到 iCloud"), systemImage: "square.and.arrow.up.on.square")
                    }
                    .disabled(!StorageManager.isICloudAvailable || localSummary.fileCount == 0)

                    Button {
                        runCountOperation { count in
                            localized(language, en: "Requested download for \(count) item(s).", zhHans: "已请求下载 \(count) 个项目。", zhHant: "已請求下載 \(count) 個項目。")
                        } action: {
                            try StorageManager.startDownloadingICloudData()
                        }
                    } label: {
                        Label(localized(language, en: "Download Cloud Files", zhHans: "下载云端文件", zhHant: "下載雲端檔案"), systemImage: "icloud.and.arrow.down")
                    }
                    .disabled(!iCloudSummary.exists || iCloudSummary.fileCount == 0)

                    Button {
                        runCountOperation { count in
                            localized(language, en: "Released local cache for \(count) item(s).", zhHans: "已释放 \(count) 个项目的本机缓存。", zhHant: "已釋放 \(count) 個項目的本機快取。")
                        } action: {
                            try StorageManager.evictICloudDataFromLocalDisk()
                        }
                    } label: {
                        Label(localized(language, en: "Free Local Cache", zhHans: "释放本机缓存", zhHant: "釋放本機快取"), systemImage: "externaldrive.badge.xmark")
                    }
                    .disabled(!iCloudSummary.exists || iCloudSummary.fileCount == 0)

                    Button(role: .destructive) {
                        showingClearConfirmation = true
                    } label: {
                        Label(localized(language, en: "Clear iCloud Output", zhHans: "清空 iCloud 输出", zhHant: "清空 iCloud 輸出"), systemImage: "trash")
                    }
                    .disabled(!iCloudSummary.exists || iCloudSummary.fileCount == 0)

                    Button {
                        refresh()
                        operationMessage = localized(language, en: "iCloud data was rescanned.", zhHans: "已重新扫描 iCloud 数据。", zhHant: "已重新掃描 iCloud 資料。")
                    } label: {
                        Label(localized(language, en: "Rescan", zhHans: "重新扫描", zhHant: "重新掃描"), systemImage: "arrow.clockwise")
                    }
                }

                if let operationMessage {
                    Divider()
                    Label(operationMessage, systemImage: "info.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            SettingsCard(
                title: localized(language, en: "Privacy and Sync Policy", zhHans: "隐私与同步策略", zhHant: "隱私與同步策略"),
                subtitle: localized(language, en: "VmShellPDF keeps conversion local. iCloud is only used for document storage when you choose it.", zhHans: "VmShellPDF 保持本地转换。只有在你选择时，iCloud 才用于文档存储同步。", zhHant: "VmShellPDF 保持本機轉換。只有在你選擇時，iCloud 才用於文件儲存同步。"),
                icon: "lock.shield"
            ) {
                PolicyRow(icon: "desktopcomputer", text: localized(language, en: "PDF and Office conversion engines run on this Mac.", zhHans: "PDF 和 Office 转换引擎在本机运行。", zhHant: "PDF 和 Office 轉換引擎在本機執行。"))
                PolicyRow(icon: "icloud", text: localized(language, en: "iCloud Drive syncs output files through Apple's document infrastructure.", zhHans: "iCloud 云盘通过 Apple 文档基础设施同步输出文件。", zhHant: "iCloud 雲碟透過 Apple 文件基礎設施同步輸出檔案。"))
                PolicyRow(icon: "exclamationmark.shield", text: localized(language, en: "No cloud conversion is started without a visible user action.", zhHans: "不会在无明确提示和操作的情况下启动云端转换。", zhHant: "不會在無明確提示和操作的情況下啟動雲端轉換。"))
            }
        }
        .onAppear(perform: refresh)
        .alert(
            localized(language, en: "Clear iCloud Output?", zhHans: "清空 iCloud 输出？", zhHant: "清空 iCloud 輸出？"),
            isPresented: $showingClearConfirmation
        ) {
            Button(localized(language, en: "Cancel", zhHans: "取消", zhHant: "取消"), role: .cancel) {}
            Button(localized(language, en: "Clear", zhHans: "清空", zhHant: "清空"), role: .destructive) {
                runCountOperation { count in
                    localized(language, en: "Removed \(count) item(s) from iCloud output.", zhHans: "已从 iCloud 输出中移除 \(count) 个项目。", zhHant: "已從 iCloud 輸出中移除 \(count) 個項目。")
                } action: {
                    try StorageManager.clearICloudData()
                }
            }
        } message: {
            Text(localized(language, en: "This removes files from the app's iCloud output folder and syncs the deletion.", zhHans: "这会删除应用 iCloud 输出文件夹中的文件，并同步该删除。", zhHant: "這會刪除應用 iCloud 輸出資料夾中的檔案，並同步該刪除。"))
        }
    }

    private func refresh() {
        iCloudSummary = StorageManager.directorySummary(at: StorageManager.iCloudDirectory)
        localSummary = StorageManager.directorySummary(at: try? StorageManager.localOutputDirectory())
    }

    private func reveal(summary: StorageDirectorySummary) {
        guard let url = summary.url else { return }
        if summary.exists {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.deletingLastPathComponent().path)
        }
    }

    private func runVoidOperation(success: String, action: () throws -> Void) {
        do {
            try action()
            operationMessage = success
        } catch {
            operationMessage = error.localizedDescription
        }
        refresh()
    }

    private func runCountOperation(success: (Int) -> String, action: () throws -> Int) {
        do {
            let count = try action()
            operationMessage = success(count)
        } catch {
            operationMessage = error.localizedDescription
        }
        refresh()
    }

    private func syncStateText(_ summary: StorageDirectorySummary) -> String {
        if !StorageManager.isICloudAvailable {
            return localized(language, en: "Offline", zhHans: "未启用", zhHant: "未啟用")
        }
        if summary.uploadingItemCount > 0 {
            return localized(language, en: "Uploading", zhHans: "上传中", zhHant: "上傳中")
        }
        if summary.notDownloadedItemCount > 0 {
            return localized(language, en: "On Demand", zhHans: "按需下载", zhHant: "按需下載")
        }
        if summary.ubiquitousItemCount > 0 {
            return localized(language, en: "Current", zhHans: "已同步", zhHant: "已同步")
        }
        return summary.exists
            ? localized(language, en: "Ready", zhHans: "就绪", zhHant: "就緒")
            : localized(language, en: "Not Created", zhHans: "未创建", zhHant: "未建立")
    }

    private func syncDetailText(_ summary: StorageDirectorySummary) -> String {
        if summary.ubiquitousItemCount == 0 {
            return localized(language, en: "No cloud items scanned", zhHans: "未扫描到云端项目", zhHant: "未掃描到雲端項目")
        }
        return localized(
            language,
            en: "\(summary.currentItemCount) current / \(summary.notDownloadedItemCount) on demand",
            zhHans: "\(summary.currentItemCount) 已就绪 / \(summary.notDownloadedItemCount) 按需",
            zhHant: "\(summary.currentItemCount) 已就緒 / \(summary.notDownloadedItemCount) 按需"
        )
    }

    private func lastModifiedText(_ summary: StorageDirectorySummary) -> String {
        guard let date = summary.lastModified else {
            return localized(language, en: "No changes yet", zhHans: "暂无变更", zhHant: "暫無變更")
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

private struct SettingsHeader: View {
    @EnvironmentObject private var settings: AppSettings
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(settings.palette.accent)
                .frame(width: 46, height: 46)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.title3.weight(.semibold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct SettingsCard<Content: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct PickerRow<Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 12) {
            Label(title, systemImage: systemImage)
                .font(.callout.weight(.medium))
            Spacer()
            content
        }
    }
}

private struct MetricCard: View {
    let title: String
    let value: String
    let detail: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            Text(value)
                .font(.title3.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 122, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct StatusPill: View {
    let icon: String
    let text: String
    let color: Color

    var body: some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color.opacity(0.12), in: Capsule())
    }
}

private struct StoragePathRow: View {
    let title: String
    let summary: StorageDirectorySummary
    let unavailableText: String
    let reveal: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: summary.exists ? "folder.fill" : "folder.badge.questionmark")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(summary.exists ? .primary : .secondary)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(summary.url?.path(percentEncoded: false) ?? unavailableText)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                if summary.exists {
                    Text("\(summary.fileCount) files, \(summary.folderCount) folders, \(formatBytes(summary.totalBytes))")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer(minLength: 12)

            Button {
                reveal()
            } label: {
                Label("Finder", systemImage: "arrow.up.forward.square")
            }
            .disabled(summary.url == nil)
        }
    }
}

private struct PolicyRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .frame(width: 22)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct SettingsCopyrightFooter: View {
    var body: some View {
        HStack(spacing: 14) {
            Text("Version : V1.0")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)

            Divider()
                .frame(height: 14)

            Link("https://vmshell.com", destination: URL(string: "https://vmshell.com")!)
                .font(.caption.weight(.medium))

            Divider()
                .frame(height: 14)

            Text("Copyright © VmShell INC")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}

private func localized(_ language: AppLanguage, en: String, zhHans: String, zhHant: String) -> String {
    switch language {
    case .simplifiedChinese:
        return zhHans
    case .traditionalChinese:
        return zhHant
    case .english, .system:
        return en
    }
}

private func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
