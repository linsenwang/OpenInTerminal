//
//  AdvancedPreferencesViewController.swift
//  OpenInTerminal
//
//  Created by Jianing Wang on 2019/5/5.
//  Copyright © 2019 Jianing Wang. All rights reserved.
//

import Cocoa
import OpenInTerminalCore
import ServiceManagement
import ShortcutRecorder

class AdvancedPreferencesViewController: PreferencesViewController {
    
    @IBOutlet weak var defaultTerminalShortcut: RecorderControl!
    @IBOutlet weak var defaultEditorShortcut: RecorderControl!
    @IBOutlet weak var copyPathShortcut: RecorderControl!
    @IBOutlet weak var finderOnlyCheckbox: NSButton!
    @IBOutlet private weak var excludedAppsView: NSView!
    @IBOutlet weak var resetPreferencesButton: NSButton!

    private let excludedAppsTable = NSTableView()
    private let emptyExcludedAppsLabel = NSTextField(labelWithString:
        NSLocalizedString("pref.shortcuts_no_excluded_apps", comment: "No apps selected")
    )
    private var displayedExcludedApps: [String] = []
    private lazy var removeExcludedAppButton = NSButton(
        title: "−", target: self, action: #selector(removeExcludedApp(_:))
    )
    private var excludedApps: [String] {
        get { Defaults.stringArray(forKey: Constants.Key.shortcutExcludedApps) ?? [] }
        set { Defaults.set(newValue, forKey: Constants.Key.shortcutExcludedApps) }
    }
    private var selectedExcludedApp: String? {
        let row = excludedAppsTable.selectedRow
        return displayedExcludedApps.indices.contains(row) ? displayedExcludedApps[row] : nil
    }
    
