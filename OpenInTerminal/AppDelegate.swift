//
//  AppDelegate.swift
//  OpenInTerminal
//
//  Created by Cameron Ingham on 4/17/19.
//  Copyright © 2019 Jianing Wang. All rights reserved.
//

import Cocoa
import OpenInTerminalCore
import ShortcutRecorder

@NSApplicationMain
class AppDelegate: NSObject, NSApplicationDelegate {
    
    // MARK: - Properties
    
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    
    @IBOutlet weak var statusBarMenu: NSMenu!
    
    private let shortcutCommands = [
        (Constants.Key.defaultTerminalShortcut, #selector(openDefaultTerminal)),
        (Constants.Key.defaultEditorShortcut, #selector(openDefaultEditor)),
        (Constants.Key.copyPathShortcut, #selector(copyPathToClipboard))
    ]
    private var shortcutSettingsKeys: [String] {
        shortcutCommands.map(\.0) + [Constants.Key.onlyActivateShortcutsInFinder, Constants.Key.shortcutExcludedApps]
    }
    private var registeredShortcutActions: [String: ShortcutAction] = [:]
    
    // MARK: - Lifecycle
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        DefaultsManager.shared.firstSetup()
        addObserver()
        terminateOpenInTerminalHelper()
        setStatusItemIcon()
        setStatusItemVisible()
        setStatusToggle()
        
        logw("")
        logw("App launched")
        logw("macOS \(ProcessInfo().operatingSystemVersionString)")
        logw("OpenInTerminal Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
        
        updateShortcutRegistration()
        
        do {
            // check scripts and install them if needed
            try checkScripts()
        } catch {
            logw(error.localizedDescription)
        }
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        NSStatusBar.system.removeStatusItem(statusItem)
        
        removeObserver()
        logw("App terminated")
    }
    
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            showPreferencesWindow()
        }
        return true
    }
    
    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey : Any]?, context: UnsafeMutableRawPointer?) {
        if let keyPath = keyPath, shortcutSettingsKeys.contains(keyPath) {
            updateShortcutRegistration()
            return
        }
        
        super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
    }
    
}

extension AppDelegate {
    
    // MARK: - Status Bar Item
    
    func setStatusItemIcon() {
        let icon = NSImage(assetIdentifier: .StatusBarIcon)
        icon.isTemplate = true // Support Dark Mode
        DispatchQueue.main.async {
            self.statusItem.button?.image = icon
        }
    }
    
    func setStatusItemVisible() {
        let isHideStatusItem = DefaultsManager.shared.isHideStatusItem
        statusItem.isVisible = !isHideStatusItem
    }
    
    func setStatusToggle() {
        let isQuickToogle = DefaultsManager.shared.isQuickToggle
        if isQuickToogle {
            statusItem.menu = nil
            if let button = statusItem.button {
                button.action = #selector(statusBarButtonClicked)
                button.sendAction(on: [.leftMouseUp, .leftMouseDown,
                                       .rightMouseUp, .rightMouseDown])
            }
        } else {
            statusItem.menu = statusBarMenu
        }
    }
    
    @objc func statusBarButtonClicked(sender: NSStatusBarButton) {
        let event = NSApp.currentEvent!
        if event.type == .rightMouseDown || event.type == .rightMouseUp
            || event.modifierFlags.contains(.control)
        {
            statusItem.menu = statusBarMenu
            statusItem.button?.performClick(self)
            statusItem.menu = nil
        } else if event.type == .leftMouseUp {
            if let quickToggleType = DefaultsManager.shared.quickToggleType {
                switch quickToggleType {
                case .openWithDefaultTerminal:
                    openDefaultTerminal()
                case .openWithDefaultEditor:
                    openDefaultEditor()
                case .copyPathToClipboard:
                    copyPathToClipboard()
                }
            }
        }
    }
    
    func terminateOpenInTerminalHelper() {
        let isRunning = NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == Constants.Id.LauncherApp
        }
        
