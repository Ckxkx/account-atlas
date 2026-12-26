import Darwin
import Foundation

/// Networking policy for sync requests. Authenticated requests stay at their configured origin.
final class SyncRedirectPolicy: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  private let authenticated: Bool
  init(authenticated: Bool) { self.authenticated = authenticated }

  static func session(authenticated: Bool) -> URLSession {
    let config = URLSessionConfiguration.ephemeral
    config.httpShouldSetCookies = false
    config.httpCookieStorage = nil
    config.urlCredentialStorage = nil
    return URLSession(configuration: config, delegate: SyncRedirectPolicy(authenticated: authenticated), delegateQueue: nil)
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
    guard let source = response.url, let target = request.url, target.host != nil, target.user == nil, target.password == nil else { completionHandler(nil); return }
    let method = task.originalRequest?.httpMethod ?? "GET"
    if authenticated {
      let port: (URL) -> Int = { $0.port ?? ($0.scheme?.lowercased() == "https" ? 443 : 80) }
      guard source.scheme?.lowercased() == target.scheme?.lowercased(), source.host?.lowercased() == target.host?.lowercased(),
            port(source) == port(target), request.httpMethod == method,
            method == "GET" || method == "HEAD" || [307, 308].contains(response.statusCode),
            ["If-Match", "If-None-Match"].allSatisfy({ name in
              task.originalRequest?.value(forHTTPHeaderField: name) == request.value(forHTTPHeaderField: name)
            }) else { completionHandler(nil); return }
    } else if target.scheme?.lowercased() != "https" {
      completionHandler(nil); return
    }
    completionHandler(request)
  }
}

/// Local-only cleartext WebDAV. Numeric public addresses must use HTTPS just like public DNS names.
enum DavHostPolicy {
  static func permitsHTTP(_ host: String) -> Bool {
    let name = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]")).lowercased()
    let h = name.hasSuffix(".") ? String(name.dropLast()) : name
    if h.contains(":") {
      let address = String(h.prefix { $0 != "%" })
      var ip = in6_addr()
      guard inet_pton(AF_INET6, address, &ip) == 1 else { return false }
      let bytes = withUnsafeBytes(of: &ip) { Array($0) }
      if bytes.prefix(10).allSatisfy({ $0 == 0 }) && bytes[10] == 0xff && bytes[11] == 0xff {
        return privateIPv4(Array(bytes.suffix(4)))
      }
      return (bytes[0] & 0xfe) == 0xfc || (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80)
        || (bytes.prefix(15).allSatisfy { $0 == 0 } && bytes[15] == 1)
    }
    let parts = h.split(separator: ".", omittingEmptySubsequences: false)
    if parts.count == 4, parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }) {
      let bytes = parts.compactMap { UInt8($0) }
      guard bytes.count == 4, zip(parts, bytes).allSatisfy({ String($0.1) == String($0.0) }) else { return false }
      return privateIPv4(bytes)
    }
    return h.hasSuffix(".local") || h == "localhost"
  }

  private static func privateIPv4(_ ip: [UInt8]) -> Bool {
    ip[0] == 10 || ip[0] == 127 || (ip[0] == 172 && (16...31).contains(ip[1]))
      || (ip[0] == 192 && ip[1] == 168) || (ip[0] == 169 && ip[1] == 254)
  }
}
