import AppKit
import CoreText
import SwiftUI

enum DashboardFonts {
    /// IBM Plex Sans Arabic weights, called by their real PostScript names.
    enum PlexWeight: String, CaseIterable {
        case regular = "IBMPlexSansArabic"
        case medium = "IBMPlexSansArabic-Medm"
        case semiBold = "IBMPlexSansArabic-SmBld"
        case bold = "IBMPlexSansArabic-Bold"
    }

    static let cairoFamily = ToaFonts.cairoFamily
    static let montserratFamily = ToaFonts.montserratFamily
    /// اللوحة لا تعرض كودًا، فلا تحتاج IBM Plex Mono (يبقى اختبار الخطوط الحالي كما هو).
    static let files = [
        "Cairo[slnt,wght]", "Montserrat[wght]",
        "IBMPlexSansArabic-Regular", "IBMPlexSansArabic-Medium", "IBMPlexSansArabic-SemiBold", "IBMPlexSansArabic-Bold"
    ]

    @discardableResult
    static func register(bundle: Bundle = .main) -> Bool {
        var allDone = true
        for name in files {
            guard let url = bundle.url(forResource: name, withExtension: "ttf") else {
                allDone = false
                continue
            }
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                let code = error.map { CFErrorGetCode($0.takeRetainedValue()) }
                if code != CTFontManagerError.alreadyRegistered.rawValue { allDone = false }
            }
        }
        return allDone
    }

    // الخطوط من ToaFont الرسمي في ToaComponents.swift، مع relativeTo لدعم أحجام الوصول.
    static func cairo(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        ToaFont.cairo(size, weight, relativeTo: style)
    }

    static func plex(_ size: CGFloat, _ weight: PlexWeight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        let official = ToaFont.PlexWeight(rawValue: weight.rawValue) ?? .regular
        return ToaFont.plex(size, official, relativeTo: style)
    }

    static func montserrat(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        ToaFont.montserrat(size, weight, relativeTo: style)
    }

    // أدوار هوية TOA v3.1: Cairo للتحكم والتسميات، Plex للقراءة والوصف، Montserrat للأرقام المستقلة.
    static let title = plex(18, .semiBold, relativeTo: .title3)
    static let cardTitle = cairo(16, .bold, relativeTo: .headline)
    static let body = plex(14, .regular, relativeTo: .body)
    static let bodyStrong = plex(14, .semiBold, relativeTo: .body)
    static let secondary = plex(12.5, .regular, relativeTo: .caption)
    static let secondaryStrong = plex(12.5, .semiBold, relativeTo: .caption)
    static let label = cairo(14, .semibold, relativeTo: .subheadline)
    static let labelSmall = cairo(12.5, .semibold, relativeTo: .caption)
    static let number = montserrat(12.5, .regular, relativeTo: .caption)
    static let numberStrong = montserrat(13, .semibold, relativeTo: .caption).monospacedDigit()
    static let countdown = montserrat(12.5, .semibold, relativeTo: .caption).monospacedDigit()
}

struct DashboardView: View {
    @Bindable var model: DashboardModel
    @State private var now = Date()
    @State private var pending: PendingAction?
    @State private var copiedNotice: String?
    @State private var showVisibleModels = false
    @State private var noticeTask: Task<Void, Never>?

