import AppKit
import SwiftUI

@MainActor
enum MenuBarStatusRenderer {
    struct AgentMeter: Sendable {
        let label: String
        let accent: NSColor
        let fiveHourPercent: Double
        let sevenDayPercent: Double
    }

    struct RenderedStatus {
        let image: NSImage
        let size: NSSize
    }

    static func render(from store: TelemetryStore) -> RenderedStatus {
        var meters: [AgentMeter] = []

        let ag = store.quotaSnapshot(for: .antigravityGemini)
        meters.append(AgentMeter(
            label: "G",
            accent: NSColor(srgbRed: 0.13, green: 0.95, blue: 0.66, alpha: 1.0),
            fiveHourPercent: ag.remaining5hPercent,
            sevenDayPercent: ag.remaining7dPercent
        ))

        let cl = store.quotaSnapshot(for: .antigravityClaude)
        if cl.calls7d > 0 {
            meters.append(AgentMeter(
                label: "C",
                accent: NSColor(srgbRed: 0.22, green: 0.74, blue: 0.97, alpha: 1.0),
                fiveHourPercent: cl.remaining5hPercent,
                sevenDayPercent: cl.remaining7dPercent
            ))
        }

        let cx = store.quotaSnapshot(for: .codex)
        meters.append(AgentMeter(
            label: "X",
            accent: NSColor(srgbRed: 0.96, green: 0.62, blue: 0.04, alpha: 1.0),
            fiveHourPercent: cx.remaining5hPercent,
            sevenDayPercent: cx.remaining7dPercent
        ))

        let gc = store.quotaSnapshot(for: .geminiCLI)
        if gc.calls7d > 0 {
            meters.append(AgentMeter(
                label: "GC",
                accent: NSColor(srgbRed: 0.66, green: 0.33, blue: 0.97, alpha: 1.0),
                fiveHourPercent: gc.remaining5hPercent,
                sevenDayPercent: gc.remaining7dPercent
            ))
        }

        return drawMeters(meters)
    }

    private static func drawMeters(_ meters: [AgentMeter]) -> RenderedStatus {
        let scale: CGFloat = 2.0
        let height: CGFloat = 18.0

        // Speedmeter-proportioned 2-row 7-segment bars
        let segCount = 7
        let segW: CGFloat = 2.0
        let segGap: CGFloat = 1.0
        let meterW = CGFloat(segCount) * segW + CGFloat(segCount - 1) * segGap // 20.0pt
        let segH: CGFloat = 7.0
        let rowGap: CGFloat = 1.5
        let bottomBarY: CGFloat = (height - (segH * 2 + rowGap)) / 2.0 // 1.25pt
        let topBarY: CGFloat = bottomBarY + segH + rowGap // 9.75pt

        let agentFont = NSFont.monospacedSystemFont(ofSize: 9.0, weight: .heavy)
        let pctFont = NSFont.monospacedDigitSystemFont(ofSize: 7.5, weight: .semibold)
        let pctColW: CGFloat = 24.0
        let agentGap: CGFloat = 2.0
        let pctBarGap: CGFloat = 2.5
        let groupGap: CGFloat = 6.5

        var totalWidth: CGFloat = 2.0
        var agentWidths: [CGFloat] = []
        for (idx, meter) in meters.enumerated() {
            let size = (meter.label as NSString).size(withAttributes: [.font: agentFont])
            let w = ceil(size.width)
            agentWidths.append(w)
            totalWidth += w + agentGap + pctColW + pctBarGap + meterW
            if idx < meters.count - 1 {
                totalWidth += groupGap
            }
        }
        totalWidth += 2.0

        let ptSize = NSSize(width: totalWidth, height: height)
        let pxW = Int(ceil(totalWidth * scale))
        let pxH = Int(ceil(height * scale))

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pxW,
            pixelsHigh: pxH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return RenderedStatus(image: NSImage(size: ptSize), size: ptSize)
        }
        rep.size = ptSize

        let textShadow = NSShadow()
        textShadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        textShadow.shadowBlurRadius = 1.0
        textShadow.shadowOffset = NSSize(width: 0, height: -0.5)

        let rightStyle = NSMutableParagraphStyle()
        rightStyle.alignment = .right

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            // rep.size already gives this AppKit context a 2x point-to-pixel
            // transform. Applying another 2x here doubles and clips the meters.

            let color5h = NSColor(srgbRed: 0.92, green: 0.50, blue: 0.94, alpha: 1.0)
            let color7d = NSColor(srgbRed: 0.34, green: 0.67, blue: 0.96, alpha: 1.0)
            let colorOff = NSColor.black.withAlphaComponent(0.18)

