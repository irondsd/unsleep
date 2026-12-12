import AppKit
import Foundation
import IOKit.pwr_mgt

final class Unsleep: NSObject, NSApplicationDelegate {
    private let defaults = UserDefaults.standard
    private let presence = PhonePresence()
    private var settingsWindow: SettingsWindow?
    private var quietHoursTimer: Timer?
    private var quietHoursActive = false
    private var mac = IdleSleepAssertion(type: kIOPMAssertionTypePreventUserIdleSystemSleep, name: "Unsleep: Keep Mac Awake")
    private var displays = IdleSleepAssertion(type: kIOPMAssertionTypePreventUserIdleDisplaySleep, name: "Unsleep: Keep Displays On")

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let status = NSMenuItem()
    private let keepMacAwake = NSMenuItem(title: "Keep Mac Awake", action: #selector(toggleMac), keyEquivalent: "")
    private let keepDisplaysOn = NSMenuItem(title: "Keep Displays On", action: #selector(toggleDisplays), keyEquivalent: "")

    private var phoneID: UUID? {
        defaults.string(forKey: "phoneID").flatMap(UUID.init(uuidString:))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = UnsleepMark.awayMenuImage
        statusItem.button?.setAccessibilityLabel("Unsleep")
        let menu = NSMenu()
        menu.addItem(status)
        menu.addItem(.separator())
        menu.addItem(keepMacAwake)
        menu.addItem(keepDisplaysOn)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Quit Unsleep", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        keepMacAwake.target = self
        keepDisplaysOn.target = self
        statusItem.menu = menu

        presence.onChange = { [weak self] in self?.refreshMenu() }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(willSleep(_:)), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(clockChanged(_:)), name: name, object: nil)
        }
        updateSchedule()
    }

    func applicationWillTerminate(_ notification: Notification) {
        quietHoursTimer?.invalidate()
        presence.suspend()
        mac.setActive(false)
        displays.setActive(false)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    @objc private func willSleep(_ notification: Notification) { presence.suspend() }

    @objc private func didWake(_ notification: Notification) {
        updateSchedule()
        presence.resume()
    }

    @objc private func clockChanged(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.updateSchedule() }
    }

    @objc private func toggleMac() { togglePreference("keepMacAwake") }
    @objc private func toggleDisplays() { togglePreference("keepDisplaysOn") }

    private func togglePreference(_ key: String) {
        defaults.set(!defaults.bool(forKey: key), forKey: key)
        applyPreferences()
    }

    private func applyPreferences() {
        let macEnabled = defaults.bool(forKey: "keepMacAwake")
        let displaysEnabled = defaults.bool(forKey: "keepDisplaysOn")
        quietHoursActive = QuietHours(defaults: defaults).contains(Date())
        let shouldScan = !quietHoursActive && (macEnabled || displaysEnabled)
        presence.watch(shouldScan ? phoneID : nil)
        refreshMenu()
    }

    private func updateSchedule() {
        quietHoursTimer?.invalidate()
        quietHoursTimer = nil
        applyPreferences()
        guard QuietHours(defaults: defaults).enabled,
              let minute = Calendar.autoupdatingCurrent.dateInterval(of: .minute, for: Date()) else { return }

        let timer = Timer(fire: minute.end, interval: 60, repeats: true) { [weak self] _ in
            self?.applyPreferences()
        }
        quietHoursTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func refreshMenu() {
        let macEnabled = defaults.bool(forKey: "keepMacAwake")
        let displaysEnabled = defaults.bool(forKey: "keepDisplaysOn")
        let nearby = !quietHoursActive && presence.status == .nearby
        statusItem.button?.image = nearby ? UnsleepMark.nearbyMenuImage : UnsleepMark.awayMenuImage
        let holdMac = macEnabled && nearby
        let holdDisplays = displaysEnabled && nearby
        mac.setActive(holdMac)
        displays.setActive(holdDisplays)

        keepMacAwake.state = macEnabled ? .on : .off
        keepDisplaysOn.state = displaysEnabled ? .on : .off
        if quietHoursActive {
            status.title = "Quiet Hours Active"
        } else {
            status.title = phoneID == nil ? "No phone paired" : presence.status.rawValue
        }
        if mac.isActive != holdMac || displays.isActive != holdDisplays {
            status.title = "Couldn't apply sleep controls"
        }
        statusItem.button?.toolTip = "Unsleep · \(status.title)"
    }

    @objc private func showSettings() {
        if settingsWindow?.window?.isVisible != true {
            settingsWindow = SettingsWindow(
                phoneConfigured: phoneID != nil, pairedName: defaults.string(forKey: "pairedPhoneName"),
                quietHours: QuietHours(defaults: defaults),
                onPair: { [weak self] id, name in
                    guard let self else { return }
                    self.defaults.set(id.uuidString, forKey: "phoneID")
                    self.defaults.set(name, forKey: "pairedPhoneName")
                    if self.defaults.object(forKey: "keepMacAwake") == nil,
                       self.defaults.object(forKey: "keepDisplaysOn") == nil {
                        self.defaults.set(true, forKey: "keepMacAwake")
                    }
                    self.applyPreferences()
                },
                onForget: { [weak self] in
                    guard let self else { return }
                    self.defaults.removeObject(forKey: "phoneID")
                    self.defaults.removeObject(forKey: "pairedPhoneName")
                    self.applyPreferences()
                },
                onSave: { [weak self] quietHours in
                    guard let self else { return }
                    quietHours.save(to: self.defaults)
                    self.updateSchedule()
                }
            )
        }
        if #available(macOS 14, *) { NSApp.activate() }
        else { NSApp.activate(ignoringOtherApps: true) }
        settingsWindow?.showWindow(nil)
        settingsWindow?.beginDiscovery()
    }
}

let app = NSApplication.shared
let delegate = Unsleep()
app.delegate = delegate
app.run()
