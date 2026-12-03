// MiniRAM: RAM usata nella barra dei menu, aggiornata ogni 2 s.
import AppKit
import UserNotifications

let GB = 1_073_741_824.0
let total = Double(ProcessInfo.processInfo.physicalMemory)

struct Mem { var app = 0.0, wired = 0.0, compressed = 0.0, cached = 0.0, swap = 0.0
    var used: Double { app + wired + compressed } }

func readMem() -> Mem {
    var m = Mem()
    var s = vm_statistics64()
    var n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
    let r = withUnsafeMutablePointer(to: &s) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n) }
    }
    if r == KERN_SUCCESS {
        let p = Double(vm_kernel_page_size)
        m.app = Double(Int64(s.internal_page_count) - Int64(s.purgeable_count)) * p
        m.wired = Double(s.wire_count) * p
        m.compressed = Double(s.compressor_page_count) * p
        m.cached = Double(Int64(s.external_page_count) + Int64(s.purgeable_count)) * p
    }
    var sw = xsw_usage(); var sz = MemoryLayout<xsw_usage>.size
    if sysctlbyname("vm.swapusage", &sw, &sz, nil, 0) == 0 { m.swap = Double(sw.xsu_used) }
    return m
}

func fmt(_ b: Double) -> String { String(format: "%.1f GB", b / GB) }

// Processi più pesanti (RSS, raggruppati per nome): calcolati solo all'apertura del menu.
func processMemory() -> [String: Double] {
    let p = Process(); let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: "/bin/ps"); p.arguments = ["-axo", "rss=,comm="]
    p.standardOutput = pipe
    guard (try? p.run()) != nil else { return [:] }
    let data = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
    var sum: [String: Double] = [:]
    for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard let sp = t.firstIndex(of: " "), let kb = Double(t[..<sp]) else { continue }
        var name = (String(t[sp...]).trimmingCharacters(in: .whitespaces) as NSString).lastPathComponent
        if let r = name.range(of: " Helper") { name = String(name[..<r.lowerBound]) }
        sum[name, default: 0] += kb * 1024
    }
    return sum
}

// App che si possono chiudere dal menu: solo app normali (con finestra), mai Claude, Terminale, Finder o MiniRAM.
let PROTECTED: Set<String> = ["com.anthropic.claudefordesktop", "com.apple.Terminal", "com.apple.finder",
                               "local.miniram", "com.googlecode.iterm2"]

let SWAP_ALERT = 5 * GB, SWAP_REARM = 4 * GB

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    var swapAlerted = false

    func applicationDidFinishLaunching(_ n: Notification) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        menu.delegate = self
        item.menu = menu
        refresh()
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
    }

    func refresh() {
        let m = readMem()
        let frac = m.used / total
        let warn: NSColor? = frac > 0.9 || m.swap > 4 * GB ? .systemRed : frac > 0.75 ? .systemOrange : nil
        let txt = String(format: "%.1f/%.0f GB", m.used / GB, total / GB)
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        if let warn {
            item.button?.attributedTitle = NSAttributedString(string: txt, attributes: [.foregroundColor: warn, .font: font])
        } else {
            item.button?.font = font   // colore scelto dal sistema: si vede su barra chiara e scura
            item.button?.title = txt
        }
        // Avviso una sola volta quando lo swap supera 5 GB; si riarma quando torna sotto 4 GB.
        if m.swap > SWAP_ALERT && !swapAlerted {
            swapAlerted = true
            let c = UNMutableNotificationContent()
            c.title = "Swap alto: \(fmt(m.swap))"
            c.body = "La RAM è finita e il Mac sta usando il disco. Chiudi qualcosa dal menu di MiniRAM."
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "swap", content: c, trigger: nil))
        } else if m.swap < SWAP_REARM {
            swapAlerted = false
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        menu.removeAllItems()
        let m = readMem()
        for (k, v) in [("Usata", m.used), ("App", m.app), ("Bloccata (wired)", m.wired),
                       ("Compressa", m.compressed), ("Cache file", m.cached), ("Swap", m.swap)] {
            menu.addItem(withTitle: "\(k): \(fmt(v))", action: nil, keyEquivalent: "")
        }
        menu.addItem(.separator())
        let mem = processMemory()
        menu.addItem(withTitle: "Processi più pesanti:", action: nil, keyEquivalent: "")
        for (name, b) in mem.sorted(by: { $0.value > $1.value }).prefix(8) {
            menu.addItem(withTitle: "   \(name) — \(String(format: "%.0f MB", b / 1_048_576))", action: nil, keyEquivalent: "")
        }
        // Sottomenu "Chiudi un'app": app normali ordinate per RAM, chiusura gentile (come ⌘Q).
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !PROTECTED.contains($0.bundleIdentifier ?? "") }
            .map { ($0, mem[$0.executableURL?.lastPathComponent ?? ""] ?? 0) }
            .sorted { $0.1 > $1.1 }
        if !apps.isEmpty {
            let sub = NSMenu()
            for (a, b) in apps {
                let i = sub.addItem(withTitle: "\(a.localizedName ?? "?") — \(String(format: "%.0f MB", b / 1_048_576))",
                                    action: #selector(quitApp(_:)), keyEquivalent: "")
                i.target = self; i.representedObject = a; i.image = a.icon.map { ic in ic.size = NSSize(width: 16, height: 16); return ic }
            }
            let parent = menu.addItem(withTitle: "Chiudi un'app", action: nil, keyEquivalent: "")
            menu.setSubmenu(sub, for: parent)
        }
        menu.addItem(.separator())
        let mon = menu.addItem(withTitle: "Apri Monitoraggio Attività", action: #selector(openMonitor), keyEquivalent: "")
        mon.target = self
        let q = menu.addItem(withTitle: "Esci", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        q.target = NSApp
    }

    func menuDidClose(_ menu: NSMenu) { menu.removeAllItems() } // libera le voci finché è chiuso

    @objc func quitApp(_ s: NSMenuItem) {
        guard let a = s.representedObject as? NSRunningApplication else { return }
        let alert = NSAlert()
        alert.messageText = "Chiudere \(a.localizedName ?? "l'app")?"
        alert.informativeText = "Viene chiusa come con ⌘Q: se ci sono documenti non salvati, sarà l'app a chiedertelo."
        alert.addButton(withTitle: "Chiudi"); alert.addButton(withTitle: "Annulla")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { a.terminate() }
    }

    @objc func openMonitor() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
