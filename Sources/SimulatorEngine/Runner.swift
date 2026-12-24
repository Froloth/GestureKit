import CoreGraphics
import Foundation
import GestureCore
import ImageIO

// MARK: - 화면 비교

public struct ImageComparison: Sendable {
    /// 다른 픽셀 비율(0~1).
    public var differenceRatio: Double
    public var diffImage: CGImage?

    public init(differenceRatio: Double, diffImage: CGImage? = nil) {
        self.differenceRatio = differenceRatio
        self.diffImage = diffImage
    }
}

/// 두 화면을 작게 줄여 비교한다. 렌더링 잡음(안티앨리어싱 등)은 채널 차이 문턱값으로 걸러낸다.
public enum ScreenComparator {
    public static func compare(_ a: CGImage, _ b: CGImage, ignoreTopFraction: Double = 0.06,
                               channelThreshold: Int = 24, width: Int = 360) -> ImageComparison {
        let aspect = Double(a.height) / Double(max(1, a.width))
        let height = max(1, Int(Double(width) * aspect))
        guard let pa = pixels(a, width, height), let pb = pixels(b, width, height) else {
            return ImageComparison(differenceRatio: 1, diffImage: nil)
        }
        let startRow = Int(Double(height) * ignoreTopFraction)
        var diff = [UInt8](repeating: 0, count: width * height * 4)
        var changed = 0
        var counted = 0
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                let ignored = y < startRow
                let d = max(abs(Int(pa[i]) - Int(pb[i])), abs(Int(pa[i + 1]) - Int(pb[i + 1])), abs(Int(pa[i + 2]) - Int(pb[i + 2])))
                let gray = UInt8((Int(pa[i]) + Int(pa[i + 1]) + Int(pa[i + 2])) / 6)
                if ignored {
                    diff[i] = gray; diff[i + 1] = gray; diff[i + 2] = gray + 40; diff[i + 3] = 255
                    continue
                }
                counted += 1
                if d > channelThreshold {
                    changed += 1
                    diff[i] = 255; diff[i + 1] = 40; diff[i + 2] = 60; diff[i + 3] = 255
                } else {
                    diff[i] = gray; diff[i + 1] = gray; diff[i + 2] = gray; diff[i + 3] = 255
                }
            }
        }
        let image = diff.withUnsafeMutableBytes { buffer -> CGImage? in
            guard let ctx = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            return ctx.makeImage()
        }
        return ImageComparison(differenceRatio: counted == 0 ? 0 : Double(changed) / Double(counted), diffImage: image)
    }

    private static func pixels(_ image: CGImage, _ width: Int, _ height: Int) -> [UInt8]? {
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let ok = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return ok ? data : nil
    }

    public static func load(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    public static func save(_ image: CGImage, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try SurfaceImage.png(image).write(to: url, options: .atomic)
    }
}

/// Upper limits for numbers that become integers or sleep times. NaN fails every check.
/// A negative time is not an error: the callers treat it as 0.
package enum SimulatorInputLimits {
    package static func checkDuration(_ seconds: Double) throws {
        guard seconds <= 3_600 else {
            throw GestureHubError("Input duration out of range (at most 3600 seconds)")
        }
    }

    /// Time of a wait step or a touch sample, at most one day.
    package static func nanoseconds(_ seconds: Double) throws -> UInt64 {
        guard seconds <= 86_400 else {
            throw GestureHubError("Time out of range (at most one day)")
        }
        return UInt64(max(0, seconds) * 1_000_000_000)
    }

    /// Number of single crown steps, rounded and at least one. One step takes 30 ms, so the limit is one hour.
    package static func crownSteps(_ value: Double) throws -> Int {
        let count = abs(value).rounded()
        guard count <= 120_000 else {
            throw GestureHubError("Crown steps out of range (at most 120000 in either direction)")
        }
        return max(1, Int(count))
    }
}

/// 터치 시퀀스와 시나리오를 시각에 맞춰 시뮬레이터로 보낸다. 호출한 스레드를 막으므로 백그라운드에서 부른다.
public final class GestureRunner: @unchecked Sendable {
    public let controller: DeviceController
    /// 손가락 위치가 바뀔 때마다 호출된다(빈 배열이면 모두 뗀 상태). 호출 스레드는 실행 스레드다.
    public var onTouches: (([NPoint]) -> Void)?

    public init(controller: DeviceController) {
        self.controller = controller
    }

    public func play(_ sequence: TouchSequence, cancel: CancellationFlag? = nil) throws {
        let times = try sequence.samples.map { try SimulatorInputLimits.nanoseconds($0.t) }
        let start = DispatchTime.now().uptimeNanoseconds
        var lastPoints: [NPoint] = []
        defer {
            if cancel?.isCancelled == true {
                controller.releaseIfNeeded(at: lastPoints)
                onTouches?([])
            }
        }
        for (sample, time) in zip(sequence.samples, times) {
            if cancel?.isCancelled == true { return }
            Self.sleep(until: start + time, cancel: cancel)
            if cancel?.isCancelled == true { return }
            try controller.send(sample)
            lastPoints = sample.points
            onTouches?(sample.phase == .ended ? [] : sample.points)
        }
    }

