import AppKit

final class SettingsWindow: NSWindowController, NSWindowDelegate {
    private let pairing = PhonePairing()
    private let phoneHeading = NSTextField(labelWithString: "Nearby phones")
    private let phones = NSPopUpButton()
    private let pairButton = NSButton()
    private let forgetButton = NSButton()
    private let pairRow = NSStackView()
    private let pairingHint = NSTextField(wrappingLabelWithString: "Tap Pair with Mac in Unsleep on your phone.")
    private var discoveredPhones: [PhonePairing.Phone] = []
    private var phoneConfigured = false
    private let quietHoursEnabled = NSButton(checkboxWithTitle: "Enable Quiet Hours", target: nil, action: nil)
    private let startPicker = NSDatePicker()
    private let endPicker = NSDatePicker()
    private let quietHoursHint = NSTextField(labelWithString: "Unsleep pauses phone detection during these hours, local to your Mac.")
    private let onForget: () -> Void
    private let onSave: (QuietHours) -> Void

    // Use the same local time zone that AppKit uses to show the time fields.
    private let pickerCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }()

    init(phoneConfigured: Bool, pairedName: String?, quietHours: QuietHours,
         onPair: @escaping (UUID, String) -> Void, onForget: @escaping () -> Void,
         onSave: @escaping (QuietHours) -> Void) {
        self.onForget = onForget
        self.onSave = onSave
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 306),
            styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        super.init(window: window)
        window.title = "Unsleep Settings"
        window.isReleasedWhenClosed = false
        window.delegate = self

        phoneHeading.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        phones.setAccessibilityLabel("Nearby phones")
        phones.addItem(withTitle: "No phones found")
        phones.isEnabled = false
        pairButton.title = "Pair"
        pairButton.bezelStyle = .rounded
        pairButton.target = self
        pairButton.action = #selector(pairSelected)
        pairButton.isEnabled = false
        pairRow.addArrangedSubview(phones)
        pairRow.addArrangedSubview(pairButton)
        pairRow.spacing = 8
        phones.setContentHuggingPriority(.defaultLow, for: .horizontal)
        pairButton.setContentHuggingPriority(.required, for: .horizontal)
        pairingHint.textColor = .secondaryLabelColor
        pairing.onUpdate = { [weak self] phones, message, busy in self?.showPhones(phones, message: message, busy: busy) }
        pairing.onPair = { [weak self] id, name in
            onPair(id, name)
            self?.showConfiguredPhone(true, name: name)
            self?.pairing.stop()
        }
        forgetButton.title = "Forget Phone…"
        forgetButton.bezelStyle = .rounded
        forgetButton.target = self
        forgetButton.action = #selector(forgetPhone)

        quietHoursEnabled.target = self
        quietHoursEnabled.action = #selector(updateTimePickers)
        quietHoursEnabled.state = quietHours.enabled ? .on : .off
        configure(startPicker, title: "Starts at", minute: quietHours.start)
        configure(endPicker, title: "Ends at", minute: quietHours.end)
        updateTimePickers()

        quietHoursHint.textColor = .secondaryLabelColor
        let times = NSStackView(views: [timeInput("Starts at", picker: startPicker), timeInput("Ends at", picker: endPicker)])
        times.spacing = 32

        let saveButton = NSButton(title: "Save", target: self, action: #selector(save))
        saveButton.keyEquivalent = "\r"
        let cancelButton = NSButton(title: "Cancel", target: self, action: #selector(close))
        cancelButton.keyEquivalent = "\u{1b}"
        let buttons = NSStackView(views: [cancelButton, saveButton])
        buttons.spacing = 8
        buttons.translatesAutoresizingMaskIntoConstraints = false
        let footer = NSView()
        footer.addSubview(buttons)
        let divider = NSBox()
        divider.boxType = .separator

        let settings = NSStackView(views: [
            phoneHeading, pairRow, pairingHint, forgetButton, divider,
            heading("Quiet Hours"), quietHoursEnabled, times, quietHoursHint, footer
        ])
        settings.orientation = .vertical
        settings.alignment = .leading
        settings.spacing = 8
        settings.setCustomSpacing(18, after: pairingHint)
        settings.setCustomSpacing(18, after: forgetButton)
        settings.setCustomSpacing(16, after: divider)
        settings.setCustomSpacing(18, after: quietHoursHint)
        settings.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        window.contentView = content
        content.addSubview(settings)
        NSLayoutConstraint.activate([
            settings.topAnchor.constraint(equalTo: content.topAnchor, constant: 22),
            settings.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            settings.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            pairRow.widthAnchor.constraint(equalTo: settings.widthAnchor),
            pairingHint.widthAnchor.constraint(equalTo: settings.widthAnchor),
            divider.widthAnchor.constraint(equalTo: settings.widthAnchor),
            footer.widthAnchor.constraint(equalTo: settings.widthAnchor),
            buttons.topAnchor.constraint(equalTo: footer.topAnchor),
            buttons.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
            buttons.bottomAnchor.constraint(equalTo: footer.bottomAnchor)
        ])
        window.defaultButtonCell = saveButton.cell as? NSButtonCell
        showConfiguredPhone(phoneConfigured, name: pairedName)
        window.center()
    }

    required init?(coder: NSCoder) { nil }

    func beginDiscovery() {
        if !phoneConfigured { pairing.start() }
    }

    func windowWillClose(_ notification: Notification) { pairing.stop() }

    private func showConfiguredPhone(_ configured: Bool, name: String? = nil) {
        phoneConfigured = configured
        phoneHeading.stringValue = configured
            ? (name.map { "Paired with \($0)" } ?? "Phone configured manually")
            : "Nearby phones"
        pairRow.isHidden = configured
        pairingHint.isHidden = configured
        forgetButton.isHidden = !configured
    }

    @objc private func forgetPhone() {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "Forget this phone?"
        alert.informativeText = "Unsleep will stop using this phone to keep your Mac awake. To pair again, also forget this Mac in Unsleep on the phone."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Forget Phone")
        alert.buttons[1].hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertSecondButtonReturn else { return }
            self.onForget()
            self.showPhones([], message: "Tap Pair with Mac in Unsleep on your phone.", busy: false)
            self.showConfiguredPhone(false)
            self.beginDiscovery()
        }
    }

    private func showPhones(_ found: [PhonePairing.Phone], message: String, busy: Bool) {
        if found != discoveredPhones {
            let selected = phones.selectedItem?.representedObject as? String
            discoveredPhones = found
            phones.removeAllItems()
            if found.isEmpty { phones.addItem(withTitle: "No phones found") }
            for (index, phone) in found.enumerated() {
                let duplicateName = found.filter { $0.name == phone.name }.count > 1
                phones.addItem(withTitle: duplicateName ? "\(phone.name) (\(index + 1))" : phone.name)
                phones.lastItem?.representedObject = phone.id.uuidString
            }
            if let selected, let index = found.firstIndex(where: { $0.id.uuidString == selected }) {
                phones.selectItem(at: index)
            }
        }
        phones.isEnabled = !found.isEmpty && !busy
        pairButton.isEnabled = !found.isEmpty && !busy
        pairingHint.stringValue = message
    }

    @objc private func pairSelected() {
        guard let selected = phones.selectedItem?.representedObject as? String,
              let id = UUID(uuidString: selected) else { return }
        pairing.pair(id)
    }

    private func heading(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        return label
    }

    private func configure(_ picker: NSDatePicker, title: String, minute: Int) {
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .hourMinute
        picker.calendar = pickerCalendar
        picker.timeZone = pickerCalendar.timeZone
        picker.dateValue = pickerCalendar.date(from: DateComponents(
            year: 2025, month: 1, day: 15, hour: minute / 60, minute: minute % 60
        )) ?? Date()
        picker.setAccessibilityLabel(title)
    }

    private func timeInput(_ title: String, picker: NSDatePicker) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        let row = NSStackView(views: [label, picker])
        row.spacing = 8
        row.alignment = .firstBaseline
        return row
    }

    @objc private func updateTimePickers() {
        let enabled = quietHoursEnabled.state == .on
        startPicker.isEnabled = enabled
        endPicker.isEnabled = enabled
    }

    @objc private func save() {
        guard window?.makeFirstResponder(nil) == true else { return }
        let quietHours = QuietHours(
            enabled: quietHoursEnabled.state == .on,
            start: QuietHours.minuteOfDay(for: startPicker.dateValue, calendar: pickerCalendar),
            end: QuietHours.minuteOfDay(for: endPicker.dateValue, calendar: pickerCalendar)
        )
        guard !quietHours.enabled || quietHours.start != quietHours.end else {
            quietHoursHint.stringValue = "Choose different start and end times."
            quietHoursHint.textColor = .systemRed
            window?.makeFirstResponder(endPicker)
            return
        }
        onSave(quietHours)
        close()
    }
}
