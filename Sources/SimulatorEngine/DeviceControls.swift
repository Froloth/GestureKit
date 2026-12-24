import Foundation
import GestureCore

extension DeviceController {
    /// 기기 카탈로그로 정한 이 기기의 프로필(기기군, 크라운, 버튼 HID usage, 리모컨, 힌지).
    public var profile: ResolvedDeviceProfile { DeviceCatalogStore.shared.resolve(DeviceDescriptor(session: session)) }

    /// 기기군별 조작을 실행한다.
    public var family: DeviceFamily { profile.family }

    /// 이 기기에서 쓸 수 있는 조작인지.
    public func supports(_ control: DeviceControl) -> Bool {
        let profile = self.profile
        switch control {
        case .hinge: return isFoldable
        case .crown, .crownPress: return profile.crown != nil
        case .sideButton: return profile.button("side") != nil
        case .actionButton: return profile.button("action") != nil
        case .cameraControl: return profile.button("camera") != nil
        case .watchGesture: return profile.family == .watch
        case .remote: return profile.remote
        }
    }

    public func apply(_ control: DeviceControl) throws {
        guard supports(control) else { throw GestureHubError(String(localized: "\(name)에서는 \(control.summary)을(를) 쓸 수 없습니다")) }
        let profile = self.profile
        switch control {
        case .hinge(let position, let duration):
            try setHinge(position: position, duration: duration)
        case .crown(let steps):
            // 한 번에 크게 보내면 한 칸만 움직이므로 칸마다 나눠 보낸다.
            let count = abs(try SimulatorInputLimits.crownSteps(steps))
            let sign: Double = steps >= 0 ? 1 : -1
            for _ in 0..<count {
                if profile.crown?.kind == .dial {
                    try session.sendDigitalDialDelta(sign)
                } else {
                    try session.sendDigitalCrownDelta(sign)
                }
                Thread.sleep(forTimeInterval: 0.03)
            }
        case .crownPress(let hold):
            if let press = profile.crown?.press {
                // Watch 크라운 누름은 소비자 페이지 Home(0x0C/0x40). DeviceKit 크롬 정의와 같다.
                try hid(page: press.page, usage: press.usage, hold: hold)
            } else {
                // Vision Pro 다이얼 누름은 전용 메시지로 보낸다.
                try session.sendDialPressDown(true)
                Thread.sleep(forTimeInterval: max(0.05, hold))
                try session.sendDialPressDown(false)
            }
        case .sideButton(let hold):
            try hid(profile.button("side"), hold: hold)
        case .actionButton(let hold):
            try hid(profile.button("action"), hold: hold)
        case .cameraControl:
            try hid(profile.button("camera"), hold: 0.1)
        case .watchGesture(let gesture):
            switch gesture {
            case .doubleTap:
                // watchOS primary hand gesture Darwin notification + Space/Select confirmation fallback
                try? session.postDarwinNotification("com.apple.Carousel.handGesture.doubleTap")
                try key(0x2C, down: true)
                Thread.sleep(forTimeInterval: 0.05)
                try key(0x2C, down: false)
            case .wristFlick:
                try? session.postDarwinNotification("com.apple.Carousel.handGesture.wristFlick")
                try key(0x29, down: true)
                Thread.sleep(forTimeInterval: 0.05)
                try key(0x29, down: false)
            }
        case .remote(let button):
            if let usage = button.keyUsage {
                try key(usage, down: true)
                Thread.sleep(forTimeInterval: 0.06)
                try key(usage, down: false)
            } else {
                try press(.home, hold: 0.1)
            }
        }
    }

    private func hid(_ usage: HIDUsage?, hold: Double) throws {
        guard let usage else { throw GestureHubError(String(localized: "\(name)의 기기 프로필에 이 버튼이 없습니다")) }
        try hid(page: usage.page, usage: usage.usage, hold: hold)
    }

    private func hid(page: UInt32, usage: UInt32, hold: Double) throws {
        try hidUsage(page: page, usage: usage, down: true)
        Thread.sleep(forTimeInterval: max(0.05, hold))
        try hidUsage(page: page, usage: usage, down: false)
    }
}