        if isRunning {
            LaunchNotifier.postNotification(.terminateApp, object: Bundle.main.bundleIdentifier!)
        }
    }
    
    func showPreferencesWindow() {
        NSApp.setActivationPolicy(.regular) // show icon in Dock
        let preferencesWindowController: PreferencesWindowController = {
            let storyboard = NSStoryboard(storyboardIdentifier: .Preferences)
            let windowController = storyboard.instantiateInitialController() as? PreferencesWindowController ?? PreferencesWindowController()
            return windowController
        }()
        preferencesWindowController.window?.delegate = self
        NSApp.activate(ignoringOtherApps: true)
        preferencesWindowController.showWindow(self)
        preferencesWindowController.window?.makeKeyAndOrderFront(self)
    }
    
    // MARK: - Notification
    
    func addObserver() {
        OpenNotifier.addObserver(observer: self,
                                 selector: #selector(openDefaultTerminal),
                                 notification: .openDefaultTerminal)
        OpenNotifier.addObserver(observer: self,
                                 selector: #selector(openDefaultEditor),
                                 notification: .openDefaultEditor)
        OpenNotifier.addObserver(observer: self,
                                 selector: #selector(copyPathToClipboard),
                                 notification: .copyPathToClipboard)
        
        for key in shortcutSettingsKeys {
            Defaults.addObserver(self, forKeyPath: key, options: .new, context: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, 
                                                          selector: #selector(activeAppDidChange), 
                                                          name: NSWorkspace.didActivateApplicationNotification, 
                                                          object: nil)
    }
    
    func removeObserver() {
        OpenNotifier.removeObserver(observer: self, notification: .openDefaultTerminal)
        OpenNotifier.removeObserver(observer: self, notification: .openDefaultEditor)
        OpenNotifier.removeObserver(observer: self, notification: .copyPathToClipboard)
        
        for key in shortcutSettingsKeys {
            Defaults.removeObserver(self, forKeyPath: key)
        }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
    
    @objc func activeAppDidChange(_ notification: Notification) {
        updateShortcutRegistration()
    }
    
    // MARK: Notification Actions
    
    @objc func openDefaultTerminal() {
        var defaultTerminal: App
        if let terminal = DefaultsManager.shared.defaultTerminal {
            defaultTerminal = terminal
        } else {
            // if there is no defualt terminal, then pick one
            guard let selectedTerminal = AppManager.shared.pickTerminalAlert() else {
                return
            }
            DefaultsManager.shared.defaultTerminal = selectedTerminal
            defaultTerminal = selectedTerminal
        }
        do {
            try defaultTerminal.openOutsideSandbox()
        } catch {
            logw("\(error)")
        }
    }
    
    @objc func openDefaultEditor() {
        var defaultEditor: App
        if let editor = DefaultsManager.shared.defaultEditor {
            defaultEditor = editor
        } else {
            // if there is no defualt editor, then pick one
            guard let selectedEditor = AppManager.shared.pickEditorAlert() else {
                return
            }
            DefaultsManager.shared.defaultEditor = selectedEditor
            defaultEditor = selectedEditor
        }
        do {
            try defaultEditor.openOutsideSandbox()
        } catch {
            logw("\(error)")
        }
    }
    
    @objc func copyPathToClipboard() {
        do {
            var urls = try FinderManager.shared.getFullUrlsToFrontFinderWindowOrSelectedFile()
            if urls.count == 0 {
                // No Finder window and no file selected.
                let homePath = NSHomeDirectory()
                guard let homeUrl = URL(string: homePath) else { return }
                urls.append(homeUrl.appendingPathComponent("Desktop"))
            }
            let paths = urls.map { $0.path }
            let pathString = paths.joined(separator: "\n")
            // Set string
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(pathString, forType: .string)
        } catch {
            logw(error.localizedDescription)
        }
    }
    
//    func writeimage() {
//        SupportedApps.allCases.forEach {
//            let path = "/Applications/\($0.name).app"
//            guard FileManager.default.fileExists(atPath: path) else { return }
//
//            let desktopURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
//            let destinationURL = desktopURL.appendingPathComponent("\($0.name).png")
//            let icon = AppManager.getApplicationIcon(from: path)
//
//            guard let tiffRepresentation = icon.tiffRepresentation,
//                  let bitmapImage = NSBitmapImageRep(data: tiffRepresentation) else { return }
//            let pngData = bitmapImage.representation(using: .png, properties: [:])
//            do {
//                try pngData?.write(to: destinationURL, options: .atomic)
//            } catch {
//                print("\($0.name)")
//                print(error)
//            }
//        }
//    }
}

extension AppDelegate {
    
    // MARK: - Global Shortcuts
    
    func updateShortcutRegistration() {
        let frontmostID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier?.lowercased()
        let excludedApps = Defaults.stringArray(forKey: Constants.Key.shortcutExcludedApps) ?? []
        let isExcluded = excludedApps.contains { $0.lowercased() == frontmostID }
        let isOutsideFinder = DefaultsManager.shared.shouldOnlyActivateShortcutsInFinder && frontmostID != "com.apple.finder"
        let canRegister = !isExcluded && !isOutsideFinder
        let monitor = GlobalShortcutMonitor.shared

        for (key, selector) in shortcutCommands {
            let shortcut = canRegister ? configuredShortcut(forKey: key) : nil
            let currentAction = registeredShortcutActions[key]
            guard shortcut != currentAction?.shortcut else { continue }
            if let currentAction = registeredShortcutActions.removeValue(forKey: key) {
                monitor.removeAction(currentAction, forKeyEvent: .down)
            }
            if let shortcut = shortcut {
                let action = ShortcutAction(shortcut: shortcut, target: self, action: selector, tag: 0)
                monitor.addAction(action, forKeyEvent: .down)
                registeredShortcutActions[key] = action
            }
        }
    }

    private func configuredShortcut(forKey key: String) -> Shortcut? {
        if let dictionary = Defaults.dictionary(forKey: key) {
            return Shortcut(dictionary: dictionary)
        }
        if let data = Defaults.data(forKey: key) {
            return try? NSKeyedUnarchiver.unarchivedObject(ofClass: Shortcut.self, from: data)
        }
        return nil
    }
}

extension AppDelegate: NSWindowDelegate {
    
    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory) // hide icon in Dock
    }
}
