import AppKit
import Foundation

@MainActor
final class WindowPositioningService: ObservableObject {
    // MARK: - Types

    enum WindowPosition {
        case left, right, top, bottom
    }

    // MARK: - Private Properties

    private var isAnimating = false
    private var currentAnimationStartFrame: NSRect?
    private var currentAnimationTargetFrame: NSRect?
    private var animationStartTime: CFTimeInterval?
    private var accumulatedMovements: Set<WindowPosition> = []
    private var animationGeneration = 0

    // MARK: - Animation Configuration

    private enum AnimationConfig {
        static let horizontalVelocity: CGFloat = 4500.0 // Faster for left/right
        static let verticalVelocity: CGFloat = 2500.0 // Slightly slower for up/down
        static let minDuration: TimeInterval = 0.12
        static let maxDuration: TimeInterval = 0.4
    }

    // MARK: - Public Interface

    func moveWindow(to position: WindowPosition, window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else { return }

        let screenFrame = screen.visibleFrame

        if isAnimating {
            addMovementToTrajectory(position, window: window, screenFrame: screenFrame)
        } else {
            startNewMovement(position, window: window, screenFrame: screenFrame)
        }
    }

    // MARK: - Private Methods

    private func addMovementToTrajectory(_ position: WindowPosition, window: NSWindow, screenFrame: NSRect) {
        accumulatedMovements.insert(position)

        let combinedTargetFrame = calculateCombinedTargetFrame(
            startFrame: currentAnimationStartFrame ?? window.frame,
            movements: accumulatedMovements,
            screenFrame: screenFrame
        )

        updateAnimationTarget(window: window, newTargetFrame: combinedTargetFrame)
    }

    private func startNewMovement(_ position: WindowPosition, window: NSWindow, screenFrame: NSRect) {
        accumulatedMovements = [position]
        let targetFrame = calculateCombinedTargetFrame(
            startFrame: window.frame,
            movements: accumulatedMovements,
            screenFrame: screenFrame
        )
        startWindowAnimation(window: window, targetFrame: targetFrame)
    }

    private func calculateCombinedTargetFrame(
        startFrame: NSRect,
        movements: Set<WindowPosition>,
        screenFrame: NSRect
    ) -> NSRect {
        var targetX = startFrame.minX
        var targetY = startFrame.minY

        // Apply horizontal movements (left/right cancel each other out)
        if movements.contains(.left) && !movements.contains(.right) {
            targetX = screenFrame.minX
        } else if movements.contains(.right) && !movements.contains(.left) {
            targetX = screenFrame.maxX - startFrame.width
        }

        // Apply vertical movements (top/bottom cancel each other out)
        if movements.contains(.top) && !movements.contains(.bottom) {
            targetY = screenFrame.maxY - startFrame.height
        } else if movements.contains(.bottom) && !movements.contains(.top) {
            targetY = screenFrame.minY
        }

        return NSRect(
            x: targetX,
            y: targetY,
            width: startFrame.width,
            height: startFrame.height
        )
    }

    private func startWindowAnimation(window: NSWindow, targetFrame: NSRect) {
        isAnimating = true
        currentAnimationStartFrame = window.frame
        currentAnimationTargetFrame = targetFrame
        animationStartTime = CACurrentMediaTime()

        let duration = calculateAnimationDuration(from: window.frame, to: targetFrame)

        animationGeneration += 1
        let generation = animationGeneration

        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().setFrame(targetFrame, display: true)
        } completionHandler: { [weak self] in
            Task { @MainActor in
                self?.resetAnimationState(for: generation)
            }
        }
    }

    private func updateAnimationTarget(window: NSWindow, newTargetFrame: NSRect) {
        guard let startFrame = currentAnimationStartFrame,
              let startTime = animationStartTime else { return }

        let currentTime = CACurrentMediaTime()
        let elapsed = currentTime - startTime
        let originalDuration = calculateAnimationDuration(from: startFrame, to: currentAnimationTargetFrame!)
        let progress = min(elapsed / originalDuration, 1.0)

        let easedProgress = easeInEaseOut(progress)
        let currentX = startFrame.minX + (currentAnimationTargetFrame!.minX - startFrame.minX) * easedProgress
        let currentY = startFrame.minY + (currentAnimationTargetFrame!.minY - startFrame.minY) * easedProgress

        let currentPosition = NSRect(
            x: currentX,
            y: currentY,
            width: window.frame.width,
            height: window.frame.height
        )

        let newDuration = calculateAnimationDuration(from: currentPosition, to: newTargetFrame)

        currentAnimationStartFrame = currentPosition
        currentAnimationTargetFrame = newTargetFrame
        animationStartTime = currentTime

        animationGeneration += 1
        let generation = animationGeneration

        NSAnimationContext.runAnimationGroup { context in
            context.duration = newDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().setFrame(newTargetFrame, display: true)
        } completionHandler: { [weak self] in
            Task { @MainActor in
                self?.resetAnimationState(for: generation)
            }
        }
    }

    private func calculateAnimationDuration(from startFrame: NSRect, to targetFrame: NSRect) -> TimeInterval {
        let deltaX = abs(targetFrame.minX - startFrame.minX)
        let deltaY = abs(targetFrame.minY - startFrame.minY)

        let horizontalDuration = deltaX > 0 ? Double(deltaX / AnimationConfig.horizontalVelocity) : 0
        let verticalDuration = deltaY > 0 ? Double(deltaY / AnimationConfig.verticalVelocity) : 0

        let calculatedDuration = max(horizontalDuration, verticalDuration)

        return max(AnimationConfig.minDuration, min(AnimationConfig.maxDuration, calculatedDuration))
    }

    private func easeInEaseOut(_ t: Double) -> Double {
        return t * t * (3.0 - 2.0 * t)
    }

    private func resetAnimationState(for generation: Int) {
        guard generation == animationGeneration else { return }
        isAnimating = false
        currentAnimationStartFrame = nil
        currentAnimationTargetFrame = nil
        animationStartTime = nil
        accumulatedMovements.removeAll()
    }
}