    // MARK: Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        defaultTerminalShortcut.bind(.value, to: Defaults, withKeyPath: Constants.Key.defaultTerminalShortcut)
        defaultEditorShortcut.bind(.value, to: Defaults, withKeyPath: Constants.Key.defaultEditorShortcut)
        copyPathShortcut.bind(.value, to: Defaults, withKeyPath: Constants.Key.copyPathShortcut)
        finderOnlyCheckbox.bind(.value, to: Defaults, withKeyPath: Constants.Key.onlyActivateShortcutsInFinder)
        // set the localized title programmatically so it follows the app language
        finderOnlyCheckbox.title = NSLocalizedString("pref.shortcuts_finder_only",
                                                     comment: "Only activate shortcuts in Finder")
        configureExcludedAppsList()
        reloadExcludedApps()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        reloadExcludedApps(selecting: selectedExcludedApp)
    }

    private func configureExcludedAppsList() {
        let title = NSLocalizedString("pref.shortcuts_excluded_apps", comment: "Disable shortcuts in these apps")
        let label = NSTextField(labelWithString: title)
        label.translatesAutoresizingMaskIntoConstraints = false
        excludedAppsView.addSubview(label)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("ExcludedApp"))
        column.resizingMask = .autoresizingMask
        excludedAppsTable.addTableColumn(column)
        excludedAppsTable.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        excludedAppsTable.headerView = nil
        excludedAppsTable.rowHeight = 24
        excludedAppsTable.intercellSpacing = .zero
        excludedAppsTable.usesAlternatingRowBackgroundColors = true
        excludedAppsTable.autoresizingMask = [.width]
        excludedAppsTable.setAccessibilityLabel(title)
        if #available(macOS 11, *) {
            excludedAppsTable.style = .fullWidth
        }
        excludedAppsTable.dataSource = self
        excludedAppsTable.delegate = self

        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.documentView = excludedAppsTable

        let addButton = NSButton(title: "+", target: self, action: #selector(addExcludedApps(_:)))
        addButton.toolTip = NSLocalizedString("pref.shortcuts_add_apps", comment: "Add Apps")
        addButton.setAccessibilityLabel(addButton.toolTip)
        removeExcludedAppButton.toolTip = NSLocalizedString("pref.shortcuts_remove_app", comment: "Remove selected app")
        removeExcludedAppButton.setAccessibilityLabel(removeExcludedAppButton.toolTip)
        for button in [addButton, removeExcludedAppButton] {
            button.bezelStyle = .smallSquare
            button.isBordered = false
            button.font = .systemFont(ofSize: 16, weight: .medium)
            button.widthAnchor.constraint(equalToConstant: 30).isActive = true
        }

        let buttons = NSStackView(views: [addButton, removeExcludedAppButton])
        buttons.translatesAutoresizingMaskIntoConstraints = false
        buttons.alignment = .centerY
        buttons.spacing = 0

        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false

        let listBox = NSBox()
        listBox.boxType = .custom
        listBox.borderType = .lineBorder
        listBox.borderWidth = 1
        listBox.borderColor = .gridColor
        listBox.cornerRadius = 6
        listBox.fillColor = .windowBackgroundColor
        listBox.contentViewMargins = .zero
        listBox.translatesAutoresizingMaskIntoConstraints = false
        excludedAppsView.addSubview(listBox)
        let content = NSView()
        listBox.contentView = content
        content.addSubview(scrollView)
        content.addSubview(separator)
        content.addSubview(buttons)
        emptyExcludedAppsLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyExcludedAppsLabel.textColor = .secondaryLabelColor
        content.addSubview(emptyExcludedAppsLabel)

        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: excludedAppsView.topAnchor),
            label.leadingAnchor.constraint(equalTo: excludedAppsView.leadingAnchor),
            label.trailingAnchor.constraint(lessThanOrEqualTo: excludedAppsView.trailingAnchor),
            listBox.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 5),
            listBox.leadingAnchor.constraint(equalTo: excludedAppsView.leadingAnchor),
            listBox.trailingAnchor.constraint(equalTo: excludedAppsView.trailingAnchor),
            listBox.bottomAnchor.constraint(equalTo: excludedAppsView.bottomAnchor),
            scrollView.topAnchor.constraint(equalTo: content.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            separator.topAnchor.constraint(equalTo: scrollView.bottomAnchor),
            separator.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            separator.heightAnchor.constraint(equalToConstant: 1),
            separator.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -26),
            buttons.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 3),
            buttons.centerYAnchor.constraint(equalTo: content.bottomAnchor, constant: -13),
            emptyExcludedAppsLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyExcludedAppsLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor)
        ])
    }

    private func reloadExcludedApps(selecting selectedID: String? = nil) {
        displayedExcludedApps = excludedApps
        excludedAppsTable.reloadData()
        if let index = displayedExcludedApps.firstIndex(where: { $0 == selectedID }) {
            excludedAppsTable.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            excludedAppsTable.scrollRowToVisible(index)
        } else {
            excludedAppsTable.deselectAll(nil)
        }
        emptyExcludedAppsLabel.isHidden = !displayedExcludedApps.isEmpty
        removeExcludedAppButton.isEnabled = selectedExcludedApp != nil
    }

    @objc private func addExcludedApps(_ sender: NSButton) {
        guard let window = view.window else { return }
        let panel = NSOpenPanel()
        panel.directoryURL = FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask).first
        panel.allowedFileTypes = ["app"]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = NSLocalizedString("pref.shortcuts_add_apps", comment: "Add Apps")
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let self = self else { return }
            var identifiers = self.excludedApps
            for url in panel.urls {
                guard let identifier = Bundle(url: url)?.bundleIdentifier,
                      !identifiers.contains(where: { $0.caseInsensitiveCompare(identifier) == .orderedSame }) else { continue }
                identifiers.append(identifier)
            }
            self.excludedApps = identifiers
            self.reloadExcludedApps(selecting: identifiers.last)
        }
    }

    @objc private func removeExcludedApp(_ sender: NSButton) {
        guard let identifier = selectedExcludedApp else { return }
        excludedApps = excludedApps.filter { $0 != identifier }
        reloadExcludedApps()
    }
    
    
    // MARK: Button Actions
    
    @IBAction func resetPreferencesButtonClicked(_ sender: NSButton) {
        let alert = NSAlert()
        
        alert.messageText = NSLocalizedString("alert.reset_preferences_title", comment: "Reset User Preferences?")
        alert.informativeText = NSLocalizedString("alert.reset_preferences_description", comment: "⚠️ Note that this will reset all user preferences")
        
        // Add button and avoid the focus ring
        let cancelString = NSLocalizedString("general.cancel", comment: "Cancel")
        alert.addButton(withTitle: cancelString).refusesFirstResponder = true
        
        let yesString = NSLocalizedString("general.yes", comment: "Yes")
        alert.addButton(withTitle: yesString).refusesFirstResponder = true
        
        let modalResult = alert.runModal()
        
        switch modalResult {
        case .alertFirstButtonReturn:
            print("Cancel Resetting User Preferences")
        case .alertSecondButtonReturn:
            logw("Reset User Preferences")
            SMLoginItemSetEnabled(Constants.Id.LauncherApp as CFString, false)
            DefaultsManager.shared.removeAllUserDefaults()
            DefaultsManager.shared.firstSetup()
            reloadExcludedApps()
            let appDelegate = NSApplication.shared.delegate as! AppDelegate
            appDelegate.setStatusToggle()
        default:
            print("Cancel Resetting User Preferences")
        }
    }
    
    @IBAction func quitButtonClicked(_ sender: NSButton) {
        LaunchNotifier.postNotification(.terminateApp, object: Bundle.main.bundleIdentifier!)
        NSApp.terminate(self)
    }
    
}

extension AdvancedPreferencesViewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        displayedExcludedApps.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let cellIdentifier = tableColumn?.identifier else { return nil }
        let identifier = displayedExcludedApps[row]
        let workspace = NSWorkspace.shared
        let url = workspace.urlForApplication(withBundleIdentifier: identifier)
        let bundle = url.flatMap { Bundle(url: $0) }
        let name = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url?.deletingPathExtension().lastPathComponent
            ?? identifier
        let cell = tableView.makeView(withIdentifier: cellIdentifier, owner: self) as? NSTableCellView
            ?? makeExcludedAppCell(identifier: cellIdentifier)
        cell.imageView?.image = url.map { workspace.icon(forFile: $0.path) }
        cell.textField?.stringValue = name
        cell.toolTip = name
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        removeExcludedAppButton.isEnabled = selectedExcludedApp != nil
    }

    private func makeExcludedAppCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier
        let icon = NSImageView()
        let name = NSTextField(labelWithString: "")
        name.lineBreakMode = .byTruncatingTail
        icon.translatesAutoresizingMaskIntoConstraints = false
        name.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(icon)
        cell.addSubview(name)
        cell.imageView = icon
        cell.textField = name
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 7),
            icon.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 16),
            icon.heightAnchor.constraint(equalTo: icon.widthAnchor),
            name.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 7),
            name.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -7),
            name.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }
}
