import Foundation
import Security

/// HTTPS 证书固定：外网花生壳链路用自签证书，只信任 App 内置的这一张。
/// 直接比对服务端 leaf 证书字节，不走系统信任链评估——自签证书是 CA:FALSE，
/// 设为 anchor 后 SecTrustEvaluate 会失败，导致合法连接被误杀。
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
              let pinned = pinnedData,
              SecCertificateCreateWithData(nil, pinned as CFData) != nil else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        // 只比对 leaf 证书字节是否完全一致。中间人没有私钥，无法伪造这张证书。
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = chain.first,
              (SecCertificateCopyData(leaf) as Data) == pinned else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}
