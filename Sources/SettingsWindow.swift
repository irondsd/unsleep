import AppKit

final class SettingsWindow: NSWindowController {
    private let phoneField = NSTextField()
    private let quietHoursEnabled = NSButton(checkboxWithTitle: "Enable Quiet Hours", target: nil, action: nil)
    private let startPicker = NSDatePicker()
    private let endPicker = NSDatePicker()
    private let phoneHint = NSTextField(labelWithString: "Use the same UUID as in nRF Connect. Leave blank to remove it.")
    private let quietHoursHint = NSTextField(labelWithString: "Unsleep pauses phone detection during these hours, local to your Mac.")
    private let onSave: (UUID?, QuietHours) -> Void

    // Use the same local time zone that AppKit uses to show the time fields.
    private let pickerCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }()

    init(phoneID: UUID?, quietHours: QuietHours, onSave: @escaping (UUID?, QuietHours) -> Void) {
        self.onSave = onSave
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 305),
            styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        super.init(window: window)
        window.title = "Unsleep Settings"
        window.isReleasedWhenClosed = false

        phoneField.stringValue = phoneID?.uuidString ?? ""
        phoneField.placeholderString = "128-bit Service UUID"
        phoneField.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        phoneField.setAccessibilityLabel("Phone ID")
        phoneField.cell?.usesSingleLineMode = true

        quietHoursEnabled.target = self
        quietHoursEnabled.action = #selector(updateTimePickers)
        quietHoursEnabled.state = quietHours.enabled ? .on : .off
        configure(startPicker, title: "Starts at", minute: quietHours.start)
        configure(endPicker, title: "Ends at", minute: quietHours.end)
        updateTimePickers()

        for hint in [phoneHint, quietHoursHint] { hint.textColor = .secondaryLabelColor }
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
            heading("Phone ID"), phoneField, phoneHint, divider,
            heading("Quiet Hours"), quietHoursEnabled, times, quietHoursHint, footer
        ])
        settings.orientation = .vertical
        settings.alignment = .leading
        settings.spacing = 8
        settings.setCustomSpacing(16, after: phoneHint)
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
            phoneField.widthAnchor.constraint(equalTo: settings.widthAnchor),
            divider.widthAnchor.constraint(equalTo: settings.widthAnchor),
            footer.widthAnchor.constraint(equalTo: settings.widthAnchor),
            buttons.topAnchor.constraint(equalTo: footer.topAnchor),
            buttons.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
            buttons.bottomAnchor.constraint(equalTo: footer.bottomAnchor)
        ])
        window.initialFirstResponder = phoneField
        window.defaultButtonCell = saveButton.cell as? NSButtonCell
        window.center()
    }

    required init?(coder: NSCoder) { nil }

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
        let input = phoneField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let phoneID = UUID(uuidString: input)
        guard input.isEmpty || phoneID != nil else {
            phoneHint.stringValue = "Enter a valid 128-bit UUID or leave the field blank."
            phoneHint.textColor = .systemRed
            window?.makeFirstResponder(phoneField)
            return
        }
        phoneHint.stringValue = "Use the same UUID as in nRF Connect. Leave blank to remove it."
        phoneHint.textColor = .secondaryLabelColor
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
        onSave(phoneID, quietHours)
        close()
    }
}
