import Foundation
import Security

/// HTTPS 证书固定：外网花生壳链路用自签证书，只信任 App 内置的这一张。
/// 抓包者即使诱导手机装了根证书也无法通过校验（pinning 比对 leaf 证书）。
final class TLSPinningDelegate: NSObject, URLSessionDelegate {
    static let shared = TLSPinningDelegate()

    private let pinnedData: Data? = {
        guard let url = Bundle.main.url(forResource: "server", withExtension: "cer"),
              let data = try? Data(contentsOf: url) else { return nil }
        return data
    }()

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust,
              let pinned = pinnedData else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        // 固定证书必须能解析
        guard let pinnedCert = SecCertificateCreateWithData(nil, pinned as CFData) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        // 先让系统建立证书链（自签证书会被系统拒绝，但我们自己比对 leaf）
        SecTrustSetAnchorCertificates(trust, [pinnedCert] as CFArray)
        SecTrustSetAnchorCertificatesOnly(trust, true)

        var error: CFError?
        let trusted = SecTrustEvaluateWithError(trust, &error)
        guard trusted else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        // 再确认 leaf 证书与内置证书字节完全一致（防止同 CA 签发的其他证书）
        if let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
           let leaf = chain.first,
           SecCertificateCopyData(leaf) as Data == pinned {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }
}
