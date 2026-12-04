import Foundation
#if canImport(Security)
import Security
#endif

public enum EvaID {
    /// 8 lowercase hex characters — short enough for socket paths, random enough for one Mac.
    public static func short() -> String {
        hex(byteCount: 4)
    }

    /// Random secret for bearer tokens (gateway pairing, broker identity).
    public static func secret(prefix: String = "eva") -> String {
        "\(prefix)_\(hex(byteCount: 32))"
    }

    public static func hex(byteCount: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        #if canImport(Security)
        let status = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        if status != errSecSuccess {
            for index in bytes.indices { bytes[index] = UInt8.random(in: 0...255) }
        }
        #else
        // The system generator reads the kernel's CSPRNG (getrandom) on Linux.
        var generator = SystemRandomNumberGenerator()
        for index in bytes.indices { bytes[index] = generator.next() }
        #endif
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}
