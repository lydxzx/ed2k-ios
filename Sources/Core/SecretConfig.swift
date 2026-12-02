import Foundation

/// 内置访问凭证与服务端点。
///
/// 设计目标：隐藏链路。所有字符串以 XOR 字节数组形式存储，编译后的二进制里
/// 搜不到域名和 token 明文；App 运行时才解码。外人即使拿到 IPA 或抓包，也
/// 无法直接读出服务器地址与凭证。
///
/// 端点策略：局域网优先（快、不走公网），失败自动切到花生壳域名（外出可用）。
enum SecretConfig {
    // XOR 掩码。改这里会同时影响三个数组的解码。
    private static let mask: UInt8 = 0x5A

    // "http://192.168.1.28:8777"
    private static let localBytes: [UInt8] = [
        50, 46, 46, 42, 96, 117, 117, 107, 99, 104, 116, 107, 108, 98, 116, 107, 116, 104, 98, 96, 98, 109, 109, 109
    ]

    // "https://13326ic3yv615.vicp.fun:8443"（非标端口避开家宽 443 封锁，自签证书 + pinning）
    private static let wanBytes: [UInt8] = [
        50, 46, 46, 42, 41, 96, 117, 117, 107, 105, 105, 104, 108, 51, 57, 105, 35, 44, 108, 107, 111, 116, 44, 51, 57, 42, 116, 60, 47, 52, 96, 98, 110, 110, 105
    ]

    // 访问 token（43 字节）
    private static let tokenBytes: [UInt8] = [
        31, 50, 57, 43, 119, 98, 25, 110, 29, 23, 107, 29, 20, 105, 111, 49, 20, 19, 29, 110, 61, 5, 55, 46, 28, 46, 20, 52, 59, 2, 44, 53, 32, 24, 48, 98, 12, 61, 119, 27, 62, 20, 45
    ]

    private static func decode(_ bytes: [UInt8]) -> String {
        String(decoding: bytes.map { $0 ^ mask }, as: UTF8.self)
    }

    static let accessToken = decode(tokenBytes)
    static let endpoints: [URL] = [decode(localBytes), decode(wanBytes)].compactMap { URL(string: $0) }

    /// 附加 token 到 URL（播放器无法带 header，用查询参数 _t）。
    static func authed(_ url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        var items = components.queryItems ?? []
        if !items.contains(where: { $0.name == "_t" }) {
            items.append(URLQueryItem(name: "_t", value: accessToken))
        }
        components.queryItems = items
        return components.url ?? url
    }
}
