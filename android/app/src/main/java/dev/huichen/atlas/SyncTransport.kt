package dev.huichen.atlas

import java.net.InetAddress
import okhttp3.HttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response

internal object SyncTransport {
  fun execute(client: OkHttpClient, initial: Request, authenticated: Boolean, beforeRequest: () -> Unit = {}): Response {
    var request = initial
    for (redirects in 0..3) {
      beforeRequest()
      val response = client.newCall(request).execute()
      if (response.code !in listOf(301, 302, 303, 307, 308) || redirects == 3) return response
      val target = response.header("Location")?.let(request.url::resolve) ?: return response
      if (!canFollow(request.url, target, request.method, response.code, authenticated)) return response
      response.close()
      request = request.newBuilder().url(target).build()
    }
    error("Redirect limit exhausted")
  }

  fun canFollow(from: HttpUrl, to: HttpUrl, method: String, code: Int, authenticated: Boolean): Boolean {
    if (to.encodedUsername.isNotEmpty() || to.encodedPassword.isNotEmpty()) return false
    if (!authenticated) return to.isHttps
    if (from.scheme != to.scheme || from.host != to.host || from.port != to.port) return false
    return method == "GET" || method == "HEAD" || code == 307 || code == 308
  }

  fun permitsDavHTTP(host: String): Boolean {
    val h = host.trim('[', ']').lowercase().removeSuffix(".")
    if (':' in h) {
      // A colon cannot occur in a DNS hostname. This parses only IPv6 literals, without a DNS lookup.
      val ip = runCatching { InetAddress.getByName(h.substringBefore('%')).address }.getOrNull() ?: return false
      if (ip.size == 4) return privateIPv4(ip.map { it.toInt() and 0xff })
      val first = ip[0].toInt() and 0xff
      val second = ip[1].toInt() and 0xff
      return (first and 0xfe) == 0xfc || (first == 0xfe && (second and 0xc0) == 0x80) ||
        (ip.take(15).all { it == 0.toByte() } && ip[15] == 1.toByte())
    }
    val parts = h.split('.')
    if (parts.size == 4 && parts.all { part -> part.isNotEmpty() && part.all { it in '0'..'9' } }) {
      val ip = parts.mapNotNull { it.toIntOrNull()?.takeIf { octet -> octet in 0..255 } }
      return ip.size == 4 && parts.zip(ip).all { (part, byte) -> part == byte.toString() } && privateIPv4(ip)
    }
    return h.endsWith(".local") || h == "localhost"
  }

  private fun privateIPv4(ip: List<Int>) = ip[0] == 10 || ip[0] == 127 || (ip[0] == 172 && ip[1] in 16..31) ||
    (ip[0] == 192 && ip[1] == 168) || (ip[0] == 169 && ip[1] == 254)
}
