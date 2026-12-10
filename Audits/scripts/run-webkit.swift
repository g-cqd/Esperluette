#!/usr/bin/env swift  // Executes any Safari Web Inspector `.audit` file against a live or local URL inside macOS WKWebView  // using WebKit's exact AuditAgent execution semantics.  // Usage: swift scripts/run-webkit.swift <path/to/file.audit> <https://example.com/> [--width 1280] [--height 800]

import AppKit
import Foundation
import WebKit

struct Args {
    let auditPath: String
    let urlString: String
    let width: CGFloat
    let height: CGFloat
}

func parseArgs() -> Args {
    let argv = Array(CommandLine.arguments.dropFirst())
    guard argv.count >= 2 else {
        fputs("Usage: swift scripts/run-webkit.swift <file.audit> <url> [--width N] [--height N]\n", stderr)
        exit(2)
    }
    var width: CGFloat = 1280
    var height: CGFloat = 800
    var i = 2
    while i < argv.count {
        if argv[i] == "--width", i + 1 < argv.count, let v = Double(argv[i + 1]) {
            width = CGFloat(v)
            i += 2
        } else if argv[i] == "--height", i + 1 < argv.count, let v = Double(argv[i + 1]) {
            height = CGFloat(v)
            i += 2
        } else {
            i += 1
        }
    }
    return Args(auditPath: argv[0], urlString: argv[1], width: width, height: height)
}

@MainActor
final class AuditRunner: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    let args: Args
    let auditJSON: String
    let window: NSWindow
    let webView: WKWebView

    init(args: Args, auditJSON: String) {
        self.args = args
        self.auditJSON = auditJSON
        self.window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: args.width, height: args.height),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        let ucc = WKUserContentController()
        cfg.userContentController = ucc
        self.webView = WKWebView(frame: NSRect(x: 0, y: 0, width: args.width, height: args.height), configuration: cfg)
        super.init()
        ucc.add(self, contentWorld: .defaultClient, name: "auditDone")
        window.contentView?.addSubview(webView)
        window.orderOut(nil)
        webView.navigationDelegate = self
    }

    func start() {
        guard let url = URL(string: args.urlString) else {
            fputs("Invalid URL: \(args.urlString)\n", stderr)
            exit(2)
        }
        webView.load(URLRequest(url: url))
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        fputs("Navigation failed: \(error)\n", stderr)
        exit(1)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        fputs("Provisional navigation failed: \(error)\n", stderr)
        exit(1)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            self.runAudit()
        }
    }

    private func runAudit() {
        let escaped =
            auditJSON
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
            .replacingOccurrences(of: "\u{2029}", with: "\\u2029")

        let harness = """
            (async () => {
              const audit = JSON.parse('\(escaped)');
              const WebInspectorAudit = { Version: 4 };
              function evalAuditFn(src) {
                const escapedTicks = src.replace(/`/g, '\\\\`');
                const wrapper = '(function(WebInspectorAudit) { "use strict"; return eval(`(' + escapedTicks + ')`)(WebInspectorAudit); })';
                return eval(wrapper)(WebInspectorAudit);
              }
              const report = [];
              async function walk(node, groupName) {
                if (node.setup) {
                  try {
                    await evalAuditFn(node.setup);
                  } catch (err) {
                    report.push({ group: groupName, name: '[setup]', level: 'error', meta: { error: String(err && err.message || err) } });
                  }
                }
                if (node.type === 'test-group') {
                  for (const child of (node.tests || [])) {
                    await walk(child, node.name);
                  }
                  return;
                }
                if (node.type === 'test-case') {
                  try {
                    const res = await evalAuditFn(node.test);
                    let level = 'pass';
                    let meta = {};
                    if (typeof res === 'boolean') {
                      level = res ? 'pass' : 'fail';
                    } else if (res && typeof res === 'object') {
                      level = res.level || 'pass';
                      for (const [k, v] of Object.entries(res)) {
                        if (k === 'domNodes' && Array.isArray(v)) {
                          meta.domNodeCount = v.length;
                        } else if (k !== 'level' && k !== 'domAttributes') {
                          meta[k] = v;
                        }
                      }
                    }
                    report.push({ group: groupName, name: node.name, level, meta });
                  } catch (err) {
                    report.push({ group: groupName, name: node.name, level: 'error', meta: { error: String(err && err.message || err) } });
                  }
                }
              }
              await walk(audit, audit.name);
              window.webkit.messageHandlers.auditDone.postMessage(JSON.stringify(report));
            })();
            0;
            """

        webView.evaluateJavaScript(harness, in: nil, in: .defaultClient) { result in
            if case .failure(let err) = result {
                fputs("JS evaluation error: \(err)\n", stderr)
                NSApp.terminate(nil)
            }
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? String,
            let data = body.data(using: .utf8),
            let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else {
            fputs("Failed to decode audit report\n", stderr)
            exit(1)
        }

        var counts: [String: Int] = ["pass": 0, "warn": 0, "fail": 0, "error": 0, "unsupported": 0]
        var currentGroup = ""
        for row in rows {
            let group = row["group"] as? String ?? ""
            let name = row["name"] as? String ?? ""
            let level = row["level"] as? String ?? "error"
            let meta = row["meta"] as? [String: Any] ?? [:]
            counts[level, default: 0] += 1
            if group != currentGroup {
                currentGroup = group
                print("\n[\(group)]")
            }
            let badge: String
            switch level {
                case "pass": badge = "PASS"
                case "warn": badge = "WARN"
                case "fail": badge = "FAIL"
                case "unsupported": badge = "SKIP"
                default: badge = "ERR "
            }
            if level == "pass" {
                print("  \(badge)  \(name)")
            } else {
                let summary = formatMeta(meta)
                print("  \(badge)  \(name)\(summary.isEmpty ? "" : " — \(summary)")")
            }
        }
        print("\n=== Summary for \(args.urlString) (\(Int(args.width))x\(Int(args.height))) ===")
        print(
            "  PASS: \(counts["pass", default: 0])  WARN: \(counts["warn", default: 0])  FAIL: \(counts["fail", default: 0])  ERR: \(counts["error", default: 0])  SKIP: \(counts["unsupported", default: 0])  TOTAL: \(rows.count)"
        )
        exit(counts["fail", default: 0] + counts["error", default: 0] > 0 ? 1 : 0)
    }

    private func formatMeta(_ meta: [String: Any]) -> String {
        for key in ["issues", "failures", "warnings", "blockers", "brokenUrls", "error"] {
            if let arr = meta[key] as? [Any], !arr.isEmpty {
                return arr.prefix(3).map { String(describing: $0) }.joined(separator: "; ")
            }
            if let str = meta[key] as? String, !str.isEmpty {
                return str
            }
        }
        if let n = meta["domNodeCount"] as? Int, n > 0 {
            return "\(n) DOM node(s)"
        }
        return ""
    }
}

let args = parseArgs()
guard let auditJSON = try? String(contentsOfFile: args.auditPath, encoding: .utf8) else {
    fputs("Could not read audit file: \(args.auditPath)\n", stderr)
    exit(2)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let runner = AuditRunner(args: args, auditJSON: auditJSON)
    runner.start()
    DispatchQueue.main.asyncAfter(deadline: .now() + 25.0) {
        fputs("Timed out waiting for audit to finish\n", stderr)
        exit(1)
    }
    withExtendedLifetime(runner) { app.run() }
}