    enum PendingAction: String, Identifiable {
        case openTunnel, closeTunnel, restartService, prepareServe
        var id: String { rawValue }
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: ToaLayout.Space.s3) {
                ToaAppHeader(
                    symbol: "TOASymbolWhiteGold",
                    title: "TOA Chat",
                    subtitle: "لوحة اتصال الماك — شغّل الخدمة وOpenTunnel وتحكم بالموديلات الظاهرة.",
                    onSettings: { showVisibleModels = true }
                ) {
                    EmptyView()
                }
                hero
                HStack(alignment: .top, spacing: ToaLayout.Space.s3) {
                    tunnelCard
                        .frame(width: 430, alignment: .topLeading)
                    secondaryGrid
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .frame(maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if let pending {
                confirmationOverlay(for: pending)
            }
        }
        .frame(width: 1000, height: 700)
        .toaPage()
        .environment(\.toaDark, .green)
        // استثناء الماك الموثّق في هوية TOA v3.1: تطبيق عربي أساس لغته إنجليزية يثبّت اتجاه الجذر فقط.
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.light)
        .overlay(alignment: .bottom) {
            VStack(spacing: 6) {
                if let lastError = model.lastError, !lastError.isEmpty {
                    errorBanner(lastError)
                } else if let notice = model.lastNotice, !notice.isEmpty {
                    noticeBanner(notice)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .overlay(alignment: .top) {
            if let copiedNotice {
                Text(verbatim: copiedNotice)
                    .font(DashboardFonts.labelSmall)
                    .foregroundStyle(ToaPalette.ivory)
                    .padding(.horizontal, ToaLayout.Space.s3)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(ToaPalette.brandGreen))
                    .padding(.top, ToaLayout.Space.s2)
                    .transition(.opacity)
            }
        }
        .background(copyShortcutButton)
        .sheet(isPresented: $showVisibleModels) {
            VisibleModelsSheet(model: model)
        }
        .onDisappear { noticeTask?.cancel() }
        .onAppear { Task { await model.refresh() } }
        .task { await tickLoop() }
    }

    // MARK: - Hero

    private var hero: some View {
        let summary = model.summary
        let tint = levelColor(summary.level)
        let soft = levelSoftColor(summary.level)
        return HStack(alignment: .center, spacing: ToaLayout.Space.s3) {
            ZStack {
                Circle().fill(soft).frame(width: 34, height: 34)
                Image(systemName: levelIcon(summary.level))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: summary.text)
                    .font(DashboardFonts.title)
                    .foregroundStyle(tint)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: lastRefreshedText)
                    .font(DashboardFonts.secondary)
                    .foregroundStyle(ToaPalette.secondaryText)
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                if model.isBusy || model.isRefreshing {
                    ProgressView().controlSize(.small).tint(ToaPalette.brandGreen)
                }
                Button { Task { await model.refresh() } } label: {
                    Label("تحديث", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.toa(.secondary, small: true))
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.isBusy)
                .help("تحديث الحالة (⌘R)")
            }
        }
    }

    private var lastRefreshedText: String {
        guard let date = model.lastRefreshedAt else { return "بانتظار أول فحص" }
        return "آخر فحص \(Self.timeFormatter.string(from: date))"
    }

    private func levelColor(_ level: HealthLevel) -> Color {
        switch level {
        case .ok: return ToaPalette.success
        case .warn: return ToaPalette.warning
        case .bad: return ToaPalette.error
        }
    }

    private func levelSoftColor(_ level: HealthLevel) -> Color {
        switch level {
        case .ok: return ToaPalette.accentSoft
        case .warn: return ToaPalette.warningSoft
        case .bad: return ToaPalette.errorSoft
        }
    }

    private func levelIcon(_ level: HealthLevel) -> String {
        switch level {
        case .ok: return "checkmark.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        case .bad: return "xmark.circle.fill"
        }
    }

    // MARK: - Banners

