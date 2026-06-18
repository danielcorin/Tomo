import Foundation

enum FocusCoordinator {
    static func afterDelay(_ duration: DesignSystem.Duration, perform action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + duration.rawValue) {
            action()
        }
    }
}
