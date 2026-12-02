import AppKit
import SwiftUI
import WebKit

@MainActor
final class SplitPaneState: ObservableObject {
    @Published var sidebarCollapsed = false
    @Published var listCollapsed = false
    private var restoreSidebarOnListExpand = false

    func setListCollapsed(_ collapsed: Bool) {
        if collapsed {
            guard !listCollapsed else { return }
            restoreSidebarOnListExpand = !sidebarCollapsed
            listCollapsed = true
            sidebarCollapsed = true
        } else {
            guard listCollapsed else { return }
            listCollapsed = false
            if restoreSidebarOnListExpand {
                sidebarCollapsed = false
            }
            restoreSidebarOnListExpand = false
        }
    }

    func toggleListCollapsed() {
        setListCollapsed(!listCollapsed)
    }

    func revealForNewFolder() {
        if listCollapsed {
            restoreSidebarOnListExpand = true
            setListCollapsed(false)
        } else if sidebarCollapsed {
            sidebarCollapsed = false
        }
    }
}

struct SplitViewControllerHost: View {
    @ObservedObject var splitPane: SplitPaneState
    let idealSidebarWidth: CGFloat
    let idealListWidth: CGFloat
    let hasWorkspaceContent: Bool

    var body: some View {
        SplitViewControllerBridge(
            splitPane: splitPane,
            sidebarCollapsed: splitPane.sidebarCollapsed,
            listCollapsed: splitPane.listCollapsed,
            idealSidebarWidth: idealSidebarWidth,
            idealListWidth: idealListWidth,
            hasWorkspaceContent: hasWorkspaceContent
        )
    }
}

