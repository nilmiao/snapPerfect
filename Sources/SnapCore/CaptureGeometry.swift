import CoreGraphics

/// 坐标换算：AppKit 屏幕坐标原点在主屏左下角、y 向上；screencapture -R 用的是主屏左上角、y 向下。
public enum CaptureGeometry {
    public static func topLeftRect(cocoaFrame f: CGRect, primaryScreenHeight h: CGFloat) -> CGRect {
        CGRect(x: f.minX, y: h - f.maxY, width: f.width, height: f.height)
    }

    /// screencapture -R 参数，取整
    public static func rectArgument(_ r: CGRect) -> String {
        "\(Int(r.minX.rounded())),\(Int(r.minY.rounded())),\(Int(r.width.rounded())),\(Int(r.height.rounded()))"
    }
}
