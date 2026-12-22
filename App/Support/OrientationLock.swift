import SwiftUI
import UIKit

/// Her screen-rotation choice. The Info.plist already ships all four
/// orientations, so runtime can only ever NARROW that set — never widen it.
enum OrientationPref: String, CaseIterable {
    case auto, portrait, landscape

    var label: String {
        switch self {
        case .auto: return "Automatic"
        case .portrait: return "Portrait"
        case .landscape: return "Landscape"
        }
    }

    var symbol: String {
        switch self {
        case .auto: return "arrow.clockwise"
        case .portrait: return "rectangle.portrait"
        case .landscape: return "rectangle"
        }
    }

    var mask: UIInterfaceOrientationMask {
        switch self {
        case .auto: return .all
        case .portrait: return .portrait
        case .landscape: return .landscape
        }
    }
}

/// The app had no delegate at all (pure SwiftUI). UIKit asks exactly one object
/// which orientations are allowed, and this is the only place it will look.
final class BloomAppDelegate: NSObject, UIApplicationDelegate {
    static var mask: UIInterfaceOrientationMask = .all

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        BloomAppDelegate.mask
    }
}

enum OrientationLock {
    /// Turn the screen the other way and hold it there, for a phone whose own
    /// rotation lock is on.
    @MainActor static func turn() {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        apply(scene?.interfaceOrientation.isLandscape == true ? .portrait : .landscape)
    }

    /// Back to her own setting. After `turn()` the phone may have no reason to
    /// rotate back by itself, so stand it up first or the app stays sideways.
    @MainActor static func restore(_ pref: OrientationPref, turned: Bool) {
        guard turned, pref == .auto else { return apply(pref) }
        apply(.portrait)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            if BloomAppDelegate.mask == .portrait { apply(.auto) }
        }
    }

    /// Narrow the allowed orientations and make the system re-ask NOW. Without
    /// the nudge below, a new lock only bites the next time she physically
    /// turns the phone — she'd tap "Portrait" in landscape and nothing moves.
    @MainActor static func apply(_ pref: OrientationPref) {
        BloomAppDelegate.mask = pref.mask
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene,
                  windowScene.activationState != .background else { continue }
            // Invalidate FIRST: UIKit validates a geometry request against the
            // orientations the view-controller chain currently advertises, so a
            // request sent before the invalidation is judged on stale values and
            // can be refused or instantly reverted.
            var controller = windowScene.keyWindow?.rootViewController
            while let c = controller {
                c.setNeedsUpdateOfSupportedInterfaceOrientations()
                controller = c.presentedViewController
            }
            // Failures are legitimate — her phone's own rotation lock can refuse.
            windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: pref.mask))
        }
    }
}