            var cursorX: CGFloat = 2.0

            for (idx, meter) in meters.enumerated() {
                // Agent letter centered vertically
                let aW = agentWidths[idx]
                let aSize = (meter.label as NSString).size(withAttributes: [.font: agentFont])
                let aY = (height - aSize.height) / 2.0
                let aAttrs: [NSAttributedString.Key: Any] = [
                    .font: agentFont,
                    .foregroundColor: meter.accent,
                    .shadow: textShadow
                ]
                (meter.label as NSString).draw(at: NSPoint(x: cursorX, y: aY), withAttributes: aAttrs)
                cursorX += aW + agentGap

                // Stacked 5h (top) & 7d (bottom) percentages aligned with bar rows
                let pct5h = shortPct(meter.fiveHourPercent)
                let pct7d = shortPct(meter.sevenDayPercent)
                let pctAttrs: [NSAttributedString.Key: Any] = [
                    .font: pctFont,
                    .foregroundColor: NSColor.white,
                    .paragraphStyle: rightStyle,
                    .shadow: textShadow
                ]

                let topTextRect = CGRect(x: cursorX, y: 8.5, width: pctColW, height: 9.5)
                let botTextRect = CGRect(x: cursorX, y: 0.0, width: pctColW, height: 9.5)
                (pct5h as NSString).draw(in: topTextRect, withAttributes: pctAttrs)
                (pct7d as NSString).draw(in: botTextRect, withAttributes: pctAttrs)

                cursorX += pctColW + pctBarGap

                // 2-row 7-segment pill bars
                let lit5h = litSegments(percent: meter.fiveHourPercent, count: segCount)
                let lit7d = litSegments(percent: meter.sevenDayPercent, count: segCount)

                for i in 0..<segCount {
                    let sx = cursorX + CGFloat(i) * (segW + segGap)

                    let topRect = CGRect(x: sx, y: topBarY, width: segW, height: segH)
                    let topPath = halfRoundedPath(rect: topRect, roundTop: true, radius: segW / 2.0)
                    (i < lit5h ? color5h : colorOff).setFill()
                    topPath.fill()

                    let botRect = CGRect(x: sx, y: bottomBarY, width: segW, height: segH)
                    let botPath = halfRoundedPath(rect: botRect, roundTop: false, radius: segW / 2.0)
                    (i < lit7d ? color7d : colorOff).setFill()
                    botPath.fill()
                }

                cursorX += meterW + groupGap
            }
        }
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: ptSize)
        image.addRepresentation(rep)
        image.isTemplate = false
        return RenderedStatus(image: image, size: ptSize)
    }

    private static func shortPct(_ value: Double) -> String {
        let clamped = max(0, min(100, Int(value.rounded())))
        return "\(clamped)%"
    }

    private static func litSegments(percent: Double, count: Int) -> Int {
        let clamped = max(0.0, min(100.0, percent))
        if clamped <= 0.0 { return 0 }
        let raw = Int((clamped / 100.0 * Double(count)).rounded())
        return max(1, min(count, raw))
    }

    private static func halfRoundedPath(rect: CGRect, roundTop: Bool, radius: CGFloat) -> NSBezierPath {
        let r = min(radius, rect.width / 2.0, rect.height / 2.0)
        let path = NSBezierPath()
        if roundTop {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.line(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.line(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
            path.appendArc(
                withCenter: CGPoint(x: rect.maxX - r, y: rect.maxY - r),
                radius: r,
                startAngle: 0,
                endAngle: 90,
                clockwise: false
            )
            path.line(to: CGPoint(x: rect.minX + r, y: rect.maxY))
            path.appendArc(
                withCenter: CGPoint(x: rect.minX + r, y: rect.maxY - r),
                radius: r,
                startAngle: 90,
                endAngle: 180,
                clockwise: false
            )
            path.close()
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.line(to: CGPoint(x: rect.minX, y: rect.minY + r))
            path.appendArc(
                withCenter: CGPoint(x: rect.minX + r, y: rect.minY + r),
                radius: r,
                startAngle: 180,
                endAngle: 270,
                clockwise: false
            )
            path.line(to: CGPoint(x: rect.maxX - r, y: rect.minY))
            path.appendArc(
                withCenter: CGPoint(x: rect.maxX - r, y: rect.minY + r),
                radius: r,
                startAngle: 270,
                endAngle: 360,
                clockwise: false
            )
            path.line(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.close()
        }
        return path
    }
}
