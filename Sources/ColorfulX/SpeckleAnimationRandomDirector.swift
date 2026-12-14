open class SpeckleAnimationRandomDirector: SpeckleAnimationDirector {
    override open func initializeSpeckle(_ speckle: inout AnimatedMulticolorGradientView.Speckle, index _: Int) {
        let (x, y) = (Double.random(in: 0...1), Double.random(in: 0...1))
        speckle.position.setCurrent(.init(x: x, y: y))
        speckle.position.setTarget(.init(x: x, y: y))
        view?.renderInputWasModified = true
    }

    override open func updateSpeckle(
        _ speckle: inout AnimatedMulticolorGradientView.Speckle, index: Int, deltaTime: Double
    ) {
        guard let view else { return }
        let moveDelta = deltaTime * view.speed * 0.5
        if moveDelta > 0 { speckle.position.update(withDeltaTime: moveDelta) }
        let (x, y) = (speckle.position.x.context, speckle.position.y.context)
        if abs(x.currentPos - x.targetPos) < 0.125 || abs(y.currentPos - y.targetPos) < 0.125 {
            speckle.position.setTarget(.init(x: Double.random(in: 0...1), y: Double.random(in: 0...1)))
            view.renderInputWasModified = true
        }
    }
}
