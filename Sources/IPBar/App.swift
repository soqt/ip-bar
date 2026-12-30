import AppKit
import Network
import ServiceManagement

extension Indicator.Mark {
    @MainActor var icon: NSImage {
        let color: NSColor = switch self {
        case .red: .systemRed
        case .green: .systemGreen
        case .orange: .systemOrange
        case .gray: .systemGray
        }
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 3, dy: 3)).fill()
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = rawValue
        return image
    }
}

@main
@MainActor
final class IPBar: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static func main() {
        if CommandLine.arguments.contains("--enable-login") {
            let language = Language.current
            let service = SMAppService.mainApp
            do {
                if service.status == .notRegistered || service.status == .notFound { try service.register() }
                guard service.status == .enabled else {
                    print(language("Open at Login is disabled (status \(service.status.rawValue))", "登录项未启用，状态码 \(service.status.rawValue)"))
                    exit(EXIT_FAILURE)
                }
                print(language("Open at Login is enabled", "登录时自动启动已启用"))
            } catch {
                print(error)
                exit(EXIT_FAILURE)
            }
            return
        }
        let app = NSApplication.shared
        let delegate = IPBar()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    private var language = Language.current
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let monitor = NWPathMonitor()
    private var timer: Timer?
    private var task: Task<Void, Never>?
    private var reading: Reading?
    private let radar = Radar()
    private var traffic: TrafficShare?
    private var loadingTraffic = false
    private var checkedAt: Date?
    private var failure: String?
    private let loginItem = NSMenuItem(title: "", action: #selector(toggleLogin), keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        status.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        status.menu = NSMenu()
        status.menu?.delegate = self
        loginItem.target = self
        status.menu?.autoenablesItems = false
        render()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(networkChanged), name: NSWorkspace.didWakeNotification, object: nil
        )
        // The monitor also delivers the initial network state at launch.
        monitor.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor in self?.networkChanged() }
        }
        monitor.start(queue: DispatchQueue(label: "IPBar.network"))
        let timer = Timer(timeInterval: 300, target: self, selector: #selector(periodicRefresh),
                          userInfo: nil, repeats: true)
        timer.tolerance = 15
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc private func networkChanged() {
        reading = nil
        checkedAt = nil
        refresh(debounce: true)
    }

    @objc private func periodicRefresh() {
        if task == nil { refresh() }
    }

    @objc private func refreshNow() { refresh() }

    private func refresh(debounce: Bool = false) {
        task?.cancel()
        loadingTraffic = false
        traffic = nil
        failure = nil
        task = Task {
            if debounce {
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled else { return }
            }
            do {
                let lookup = Lookup(language: language)
                async let classification = lookup.classification()
                var result = try await lookup.run()
                guard !Task.isCancelled else { return }
                reading = result
                checkedAt = Date()
                render()
                let details = await classification
                guard !Task.isCancelled else { return }
                result.attach(details)
                reading = result
                if Radar.isConfigured, let asn = result.asn {
                    loadingTraffic = true
                    render()
                    let share = await radar.traffic(for: asn)
                    guard !Task.isCancelled else { return }
                    traffic = share
                    loadingTraffic = false
                }
            } catch {
                guard !Task.isCancelled else { return }
                reading = nil
                checkedAt = nil
                failure = monitor.currentPath.status == .unsatisfied ? language("Offline", "网络未连接") : language("IP lookup failed", "IP 查询失败")
            }
            task = nil
            render()
            if CommandLine.arguments.contains("--check") {
                print(status.button?.title ?? language("Missing menu bar title", "无菜单栏标题"))
                print(language("Open at Login enabled = \(SMAppService.mainApp.status == .enabled)", "自动启动已启用：\(SMAppService.mainApp.status == .enabled)"))
                for item in status.menu?.items ?? [] where !item.isSeparatorItem {
                    let mark = item.image?.accessibilityDescription.flatMap(Indicator.Mark.init(rawValue:))
                    print((mark.map { "[\($0.rawValue)] " } ?? "") + item.title)
                }
                guard let button = status.button, status.isVisible, !button.isHidden,
                      button.window?.isVisible == true, let reading, reading.title == button.title else {
                    exit(EXIT_FAILURE)
                }
                NSApp.terminate(nil)
            }
        }
        render()
    }

    private func render() {
        let checkingIP = task != nil && !loadingTraffic
        let title = reading.map { $0.title + (checkingIP ? " ↻" : "") } ?? failure ?? language("Checking IP…", "正在检测 IP…")
        status.button?.title = title
        status.button?.setAccessibilityLabel(language("Public IP, ", "公网 IP，") + title)
        status.button?.toolTip = reading.map {
            let summary = [$0.asn, $0.isp].compactMap { $0 }.joined(separator: " · ")
            return [$0.ip, $0.location, summary, checkingIP ? "" : language("Data center　\($0.dataCenter.text)", "数据中心　\($0.dataCenter.text)")]
                .filter { !$0.isEmpty }.joined(separator: "\n")
        } ?? title
        guard let menu = status.menu else { return }
        menu.removeAllItems()
        func item(_ title: String, _ symbol: String, action: Selector? = nil, key: String = "") {
            let row = NSMenuItem(title: title, action: action, keyEquivalent: key)
            row.target = self
            row.isEnabled = action != nil
            row.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            menu.addItem(row)
        }
        func detail(_ label: String, _ value: String?, _ symbol: String) {
            guard let value else { return }
            item("\(label)　\(value)", symbol, action: #selector(copyDetail(_:)))
            menu.items.last?.representedObject = value
            menu.items.last?.toolTip = language("Click to copy \(label)", "点击复制\(label)")
        }
        func indicator(_ label: String, _ result: Indicator) {
            let state = checkingIP ? Indicator.checking(language) : result
            let row = NSMenuItem(title: "\(label)　\(state.text)", action: #selector(copyDetail(_:)), keyEquivalent: "")
            row.image = state.mark.icon
            row.target = self
            row.isEnabled = !checkingIP
            row.representedObject = state.text
            row.toolTip = checkingIP ? nil : language("Click to copy \(label)", "点击复制\(label)")
            menu.addItem(row)
        }
        if let reading, let checkedAt {
            menu.addItem(.sectionHeader(title: reading.ip.contains(":") ? language("Public IPv6", "公网 IPv6") : language("Public IPv4", "公网 IPv4")))
            item(language("Copy \(reading.ip)", "复制 \(reading.ip)"), "doc.on.doc", action: #selector(copyIP), key: "c")
            item(reading.location, "mappin.and.ellipse")
            let time = checkedAt.formatted(.dateTime.hour().minute().second().locale(language.locale))
            let sources = reading.source + (reading.classification == nil ? "" : " + IPQuery")
            item("\(time) · \(sources)", "clock")
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: language("Network details", "网络属性")))
            indicator(language("IP type", "IP 类型"), reading.ipType)
            indicator(language("Data center", "数据中心"), reading.dataCenter)
            indicator(language("Proxy check", "代理检测"), reading.classification?.risk?.proxyIndicator(in: language) ?? .unknown(language))
            menu.addItem(.separator())
            if let asn = reading.asn {
                detail("ASN", asn, "number")
                if let traffic {
                    detail(language("Last 7 days", "近 7 天"), traffic.title, "chart.pie")
                    menu.items.last?.toolTip = language("Cloudflare Radar · HTTP requests from \(asn) over the last 7 days. Click to copy.", "Cloudflare Radar · \(asn) 近 7 天 HTTP 请求占比，点击复制")
                } else if Radar.isConfigured {
                    item(task == nil ? language("Human / Bot　Unavailable", "Human / Bot　暂无数据") : language("Human / Bot　Loading…", "Human / Bot　查询中…"), "chart.pie")
                }
            } else {
                item(language("ASN　Unknown", "ASN　未知"), "number")
            }
            detail(language("AS type", "AS 类型"), reading.networkLabel, "network")
            detail(reading.organization == reading.isp ? language("ISP & organization", "运营商及组织") : language("ISP", "运营商"), reading.isp, "building.2")
            if reading.organization != reading.isp {
                detail(language("Organization", "所属组织"), reading.organization, "building")
            }
            detail(language("Domain", "关联域名"), reading.domain, "globe")
            detail(language("Registry", "注册机构"), reading.registry, "list.bullet.rectangle")
        } else {
            item(title, failure == nil ? "network" : "exclamationmark.triangle")
        }
        menu.addItem(.separator())
        if task == nil {
            item(language("Refresh Now", "立即重测"), "arrow.clockwise", action: #selector(refreshNow), key: "r")
        } else if reading != nil {
            item(language("Refreshing…", "正在重测…"), "arrow.clockwise")
        }
        let languageItem = NSMenuItem(title: language("Language", "语言"), action: nil, keyEquivalent: "")
        languageItem.image = NSImage(systemSymbolName: "character.bubble", accessibilityDescription: nil)
        let choices = NSMenu()
        for choice in Language.allCases {
            let row = NSMenuItem(title: choice.displayName, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            row.target = self
            row.representedObject = choice.rawValue
            row.state = choice == language ? .on : .off
            choices.addItem(row)
        }
        languageItem.submenu = choices
        menu.addItem(languageItem)
        updateLoginItem()
        menu.addItem(loginItem)
        item(language("Quit IP Bar", "退出 IP Bar"), "power", action: #selector(quit), key: "q")
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let choice = Language(rawValue: id), choice != language else { return }
        language = choice
        UserDefaults.standard.set(id, forKey: Language.preferenceKey)
        reading = nil
        checkedAt = nil
        refresh()
    }

    func menuNeedsUpdate(_ menu: NSMenu) { updateLoginItem() }

    private func updateLoginItem() {
        let state = SMAppService.mainApp.status
        loginItem.state = state == .enabled ? .on : .off
        loginItem.title = state == .requiresApproval ? language("Allow Login in System Settings…", "在系统设置中允许自动启动…") : language("Open at Login", "登录时自动启动")
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = language("Couldn’t update Open at Login", "无法更改登录项")
            alert.runModal()
        }
    }

    @objc private func copyIP() { copy(reading?.ip) }

    @objc private func copyDetail(_ sender: NSMenuItem) {
        copy(sender.representedObject as? String)
    }

    private func copy(_ value: String?) {
        guard let value else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
