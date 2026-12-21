#if os(macOS)
import AppKit
import SwiftUI

// The calendar renders one month at a time. A horizontal trackpad gesture changes it
// directly without creating a scroll view or binding its position back into selection.
struct MonthSwipe: NSViewRepresentable {
    let onMove: (Int) -> Void

    func makeNSView(context: Context) -> Attachment { Attachment() }
    func updateNSView(_ view: Attachment, context: Context) { view.onMove = onMove }
    static func dismantleNSView(_ view: Attachment, coordinator: ()) { view.stopObserving() }

    final class Attachment: NSView {
        var onMove: ((Int) -> Void)?
        private var monitor: Any?
        private var distance: CGFloat = 0
        private var handled = false

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopObserving()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                self?.handle(event) == true ? nil : event
            }
        }

        func stopObserving() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            distance = 0
            handled = false
        }

        private func handle(_ event: NSEvent) -> Bool {
            guard let window, window.isVisible, event.window === window,
                  !isHiddenOrHasHiddenAncestor,
                  bounds.contains(convert(event.locationInWindow, from: nil)) else { return false }

            if event.phase.contains(.began) || event.phase.contains(.mayBegin) {
                distance = 0
                handled = false
            }
            if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
                let consumed = handled
                distance = 0
                return consumed
            }
            guard abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return false }
            if !event.momentumPhase.isEmpty { return true }
            if event.phase.isEmpty {
                onMove?(event.scrollingDeltaX > 0 ? -1 : 1)
                return true
            }
            if !handled {
                distance += event.scrollingDeltaX
                if abs(distance) >= 45 {
                    handled = true
                    onMove?(distance > 0 ? -1 : 1)
                }
            }
            return true
        }
    }
}
#endif