struct SplitViewControllerBridge: NSViewRepresentable {
    let splitPane: SplitPaneState
    let sidebarCollapsed: Bool
    let listCollapsed: Bool
    let idealSidebarWidth: CGFloat
    let idealListWidth: CGFloat
    let hasWorkspaceContent: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(splitPane: splitPane)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            context.coordinator.attach(to: view.window)
            context.coordinator.applyInitialWidthsIfNeeded(
                sidebarWidth: idealSidebarWidth,
                listWidth: idealListWidth,
                hasWorkspaceContent: hasWorkspaceContent
            )
            context.coordinator.apply(
                sidebarCollapsed: sidebarCollapsed,
                listCollapsed: listCollapsed,
                animated: false
            )
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        let coordinator = context.coordinator
        if coordinator.isAttached {
            coordinator.applyInitialWidthsIfNeeded(
                sidebarWidth: idealSidebarWidth,
                listWidth: idealListWidth,
                hasWorkspaceContent: hasWorkspaceContent
            )
            coordinator.apply(
                sidebarCollapsed: sidebarCollapsed,
                listCollapsed: listCollapsed,
                animated: true
            )
        } else {
            DispatchQueue.main.async {
                coordinator.attach(to: nsView.window)
                coordinator.applyInitialWidthsIfNeeded(
                    sidebarWidth: idealSidebarWidth,
                    listWidth: idealListWidth,
                    hasWorkspaceContent: hasWorkspaceContent
                )
                coordinator.apply(
                    sidebarCollapsed: sidebarCollapsed,
                    listCollapsed: listCollapsed,
                    animated: false
                )
            }
        }
    }

    @MainActor
    final class Coordinator {
        let splitPane: SplitPaneState
        private weak var controller: NSSplitViewController?
        private weak var window: NSWindow?
        private var sidebarObservation: NSKeyValueObservation?
        private var contentObservation: NSKeyValueObservation?
        private var isApplying = false
        private var appliedEmptyWidths = false
        private var appliedContentWidths = false

        var isAttached: Bool {
            controller != nil
        }

        init(splitPane: SplitPaneState) {
            self.splitPane = splitPane
        }

        func attach(to window: NSWindow?) {
            guard let window,
                  let contentView = window.contentView,
                  let split = findSplitViewController(in: contentView),
                  split.splitViewItems.count >= 3,
                  controller !== split else { return }
            controller = split
            self.window = window

            let sidebarItem = split.splitViewItems[0]
            let contentItem = split.splitViewItems[1]
            let detailItem = split.splitViewItems[2]

            configureLayoutOnce(contentItem: contentItem, detailItem: detailItem, window: window)
            hideMisalignedTitlebarSeparator()

            DispatchQueue.main.async { [weak self] in
                self?.hideMisalignedTitlebarSeparator()
            }

            sidebarObservation = sidebarItem.observe(\.isCollapsed, options: [.initial, .new]) { [weak self] _, change in
                guard let collapsed = change.newValue else { return }
                Task { @MainActor [weak self] in
                    guard let self, let split = controller, split.splitViewItems.count >= 3 else { return }
                    let contentItem = split.splitViewItems[1]
                    if !isApplying, !collapsed, contentItem.isCollapsed {
                        isApplying = true
                        NSAnimationContext.runAnimationGroup { context in
                            context.allowsImplicitAnimation = true
                            contentItem.animator().isCollapsed = false
                        } completionHandler: { [weak self] in
                            Task { @MainActor [weak self] in
                                self?.isApplying = false
                                self?.hideMisalignedTitlebarSeparator()
                            }
                        }
                        if splitPane.sidebarCollapsed != false {
                            splitPane.sidebarCollapsed = false
                        }
                        if splitPane.listCollapsed != false {
                            splitPane.listCollapsed = false
                        }
                        return
                    }

                    guard !isApplying else { return }
                    if splitPane.sidebarCollapsed != collapsed {
                        splitPane.sidebarCollapsed = collapsed
                    }
                    hideMisalignedTitlebarSeparator()
                }
            }

            contentObservation = contentItem.observe(\.isCollapsed, options: [.initial, .new]) { [weak self] _, change in
                guard let collapsed = change.newValue else { return }
                Task { @MainActor [weak self] in
                    guard let self, !self.isApplying else { return }
                    if splitPane.listCollapsed != collapsed {
                        splitPane.listCollapsed = collapsed
                    }
                    hideMisalignedTitlebarSeparator()
                }
            }
        }

        func applyInitialWidthsIfNeeded(
            sidebarWidth: CGFloat,
            listWidth: CGFloat,
            hasWorkspaceContent: Bool
        ) {
            guard let split = controller, split.splitViewItems.count >= 3 else { return }
            if hasWorkspaceContent {
                guard !appliedContentWidths else { return }
                appliedContentWidths = true
                appliedEmptyWidths = true
            } else {
                guard !appliedEmptyWidths else { return }
                appliedEmptyWidths = true
            }

            let sidebarItem = split.splitViewItems[0]
            let contentItem = split.splitViewItems[1]
            guard !sidebarItem.isCollapsed, !contentItem.isCollapsed else { return }

            let sidebarInset: CGFloat = if #available(macOS 26.0, *) {
                8
            } else {
                0
            }
            let divider0 = sidebarWidth + sidebarInset
            let divider1 = divider0 + listWidth
            split.splitView.setPosition(divider0, ofDividerAt: 0)
            split.splitView.setPosition(divider1, ofDividerAt: 1)
            hideMisalignedTitlebarSeparator()
        }

        func apply(sidebarCollapsed: Bool, listCollapsed: Bool, animated: Bool) {
            guard let split = controller, split.splitViewItems.count >= 3 else { return }
            let sidebarItem = split.splitViewItems[0]
            let contentItem = split.splitViewItems[1]

            let sidebarNeedsChange = sidebarItem.isCollapsed != sidebarCollapsed
            let contentNeedsChange = contentItem.isCollapsed != listCollapsed
            guard sidebarNeedsChange || contentNeedsChange else { return }

            isApplying = true

            if animated {
                NSAnimationContext.runAnimationGroup { context in
                    context.allowsImplicitAnimation = true
                    if sidebarNeedsChange {
                        sidebarItem.animator().isCollapsed = sidebarCollapsed
                    }
                    if contentNeedsChange {
                        contentItem.animator().isCollapsed = listCollapsed
                    }
                } completionHandler: { [weak self] in
                    Task { @MainActor [weak self] in
                        self?.isApplying = false
                        self?.hideMisalignedTitlebarSeparator()
                    }
                }
            } else {
                if sidebarNeedsChange {
                    sidebarItem.isCollapsed = sidebarCollapsed
                }
                if contentNeedsChange {
                    contentItem.isCollapsed = listCollapsed
                }
                isApplying = false
                hideMisalignedTitlebarSeparator()
            }
        }

        private func configureLayoutOnce(contentItem: NSSplitViewItem, detailItem: NSSplitViewItem, window: NSWindow) {
            contentItem.canCollapse = true
            contentItem.allowsFullHeightLayout = true
            contentItem.titlebarSeparatorStyle = .none
            detailItem.allowsFullHeightLayout = true
            detailItem.titlebarSeparatorStyle = .none
            if #available(macOS 26.0, *) {
                contentItem.automaticallyAdjustsSafeAreaInsets = true
                detailItem.automaticallyAdjustsSafeAreaInsets = true
            }
            if window.titlebarSeparatorStyle != .none {
                window.titlebarSeparatorStyle = .none
            }
        }

        private func hideMisalignedTitlebarSeparator() {
            guard let themeFrame = window?.contentView?.superview else { return }
            hideSeparatorToolbarViews(in: themeFrame)
        }

        private func hideSeparatorToolbarViews(in view: NSView) {
            if String(describing: type(of: view)) == "NSSeparatorToolbarItemView" {
                if view.alphaValue != 0 {
                    view.alphaValue = 0
                }
                return
            }
            for subview in view.subviews {
                hideSeparatorToolbarViews(in: subview)
            }
        }

        private func findSplitViewController(in view: NSView) -> NSSplitViewController? {
            if let splitView = view as? NSSplitView,
               let splitController = splitView.delegate as? NSSplitViewController,
               splitController.splitViewItems.count >= 3
            {
                return splitController
            }
            for subview in view.subviews {
                if let found = findSplitViewController(in: subview) {
                    return found
                }
            }
            return nil
        }
    }
}

final class WebViewHostView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        clipsToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func attach(_ webView: WKWebView) {
        guard webView.superview !== self else { return }
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }
}

struct WebViewContainer: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WebViewHostView {
        let host = WebViewHostView()
        host.attach(webView)
        return host
    }

    func updateNSView(_ nsView: WebViewHostView, context: Context) {
        nsView.attach(webView)
    }
}
