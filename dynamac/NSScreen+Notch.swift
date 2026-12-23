import AppKit

extension NSScreen {
    /// The size of the hardware notch, or nil on a screen without one.
    var notchSize: CGSize? {
        guard safeAreaInsets.top > 0,
              let left = auxiliaryTopLeftArea,
              let right = auxiliaryTopRightArea
        else { return nil }

        return CGSize(width: frame.width - left.width - right.width, height: safeAreaInsets.top)
    }

    var islandGeometry: IslandGeometry {
        // visibleFrame reaches the top when the menu bar is hidden, so never go below its standard height.
        let menuBarHeight = max(frame.maxY - visibleFrame.maxY, NSStatusBar.system.thickness)
        return IslandGeometry(screenFrame: frame, notch: notchSize, menuBarHeight: menuBarHeight)
    }
}
