#if canImport(WidgetKit)
import Foundation
import WidgetKit

/// Reloads after a widget, control or Live Activity tap: only the widget kinds that show
/// what the tap changed, and only the controls with a value (`WidgetReloadPlan`). Then
/// it tells the app, if it runs, to write the tap now (`OutsideWriteSignal`): the stores,
/// the other widgets and the Watch follow at once instead of at the next launch.
public enum WidgetReloader {
    public static func reload(after kind: WidgetAction.Kind) {
        defer { OutsideWriteSignal.postToApp(.taps) }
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
