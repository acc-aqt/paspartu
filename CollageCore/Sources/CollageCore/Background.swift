import CoreGraphics

extension PageColor {
    /// Converts a color of any color space to sRGB. Colors outside it become the closest one inside. In steps of
    /// 1/255, so that a color stays the same on its way to the color picker and back. Nil for patterns.
    public init?(_ color: CGColor) {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let converted = color.converted(to: space, intent: .defaultIntent, options: nil),
              let components = converted.components, components.count >= 3 else { return nil }
        let steps = components.prefix(3).map { (min(max($0, 0), 1) * 255).rounded() / 255 }
        self.init(red: steps[0], green: steps[1], blue: steps[2])
    }

    public var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: 1) }
}

extension Editor {
    /// Changes that follow each other directly are one undo step, because the color picker sends one for every
    /// movement of the pointer.
    public func changeBackground(to color: PageColor) {
        guard color != project.background else { return }
        endGestures()
        let continues = project == lastBackgroundChange && !canRedo
        perform([.setBackground(color)], joiningLastStep: continues)
        lastBackgroundChange = continues && dropLastStepIfEmpty() ? nil : project
    }

    /// Call this when the color picker closes. The next change is a new undo step.
    public func endBackgroundChange() {
        lastBackgroundChange = nil
    }
}
