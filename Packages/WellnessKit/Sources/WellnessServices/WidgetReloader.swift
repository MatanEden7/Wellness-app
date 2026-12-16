#if canImport(WidgetKit)
import Foundation
import WidgetKit

/// Reloads after a widget, control or Live Activity tap: only the widget kinds that show
/// what the tap changed, and only the controls with a value (`WidgetReloadPlan`).
public enum WidgetReloader {
    public static func reload(after kind: WidgetAction.Kind) {
        for widget in WidgetReloadPlan.kinds(after: kind).sorted() {
            WidgetCenter.shared.reloadTimelines(ofKind: widget)
        }
        #if os(iOS)
        for control in WidgetReloadPlan.controlKinds(after: kind).sorted() {
            ControlCenter.shared.reloadControls(ofKind: control)
        }
        #endif
    }
}
#endif