    public func run(_ action: StepAction, cancel: CancellationFlag? = nil) throws {
        switch action {
        case .gesture(let spec):
            for value in [spec.duration, spec.pressDuration, spec.holdBefore, spec.holdAfter, spec.tapInterval] {
                try SimulatorInputLimits.checkDuration(value)
            }
            try play(spec.plan(geometry: controller.geometry), cancel: cancel)
        case .touches(let sequence):
            try play(sequence, cancel: cancel)
        case .wait(let seconds):
            let time = try SimulatorInputLimits.nanoseconds(seconds)
            Self.sleep(until: DispatchTime.now().uptimeNanoseconds + time, cancel: cancel)
        case .button(let button, let hold):
            try controller.press(button, hold: hold)
        case .text(let text):
            try controller.type(text)
        case .orientation(let orientation):
            try controller.setOrientation(orientation)
        case .shake:
            try controller.shake()
        case .appearance(let dark):
            try controller.setAppearance(dark: dark)
        case .openURL(let url):
            try controller.openURL(url)
        case .launchApp(let bundleID):
            try launchAndWaitUntilReady(bundleID: bundleID)
        case .terminateApp(let bundleID):
            try controller.terminate(bundleID: bundleID)
        case .location(let lat, let lon):
            try controller.setLocation(latitude: lat, longitude: lon)
        case .push(let bundleID, let payload):
            try controller.push(bundleID: bundleID, payload: payload)
        case .privacy(let grant, let service, let bundleID):
            try controller.privacy(grant: grant, service: service, bundleID: bundleID)
        case .statusBarOverride(let on):
            try controller.overrideStatusBar(on)
        case .contentSize(let size):
            try controller.setContentSize(size)
        case .increaseContrast(let on):
            try controller.setIncreaseContrast(on)
        case .control(let control):
            try controller.apply(control)
        case .vision(let action):
            try controller.apply(action)
        case .expectScreen, .captureScreenshot:
            // 테스트 실행(GestureRunner.test)에서 판정한다. 그냥 실행할 때는 화면이 멈추기를 기다리기만 한다.
            _ = try? stableScreen(timeout: 1.5)
        }
    }

    /// 앱을 띄우고 열리는 애니메이션이 끝날 때까지 기다린다. 애니메이션 동안 보낸 터치는 iOS가 무시한다.
    /// 1) 실행 전 화면에서 바뀔 때까지(최대 4초) 2) 다시 멈출 때까지 3) 0.5초 더.
    public func launchAndWaitUntilReady(bundleID: String) throws {
        let before = controller.copySurface().flatMap(SurfaceImage.cgImage(from:))
        try controller.launch(bundleID: bundleID)
        if let before {
            let deadline = Date().addingTimeInterval(4)
            while Date() < deadline {
                Thread.sleep(forTimeInterval: 0.1)
                guard let now = controller.copySurface().flatMap(SurfaceImage.cgImage(from:)) else { break }
                if ScreenComparator.compare(before, now, ignoreTopFraction: 0.06, width: 120).differenceRatio > 0.02 { break }
            }
        }
        _ = try? stableScreen(timeout: 4)
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// 시나리오를 처음부터 끝까지 실행한다. progress는 실행을 시작하는 단계의 번호로 호출된다.
    public func run(_ scenario: Scenario, cancel: CancellationFlag? = nil, progress: ((Int) -> Void)? = nil) throws {
        for (index, step) in scenario.steps.enumerated() where step.enabled {
            if cancel?.isCancelled == true { return }
            progress?(index)
            try run(step.action, cancel: cancel)
            if step.pauseAfter > 0 {
                try run(.wait(step.pauseAfter), cancel: cancel)
            }
        }
    }

    /// 0.25초 간격으로 두 번 같은 화면이 나올 때까지(최대 3초) 기다린 뒤 화면을 돌려준다.
    public func stableScreen(timeout: Double = 3) throws -> CGImage {
        guard var last = controller.copySurface().flatMap(SurfaceImage.cgImage(from:)) else {
            throw GestureHubError(String(localized: "화면을 읽지 못했습니다"))
        }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            Thread.sleep(forTimeInterval: 0.25)
            guard let next = controller.copySurface().flatMap(SurfaceImage.cgImage(from:)) else { break }
            if ScreenComparator.compare(last, next, ignoreTopFraction: 0.06, width: 180).differenceRatio < 0.0005 { return next }
            last = next
        }
        return last
    }

    package static func sleep(until deadline: UInt64, cancel: CancellationFlag?) {
        while true {
            if cancel?.isCancelled == true { return }
            let now = DispatchTime.now().uptimeNanoseconds
            if now >= deadline { return }
            let remaining = deadline - now
            // 마지막 2ms는 짧게 쪼개서 기다려 타이밍 오차를 줄인다.
            let chunk = remaining > 20_000_000 ? 10_000_000 : (remaining > 2_000_000 ? remaining - 1_000_000 : 200_000)
            usleep(useconds_t(chunk / 1000))
        }
    }
}
