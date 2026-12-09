#if os(macOS) && canImport(AppKit) && canImport(WebKit) && canImport(PDFKit)
    internal import AppKit
    internal import Foundation
    internal import PDFKit
    internal import WebKit
#endif

/// Configuration for exporting a built HTML page to a paginated A4 PDF.
public struct PDFExportJob: Sendable, Hashable {
    public let sourceURL: String
    public let outputPath: String
    public let paperWidthPoints: Double
    public let paperHeightPoints: Double
    public let marginPoints: Double
    public let requiredSubstrings: [String]

    public init(
        sourceURL: String,
        outputPath: String,
        paperWidthPoints: Double = 595.28,
        paperHeightPoints: Double = 841.89,
        marginPoints: Double = 36,
        requiredSubstrings: [String] = []
    ) {
        self.sourceURL = sourceURL
        self.outputPath = outputPath
        self.paperWidthPoints = paperWidthPoints
        self.paperHeightPoints = paperHeightPoints
        self.marginPoints = marginPoints
        self.requiredSubstrings = requiredSubstrings
    }
}

/// Verified PDF export result including selectable text counts extracted by `PDFKit`.
public struct PDFExportReport: Sendable, Hashable {
    public let outputPath: String
    public let pageCount: Int
    public let characterCount: Int
    public let byteCount: Int

    public init(outputPath: String, pageCount: Int, characterCount: Int, byteCount: Int) {
        self.outputPath = outputPath
        self.pageCount = pageCount
        self.characterCount = characterCount
        self.byteCount = byteCount
    }
}

/// Errors emitted by ``PDFExporter``.
public enum PDFExportError: Error, Sendable, Equatable {
    case unsupportedPlatform
    case invalidURL(String)
    case navigationFailed(String)
    case printFailed(String)
    case textExtractionFailed(String)
    case missingRequiredText(outputPath: String, needle: String)
}

/// Renders HTML pages to paginated A4 PDFs via native macOS `WKWebView.printOperation`
/// and verifies clean selectable text extraction via `PDFKit` (ATS-ready).
public enum PDFExporter {
    public static var isSupported: Bool {
        #if os(macOS) && canImport(AppKit) && canImport(WebKit) && canImport(PDFKit)
            true
        #else
            false
        #endif
    }

    @MainActor
    public static func export(_ jobs: [PDFExportJob]) throws(PDFExportError) -> [PDFExportReport] {
        guard !jobs.isEmpty else { return [] }
        #if os(macOS) && canImport(AppKit) && canImport(WebKit) && canImport(PDFKit)
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            let runner = WebKitPDFRunner(jobs: jobs)
            return try runner.run()
        #else
            throw .unsupportedPlatform
        #endif
    }
}

#if os(macOS) && canImport(AppKit) && canImport(WebKit) && canImport(PDFKit)
    @MainActor
    private final class WebKitPDFRunner: NSObject, WKNavigationDelegate {
        private let jobs: [PDFExportJob]
        private var currentIndex = 0
        private var reports: [PDFExportReport] = []
        private var failure: PDFExportError?
        private var finished = false
        private var activeWebView: WKWebView?
        private var activeWindow: NSWindow?

        init(jobs: [PDFExportJob]) {
            self.jobs = jobs
            super.init()
        }

        func run() throws(PDFExportError) -> [PDFExportReport] {
            startNext()
            let runLoop = RunLoop.main
            while !finished {
                runLoop.run(mode: .default, before: Date().addingTimeInterval(0.05))
            }
            activeWebView = nil
            activeWindow?.close()
            activeWindow = nil
            if let failure { throw failure }
            return reports
        }

        private func startNext() {
            activeWebView?.navigationDelegate = nil
            activeWebView = nil
            activeWindow?.close()
            activeWindow = nil
            guard currentIndex < jobs.count else {
                finished = true
                return
            }
            let job = jobs[currentIndex]
            guard let url = URL(string: job.sourceURL) else {
                failure = .invalidURL(job.sourceURL)
                finished = true
                return
            }
            let printableWidth = max(200, job.paperWidthPoints - 2 * job.marginPoints)
            let printableHeight = max(200, job.paperHeightPoints - 2 * job.marginPoints)
            let rect = NSRect(x: 0, y: 0, width: printableWidth, height: printableHeight)
            let webView = WKWebView(frame: rect, configuration: WKWebViewConfiguration())
            let window = NSWindow(
                contentRect: NSRect(x: -4000, y: -4000, width: printableWidth, height: printableHeight),
                styleMask: [],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = webView
            webView.navigationDelegate = self
            activeWebView = webView
            activeWindow = window
            webView.load(URLRequest(url: url))
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: any Error) {
            failure = .navigationFailed(error.localizedDescription)
            finished = true
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation?,
            withError error: any Error
        ) {
            failure = .navigationFailed(error.localizedDescription)
            finished = true
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
            let job = jobs[currentIndex]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.printCurrent(job: job)
            }
        }

        private func printCurrent(job: PDFExportJob) {
            let outURL = URL(fileURLWithPath: job.outputPath)
            do {
                try FileManager.default.createDirectory(
                    at: outURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
            } catch {
                failure = .printFailed(error.localizedDescription)
                finished = true
                return
            }
            let info = NSPrintInfo()
            info.paperSize = NSSize(width: job.paperWidthPoints, height: job.paperHeightPoints)
            info.topMargin = job.marginPoints
            info.bottomMargin = job.marginPoints
            info.leftMargin = job.marginPoints
            info.rightMargin = job.marginPoints
            info.jobDisposition = .save
            info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = outURL
            info.horizontalPagination = .fit
            info.verticalPagination = .automatic
            info.isHorizontallyCentered = false
            info.isVerticallyCentered = false

            guard let webView = activeWebView, let window = activeWindow else {
                failure = .printFailed(job.outputPath)
                finished = true
                return
            }
            let operation = webView.printOperation(with: info)
            operation.showsPrintPanel = false
            operation.showsProgressPanel = false
            unsafe operation.runModal(
                for: window,
                delegate: self,
                didRun: #selector(printDidRun(_:success:contextInfo:)),
                contextInfo: nil
            )
        }

        @objc
        @unsafe
        nonisolated private func printDidRun(
            _ operation: NSPrintOperation,
            success: Bool,
            contextInfo: UnsafeMutableRawPointer?
        ) {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    self?.handlePrintFinished(success: success)
                }
            }
        }

        private func handlePrintFinished(success: Bool) {
            let job = jobs[currentIndex]
            guard success else {
                failure = .printFailed(job.outputPath)
                finished = true
                return
            }
            let outURL = URL(fileURLWithPath: job.outputPath)
            guard let doc = PDFDocument(url: outURL), let text = doc.string, !text.isEmpty else {
                failure = .textExtractionFailed(job.outputPath)
                finished = true
                return
            }
            for needle in job.requiredSubstrings where !text.contains(needle) {
                failure = .missingRequiredText(outputPath: job.outputPath, needle: needle)
                finished = true
                return
            }
            let bytes = (try? Data(contentsOf: outURL).count) ?? 0
            reports.append(
                PDFExportReport(
                    outputPath: job.outputPath,
                    pageCount: doc.pageCount,
                    characterCount: text.count,
                    byteCount: bytes
                )
            )
            currentIndex += 1
            startNext()
        }
    }
#endif
