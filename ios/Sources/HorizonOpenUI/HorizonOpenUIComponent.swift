import OpenUI
import SwiftUI

/// A generated OpenUI component (Generated/Components.swift). Its `body` draws `horizonOpenUIBody`; each component's
/// renderer implements it in an extension (`extension OUIText { var horizonOpenUIBody: some View { ... } }`) with
/// HorizonUI's views, the ones the A2UI renderer draws.
@MainActor
protocol HorizonOpenUIComponent: View {
    associatedtype HorizonOpenUIBody: View
    @ViewBuilder var horizonOpenUIBody: HorizonOpenUIBody { get }
}

extension HorizonOpenUIComponent {
    /// Draws nothing (react's `null`) until the component's renderer is written.
    var horizonOpenUIBody: OpenUIEmpty { OpenUIEmpty() }
}

extension OUIRules {
    /// The rules as the runtime's form rules, for `OpenUIFormField(name, value:, rules:)`.
    var openUIRules: OpenUIRules? { OpenUIRules._openUIMake(openUIValue) }
}
