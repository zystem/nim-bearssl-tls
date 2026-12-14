## The private key must belong to the first certificate of the chain, and `setIdentity` says so when
## it does not (it used to find out in the handshake, as an alert 47 that tells nothing). In memory.

import ./junit
import std/[unittest, os, strutils]
import bearssl_tls

const certs = currentSourcePath.parentDir / "certs"
proc pem(name: string): string = readFile(certs / name)

proc message(cert, key: string): string =
  ## "" if the pair is accepted, else the text of the TlsError.
  try:
    let c = newTlsConfig()
    c.setIdentity(cert, key)
  except TlsError as e:
    result = e.msg

proc feed(t: TlsConn; data: seq[byte]) =
  var rest = data
  while rest.len > 0:
    let n = t.pushRecords(rest)
    if n == 0: break
    rest = rest[n .. ^1]

proc pump(c, s: TlsConn) =
  for _ in 0 ..< 100:
    let a = c.pullRecords()
    let b = s.pullRecords()
    if a.len == 0 and b.len == 0: break
    s.feed(a)
    c.feed(b)

const mismatch = "the private key does not match the certificate"

suite "certificate and key":
  test "a pair that belongs together is accepted: EC, RSA 2048":
    check message(pem"server.pem", pem"server.key") == ""
    check message(pem"client.pem", pem"client.key") == ""
    check message(pem"rsaserver.pem", pem"rsaserver.key") == ""
    check message(pem"rogue.pem", pem"rogue.key") == ""
    check message(pem"rsa4096.pem", pem"rsa4096.key") == ""        # RSA 4096, self-signed

  test "an EC certificate with the key of another EC certificate":
    check message(pem"server.pem", pem"client.key").endsWith(mismatch)
    check message(pem"client.pem", pem"server.key").endsWith(mismatch)

  test "an RSA certificate with the key of another RSA certificate (2048 and 4096)":
    check message(pem"rsaserver.pem", pem"rsa4096.key").endsWith(mismatch)
    check message(pem"rsa4096.pem", pem"rsaserver.key").endsWith(mismatch)

  test "an EC certificate with an RSA key, and an RSA certificate with an EC key":
    check message(pem"server.pem", pem"rsaserver.key").endsWith(mismatch)
    check message(pem"server.pem", pem"rsa4096.key").endsWith(mismatch)
    check message(pem"rsaserver.pem", pem"server.key").endsWith(mismatch)

  test "the chain is leaf first: the key of the leaf with a chain that starts with the CA":
    check message(pem"server.pem" & pem"ca.pem", pem"server.key") == ""
    check message(pem"ca.pem" & pem"server.pem", pem"server.key").endsWith(mismatch)

  test "tlsServerConfig and tlsClientConfig refuse a wrong pair as well":
    expect TlsError: discard tlsServerConfig(pem"server.pem", pem"client.key")
    expect TlsError: discard tlsClientConfig(pem"ca.pem", pem"client.pem", pem"server.key")

  test "a refused pair leaves the configuration as it was":
    let sc = newTlsConfig()
    sc.setIdentity(pem"server.pem", pem"server.key")
    sc.addTrustedCa(pem"ca.pem")
    expect TlsError: sc.setIdentity(pem"server.pem", pem"rsaserver.key")
    let cc = tlsClientConfig(pem"ca.pem")
    let c = newClientTls(cc, "localhost", ["h2"])
    let s = newServerTls(sc, ["h2"])
    pump(c, s)
    check c.handshakeDone and s.handshakeDone

  test "a key that is not in the PEM, and a certificate that is not one":
    check message(pem"server.pem", "").len > 0
    check message("", pem"server.key").len > 0
    check message(pem"server.key", pem"server.key").len > 0
