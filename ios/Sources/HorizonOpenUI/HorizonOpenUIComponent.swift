#if OpenUI
import HorizonGenUIViews
import OpenUI
import SwiftUI

/// A generated OpenUI component (Generated/Components.swift): its `body` draws `horizonOpenUIBody`, HorizonUI's view
/// for the component (the one the A2UI renderer draws, `HzGenUIViews.builder(for:)`), handed the component's props as
/// `OpenUINodeProps`. The generated extensions give the name, the two-way props and the props by name.
@MainActor
protocol HorizonOpenUIComponent: View, OpenUIPropsSource {
    /// The component's name in the library (`Text`, `Button`, ...).
    static var horizonName: String { get }
    /// The two-way (`$binding<T>`) props, in signature order: the first is the one validation rules check.
    static var horizonBound: [String] { get }
}

extension HorizonOpenUIComponent {
    var horizonOpenUIBody: some View { OpenUIComponentHost(component: self) }
}
#endif