    private func noticeBanner(_ text: String) -> some View {
        HStack(spacing: ToaLayout.Space.s2) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(ToaPalette.success)
            Text(verbatim: text)
                .font(DashboardFonts.secondaryStrong)
                .foregroundStyle(ToaPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("إغلاق") { model.dismissNotice() }
                .buttonStyle(.toa(.secondary, small: true))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(ToaPalette.accentSoft))
        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(ToaPalette.border, lineWidth: 1))
    }

    private func errorBanner(_ text: String) -> some View {
        HStack(spacing: ToaLayout.Space.s2) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(ToaPalette.error)
            Text(verbatim: text)
                .font(DashboardFonts.secondaryStrong)
                .foregroundStyle(ToaPalette.error)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("إغلاق") { model.dismissError() }
                .buttonStyle(.toa(.secondary, small: true))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(ToaPalette.errorSoft))
        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(ToaPalette.errorBorder, lineWidth: 1))
    }

    // MARK: - Primary card: the public door

    private var tunnelCard: some View {
        DashboardCard(title: "OpenTunnel", icon: "network", emphasized: true, fillsHeight: true) {
            HStack(spacing: ToaLayout.Space.s2) {
                statusDot(model.tunnelOpen ? ToaPalette.warning : ToaPalette.success)
                Text(verbatim: model.tunnelOpen ? "مفتوح" : "مقفل")
                    .font(DashboardFonts.label)
                    .foregroundStyle(ToaPalette.ink)
                if model.tunnelOpen, let timer = model.autoCloseTimer {
                    Text(verbatim: "· يقفل تلقائيًا بعد \(AutoCloseTimer.format(timer.remaining(now: now)))")
                        .font(DashboardFonts.countdown)
                        .foregroundStyle(ToaPalette.warningText)
                }
                Spacer(minLength: 0)
            }
            if model.tunnelOpen, model.tailscale?.backend == .running {
                Text(verbatim: "Tailscale شغال مع OpenTunnel. يفضّل إيقاف أحدهما.")
                    .font(DashboardFonts.secondaryStrong)
                    .foregroundStyle(ToaPalette.warningText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.tunnelOpen, model.autoCloseTimer == nil, model.autoCloseMinutes > 0 {
                Text(verbatim: "OpenTunnel مفتوح من خارج اللوحة، فما فيه قفل تلقائي.")
                    .font(DashboardFonts.secondary)
                    .foregroundStyle(ToaPalette.secondaryText)
            }
            if model.tunnelOpen, let url = model.tunnelURL {
                HStack(spacing: ToaLayout.Space.s2) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "رابط الجوال الحالي")
                            .font(DashboardFonts.labelSmall)
                            .foregroundStyle(ToaPalette.secondaryText)
                        Text(verbatim: url)
                            .font(DashboardFonts.number)
                            .foregroundStyle(ToaPalette.ink)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    Spacer(minLength: 0)
                    Button { copyText(url) } label: {
                        Label("نسخ", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.toa(.secondary, small: true))
                    .help("نسخ رابط الجوال")
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(ToaPalette.page))
                .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(ToaPalette.border, lineWidth: 1))
            }
            Button {
                pending = model.tunnelOpen ? .closeTunnel : .openTunnel
            } label: {
                HStack(spacing: 6) {
                    if model.isBusy {
                        ProgressView().controlSize(.small)
                            .tint(model.tunnelOpen ? ToaPalette.ivory : ToaPalette.brandGreen)
                    }
                    Label(model.tunnelOpen ? "إيقاف OpenTunnel" : "تشغيل OpenTunnel",
                          systemImage: model.tunnelOpen ? "stop.circle.fill" : "power")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.toa(model.tunnelOpen ? .primary : .main))
            .disabled(model.isBusy)
            HStack(spacing: 6) {
                Text(verbatim: "القفل التلقائي")
                    .font(DashboardFonts.labelSmall)
                    .foregroundStyle(ToaPalette.secondaryText)
                Spacer(minLength: 0)
                autoCloseMenu
            }
            Text(verbatim: "تشغيل OpenTunnel أو إيقافه يعيد تشغيل خدمة الماك لحظيًا.")
                .font(DashboardFonts.secondary)
                .foregroundStyle(ToaPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var autoCloseMenu: some View {
        Menu {
            ForEach(DashboardModel.autoCloseOptions, id: \.self) { minutes in
                Button {
                    model.setAutoCloseMinutes(minutes)
                } label: {
                    if minutes == model.autoCloseMinutes {
                        Label(autoCloseTitle(minutes), systemImage: "checkmark")
                    } else {
                        Text(verbatim: autoCloseTitle(minutes))
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(verbatim: autoCloseTitle(model.autoCloseMinutes))
                    .font(DashboardFonts.labelSmall)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(ToaPalette.ink)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.horizontal, 10)
        .frame(minHeight: 30)
        .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).fill(ToaPalette.page))
        .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.field, style: .continuous).strokeBorder(ToaPalette.border, lineWidth: 1))
        .disabled(model.isBusy)
    }

    // MARK: - Secondary cards

    private var secondaryGrid: some View {
        VStack(spacing: ToaLayout.Space.s3) {
            HStack(alignment: .top, spacing: ToaLayout.Space.s3) {
                serviceCard.frame(width: 190)
                tailscaleCard
            }
            HStack(alignment: .top, spacing: ToaLayout.Space.s3) {
                sleepCard
                launchCard
            }
        }
    }

    private var serviceCard: some View {
        DashboardCard(title: "خدمة الماك", icon: "desktopcomputer", fillsHeight: true) {
            HStack(spacing: 6) {
                statusDot(serviceColor)
                Text(verbatim: serviceText)
                    .font(DashboardFonts.label)
                    .foregroundStyle(ToaPalette.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 4) {
                Text(verbatim: "المنفذ (Port)")
                    .font(DashboardFonts.labelSmall)
                    .foregroundStyle(ToaPalette.secondaryText)
                Text(verbatim: String(servicePort))
                    .font(DashboardFonts.number)
                    .foregroundStyle(ToaPalette.secondaryText)
            }
            Spacer(minLength: 4)
            Button { pending = .restartService } label: {
                Label("إعادة تشغيل الخدمة", systemImage: "arrow.clockwise.circle")
            }
            .buttonStyle(.toa(.secondary, small: true))
            .disabled(model.isBusy)
        }
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
    }

    private var tailscaleCard: some View {
        DashboardCard(title: "الاتصال المباشر", icon: "lock.shield", fillsHeight: true) {
            if model.localEndpoints.isEmpty {
                Text(verbatim: "لم يُعثر على عنوان محلي.")
                    .font(DashboardFonts.secondary)
                    .foregroundStyle(ToaPalette.secondaryText)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(visibleLocalEndpoints) { endpoint in
                        localEndpointRow(endpoint)
                    }
                    if hiddenLocalEndpointCount > 0 {
                        Text(verbatim: hiddenEndpointNotice(hiddenLocalEndpointCount))
                            .font(DashboardFonts.secondary)
                            .foregroundStyle(ToaPalette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if let ts = model.tailscale {
                HStack(spacing: 6) {
                    statusDot(tailscaleColor(ts))
                    Text(verbatim: "Tailscale: \(tailscaleText(ts))")
                        .font(DashboardFonts.label)
                        .foregroundStyle(ToaPalette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 4)
                    if ts.backend == .running, !ts.serveConfigured {
                        Button { pending = .prepareServe } label: {
                            Label("تجهيز Tailscale Serve", systemImage: "lock.shield")
                        }
                        .buttonStyle(.toa(.secondary, small: true))
                        .disabled(model.isBusy)
                        .fixedSize()
                    }
                }
                if ts.backend == .running, ts.serveConfigured, !ts.httpsEnabled {
                    Text(verbatim: "فعّل HTTPS في Tailscale حتى يعمل المسار.")
                        .font(DashboardFonts.secondary)
                        .foregroundStyle(ToaPalette.warningText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
    }

    private var visibleLocalEndpoints: [LocalEndpointEntry] {
        LocalEndpointDirectory.visibleEntries(model.localEndpoints, activeIP: model.localAddress)
    }

    private var hiddenLocalEndpointCount: Int {
        max(0, model.localEndpoints.count - visibleLocalEndpoints.count)
    }

    private func hiddenEndpointNotice(_ count: Int) -> String {
        switch count {
        case 1: return "وفيه عنوان إضافي محفوظ في «جهازي»."
        case 2: return "وفيه عنوانان إضافيان محفوظان في «جهازي»."
        case 3...10: return "وفيه \(count) عناوين إضافية محفوظة في «جهازي»."
        default: return "وفيه \(count) عنوانًا إضافيًا محفوظًا في «جهازي»."
        }
    }

    private func localEndpointRow(_ endpoint: LocalEndpointEntry) -> some View {
        let status = localEndpointStatus(endpoint)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text(verbatim: endpoint.name)
                    .font(DashboardFonts.labelSmall)
                    .foregroundStyle(ToaPalette.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Circle().fill(status.color).frame(width: 7, height: 7)
                Text(verbatim: status.text)
                    .font(DashboardFonts.secondary)
                    .foregroundStyle(ToaPalette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                Button { copyText(model.url(for: endpoint)) } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.toa(.secondary, small: true))
                .help("نسخ عنوان \(endpoint.name)")
                .accessibilityLabel("نسخ عنوان \(endpoint.name)")
            }
            Text(verbatim: model.url(for: endpoint))
                .font(DashboardFonts.number)
                .foregroundStyle(ToaPalette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .truncationMode(.middle)
                .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func localEndpointStatus(_ endpoint: LocalEndpointEntry) -> (text: String, color: Color) {
        guard model.localAddress == endpoint.ip else {
            return ("غير متاح الآن", ToaPalette.secondaryText)
        }
        switch model.serviceHealth {
        case .running: return ("نشط الآن", ToaPalette.success)
        case .unauthorized: return ("كلمة السر غير مطابقة", ToaPalette.warning)
        case .unreachable: return ("الخدمة لا ترد", ToaPalette.error)
        }
    }

    private var sleepCard: some View {
        DashboardCard(title: "نوم الماك", icon: "moon.zzz", fillsHeight: true) {
            Toggle(isOn: Binding(get: { model.sleepSuspended }, set: { model.setSleepGuard($0) })) {
                Text(verbatim: model.sleepSuspended ? "منع النوم مفعّل" : "منع النوم مطفي")
                    .font(DashboardFonts.label)
                    .foregroundStyle(ToaPalette.ink)
            }
            .tint(ToaPalette.brandGreen)
            .disabled(model.isBusy)
            if let power = model.power {
                if let minutes = power.sleepMinutes {
                    Text(verbatim: "إعداد نوم الماك: \(minutes) دقيقة")
                        .font(DashboardFonts.secondary)
                        .foregroundStyle(ToaPalette.secondaryText)
                }
                Text(verbatim: power.preventedBy.isEmpty ? "ما فيه شيء يمنع النوم الآن." : "ممنوع الآن: \(power.preventedBy.joined(separator: "، "))")
                    .font(DashboardFonts.secondary)
                    .foregroundStyle(ToaPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
    }

    private var launchCard: some View {
        DashboardCard(title: "التشغيل مع الماك", icon: "power.circle", fillsHeight: true) {
            Toggle(isOn: Binding(get: { model.launchAtLoginEnabled }, set: { model.setLaunchAtLogin($0) })) {
                Text(verbatim: model.launchAtLoginEnabled ? "يشتغل مع بداية الماك" : "لا يشتغل تلقائيًا")
                    .font(DashboardFonts.label)
                    .foregroundStyle(ToaPalette.ink)
            }
            .tint(ToaPalette.brandGreen)
            .disabled(model.isBusy)
            Text(verbatim: "يحافظ على منع النوم ومراقبة الاتصال.")
                .font(DashboardFonts.secondary)
                .foregroundStyle(ToaPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
    }

    // MARK: - Confirmation overlay

    private func confirmationOverlay(for action: PendingAction) -> some View {
        ZStack {
            ToaPalette.ink.opacity(0.32).ignoresSafeArea()
            VStack(alignment: .leading, spacing: ToaLayout.Space.s3) {
                HStack(spacing: ToaLayout.Space.s2) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(ToaPalette.warning)
                    Text(verbatim: alertTitle(for: action))
                        .font(DashboardFonts.cardTitle)
                        .foregroundStyle(ToaPalette.brandGreen)
                }
                Text(verbatim: alertMessage(for: action))
                    .font(DashboardFonts.body)
                    .foregroundStyle(ToaPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: ToaLayout.Space.s2) {
                    Button("إلغاء") { pending = nil }
                        .buttonStyle(.toa(.secondary, small: true))
                    Spacer(minLength: 0)
                    Button("متابعة") { performPending(action) }
                        .buttonStyle(.toa(confirmKind(for: action), small: true))
                }
            }
            .padding(ToaLayout.Space.s4)
            .frame(width: 320, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: ToaLayout.Radius.card, style: .continuous).fill(ToaPalette.card))
            .overlay(RoundedRectangle(cornerRadius: ToaLayout.Radius.card, style: .continuous).strokeBorder(ToaPalette.gold, lineWidth: 1.5))
            .toaShadow(ToaShadow.level3)
        }
    }

    private func alertTitle(for action: PendingAction) -> String {
        switch action {
        case .openTunnel: return "تشغيل OpenTunnel؟"
        case .closeTunnel: return "إيقاف OpenTunnel؟"
        case .restartService: return "إعادة تشغيل خدمة الماك؟"
        case .prepareServe: return "تجهيز Tailscale Serve؟"
        }
    }

    private func alertMessage(for action: PendingAction) -> String {
        switch action {
        case .openTunnel, .closeTunnel, .restartService:
            return model.confirmRestartNotice
        case .prepareServe:
            return "يُعد Tailscale Serve مرة واحدة ليصل الجوال للماك عبر رابط HTTPS خاص."
        }
    }

    private func confirmKind(for action: PendingAction) -> ToaButtonKind {
        switch action {
        case .openTunnel, .restartService, .prepareServe: return .main
        case .closeTunnel: return .primary
        }
    }

    private func performPending(_ action: PendingAction) {
        pending = nil
        Task {
            switch action {
            case .openTunnel: await model.openTunnel()
            case .closeTunnel: await model.closeTunnel()
            case .restartService: await model.restartService()
            case .prepareServe: await model.prepareServe()
            }
        }
    }

    // MARK: - Helpers

    private func statusDot(_ color: Color) -> some View {
        Circle().fill(color).frame(width: 8, height: 8)
    }

    private var servicePort: Int {
        (try? ServiceConfigReader.read(fromFile: ServiceTool.configPath))?.port ?? ServiceTool.defaultPort
    }

    private var serviceText: String {
        switch model.serviceHealth {
        case .running(let version):
            return version.isEmpty ? "شغالة" : "شغالة — \(version)"
        case .unauthorized:
            return "كلمة سر الخدمة غير مطابقة"
        case .unreachable:
            return "متوقفة أو ما ترد"
        }
    }

    private var serviceColor: Color {
        switch model.serviceHealth {
        case .running: return ToaPalette.success
        case .unauthorized, .unreachable: return ToaPalette.error
        }
    }

    private func tailscaleText(_ info: TailscaleInfo) -> String {
        switch info.backend {
        case .running: return "شغال"
        case .stopped: return "متوقف"
        case .needsLogin: return "يحتاج تسجيل دخول"
        case .unknown(let value): return "حالة غير معروفة (\(value))"
        }
    }

    private func tailscaleColor(_ info: TailscaleInfo) -> Color {
        info.backend == .running ? ToaPalette.success : ToaPalette.warning
    }

    private func autoCloseTitle(_ minutes: Int) -> String {
        switch minutes {
        case 0: return "بدون قفل تلقائي"
        case 60: return "ساعة"
        case 240: return "4 ساعات"
        case 720: return "12 ساعة"
        default: return "\(minutes) دقيقة"
        }
    }

    private func copyText(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedNotice = "تم النسخ."
        noticeTask?.cancel()
        noticeTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if !Task.isCancelled { copiedNotice = nil }
        }
    }

    private var copyShortcutButton: some View {
        Button("") {
            if let url = model.phoneURL { copyText(url) }
        }
        .keyboardShortcut("c", modifiers: .command)
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
        .disabled(model.phoneURL == nil)
    }

    private func tickLoop() async {
        while !Task.isCancelled {
            now = Date()
            try? await Task.sleep(for: .seconds(1))
        }
    }
}

private struct DashboardCard<Content: View>: View {
    let title: String
    let icon: String
    var emphasized = false
    var fillsHeight = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: ToaLayout.Space.s2) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ToaPalette.goldInk)
                Text(verbatim: title)
                    .font(DashboardFonts.cardTitle)
                    .foregroundStyle(ToaPalette.brandGreen)
                Spacer(minLength: 0)
            }
            content()
            if fillsHeight { Spacer(minLength: 0) }
        }
        .padding(ToaLayout.Space.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(maxHeight: fillsHeight ? .infinity : nil, alignment: .topLeading)
        .toaCard()
        .overlay(
            RoundedRectangle(cornerRadius: ToaLayout.Radius.card, style: .continuous)
                .strokeBorder(emphasized ? ToaPalette.gold : .clear, lineWidth: emphasized ? 1.5 : 0)
        )
    }
}
