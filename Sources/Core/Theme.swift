import SwiftUI
import UIKit

enum Theme {
    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    static let background = dynamic(light: 0xF4F5F7, dark: 0x121417)
    static let card = dynamic(light: 0xFFFFFF, dark: 0x1C1F24)
    static let text = dynamic(light: 0x1F2329, dark: 0xE8EAED)
    static let muted = dynamic(light: 0x8A9099, dark: 0x8A9099)
    static let line = dynamic(light: 0xE5E8EC, dark: 0x2E3238)
    static let soft = dynamic(light: 0xF0F2F5, dark: 0x24272D)

    static let accent = Color(hex: 0x2563EB)
    static let play = Color(hex: 0x0F766E)
    static let danger = Color(hex: 0xDC2626)
    static let ok = Color(hex: 0x16A34A)
    static let warn = Color(hex: 0xD97706)
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        let red = CGFloat((hex >> 16) & 0xFF) / 255
        let green = CGFloat((hex >> 8) & 0xFF) / 255
        let blue = CGFloat(hex & 0xFF) / 255
        self.init(red: red, green: green, blue: blue, alpha: 1)
    }
}
