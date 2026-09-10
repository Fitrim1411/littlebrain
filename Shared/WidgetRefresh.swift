//
//  WidgetRefresh.swift
//  littlebrain
//

import WidgetKit
import Foundation

/// Tells the widget its snapshot changed.
///
/// A thin wrapper on purpose. `WidgetCenter` is only available where WidgetKit
/// is, and calling it from a machine with no widget installed is harmless — it
/// simply finds no timelines. Keeping it behind one name means the app never
/// grows a second opinion about when the widget should refresh.
nonisolated enum WidgetRefresh {
    /// The kind string, declared by the widget and used by the app to refresh
    /// it. A mismatch refreshes nothing, silently, so the two sides read the
    /// same constant rather than each spelling it out — which is why this
    /// lives in `Shared` and not beside either one of them.
    static let kind = "MeboostDueCard"

    static func reload() {
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
    }
}
