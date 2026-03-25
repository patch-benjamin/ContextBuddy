import SwiftUI

extension FocusedValues {
    @Entry var activeWindowState: WindowState?
    @Entry var toggleCompose: (() -> Void)?
    @Entry var refreshTabNames: (() -> Void)?
}
