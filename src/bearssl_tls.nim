## TLS 1.3 and 1.2 on BearSSL (the zystem/BearSSL fork), I/O-free: the program moves the bytes
## between a `TlsConn` and its socket (see gtls.c). Client and server; the ALPN protocols are
## chosen for each connection (`newClientTls`, `newServerTls`), the versions for a configuration
## (`setVersions`).
##
## A `TlsConfig` is built once and shared read-only by every connection that
## uses it. It is built with the setters (`addTrustedCa`, `setIdentity`, ...) and then
## in use: the first connection made from it, `share`, or a server or channel that is
## given it ends the building, and a setter after that raises `TlsError`. A connection
## points into the arrays of the configuration, so changing them under it would leave
## it with freed memory. To change a configuration, build a new one. The configuration itself (trust anchors, identity, resumable
## sessions) is counted with atomic operations and a connection holds a count
## of its own, so it outlives them. The `TlsConfig` object that points at it is
## a Nim `ref`, and a Nim `ref` must not be copied between threads (ORC counts
## references without atomics): a thread that wants the configuration takes
## `share` of it and uses that object alone. A `TlsConn` is one session, driven
## by the connection that owns it under that connection's lock.

import std/[os, strutils]
# Imported for their {.compile.} pragmas and header paths: gtls.c is written against BearSSL's C
# API, and the Nim mirrors of its structures are not used.
import bearssl/abi/[bearssl_ssl, bearssl_x509, bearssl_pem, bearssl_ec,
                    bearssl_rsa, bearssl_hash, bearssl_rand]

{.compile: currentSourcePath.parentDir / "bearssl_tls" / "gtls.c".}

type
  GtlsConfP = distinct pointer   ## gtls_conf*, opaque
  GtlsConnP = distinct pointer   ## gtls_conn*, opaque

proc isNil(p: GtlsConfP): bool {.borrow.}
proc isNil(p: GtlsConnP): bool {.borrow.}

{.push importc, cdecl, raises: [], gcsafe.}
proc gtls_conf_new(): GtlsConfP
proc gtls_conf_error(c: GtlsConfP): cstring
proc gtls_conf_add_ca(c: GtlsConfP; pem: ptr byte; len: csize_t): clong
proc gtls_conf_set_identity(c: GtlsConfP; chain: ptr byte; chainLen: csize_t;
                            key: ptr byte; keyLen: csize_t): cint
proc gtls_conf_require_client_cert(c: GtlsConfP; on: cint): cint
proc gtls_conf_allow_no_client_cert(c: GtlsConfP; on: cint): cint
proc gtls_conf_set_mlkem(c: GtlsConfP; mode: cint): cint
proc gtls_conf_mlkem(c: GtlsConfP): cint
proc gtls_conf_deny_cert(c: GtlsConfP; sha256: ptr byte): cint
proc gtls_cert_denied(t: GtlsConnP): cint
proc gtls_conf_set_cipher_order(c: GtlsConfP; order: cint): cint
proc gtls_conf_set_lifetime(c: GtlsConfP; seconds: cint): cint
proc gtls_conf_set_versions(c: GtlsConfP; min, max: cuint): cint
proc gtls_conf_freeze(c: GtlsConfP)
proc gtls_conf_frozen(c: GtlsConfP): cint
proc gtls_conf_retain(c: GtlsConfP)
proc gtls_conf_free(c: GtlsConfP)
proc gtls_client_new(c: GtlsConfP; serverName: cstring; alpn: cstringArray;
                     alpnNum: csize_t): GtlsConnP
proc gtls_server_new(c: GtlsConfP; alpn: cstringArray; alpnNum: csize_t): GtlsConnP
proc gtls_free(t: GtlsConnP)
proc gtls_state(t: GtlsConnP): cuint
proc gtls_group(t: GtlsConnP): cint
proc gtls_last_error(t: GtlsConnP): cint
proc gtls_push_records(t: GtlsConnP; data: ptr byte; len: csize_t): csize_t
proc gtls_pull_records(t: GtlsConnP; data: ptr byte; cap: csize_t): csize_t
proc gtls_push_app(t: GtlsConnP; data: ptr byte; len: csize_t): csize_t
proc gtls_flush(t: GtlsConnP)
proc gtls_ready_records(t: GtlsConnP): csize_t
proc gtls_ready_app(t: GtlsConnP): csize_t
proc gtls_pull_app(t: GtlsConnP; data: ptr byte; cap: csize_t): csize_t
proc gtls_close(t: GtlsConnP)
proc gtls_alpn(t: GtlsConnP): cstring
proc gtls_version(t: GtlsConnP): cuint
proc gtls_peer_ok(t: GtlsConnP): cint
proc gtls_peer_cert(t: GtlsConnP; len: ptr csize_t): ptr byte
proc gtls_resumed(t: GtlsConnP): cint
proc gtls_alpn_refused(t: GtlsConnP): cint
{.pop.}

const
  stClosed = 0x0001'u32
  stSendApp = 0x0008'u32

type
  TlsError* = object of CatchableError

  TlsConfigObj = object
    raw: GtlsConfP
  TlsConfig* = ref TlsConfigObj
    ## Trust anchors, our identity and policy. Immutable once in use (see the top of this module).

  PeerState = enum
    psPending     ## the handshake is not done: no application data moves yet
    psVerified    ## ALPN is one of ours (when we asked for it) and the peer is authenticated as required
    psFailed      ## it is not: final, and the connection must be dropped

  TlsConnObj = object
    raw: GtlsConnP
    peer: PeerState
    why: string       ## psFailed: the reason
    protocols: seq[string] ## the ALPN protocols of this connection; empty: no ALPN
    needHybrid: bool  ## the configuration requires the hybrid group X25519MLKEM768
  TlsConn* = ref TlsConnObj

  KeyExchangeGroup* = enum
    ## The group of the key exchange of a connection (`keyExchangeGroup`).
    kxNone = "none"                ## the handshake is not done, or a TLS 1.2 session was resumed
    kxSecp256r1 = "secp256r1"
    kxSecp384r1 = "secp384r1"
    kxSecp521r1 = "secp521r1"
    kxX25519 = "x25519"
    kxX25519Mlkem768 = "X25519MLKEM768"   ## the post-quantum hybrid group
    kxOther = "other"

  TlsVersion* = enum
    ## A version of TLS. `tlsNone` is what `version` says before the handshake is done.
    tlsNone = 0
    tls12 = 0x0303
    tls13 = 0x0304

proc `=destroy`(c: TlsConfigObj) =
  if not c.raw.isNil: gtls_conf_free(c.raw)
proc `=copy`(dst: var TlsConfigObj; src: TlsConfigObj) {.error.}

proc `=destroy`(t: TlsConnObj) =
  if not t.raw.isNil: gtls_free(t.raw)
  `=destroy`(t.why.addr[])   # a type with its own `=destroy` must free its own fields
  `=destroy`(t.protocols.addr[])
proc `=copy`(dst: var TlsConnObj; src: TlsConnObj) {.error.}

proc bytesOf(s: string): ptr byte =
  if s.len > 0: cast[ptr byte](s[0].unsafeAddr) else: nil

type
  CipherOrder* = enum
    ## Which cipher a connection prefers when both ends support several. All
    ## three orders offer the same suites (ECDHE with AES-128/256-GCM or
    ## ChaCha20-Poly1305); only the order differs.
    coAuto        ## AES-GCM first on a CPU with AES-NI and PCLMULQDQ, else ChaCha20
    coAesGcmFirst
    coChaChaFirst

proc newTlsConfig*(): TlsConfig =
  ## An empty configuration, to be filled by ONE thread with the setters below and then used. The
  ## freeze that ends the building is a checked flag, not a lock: a setter that runs while another
  ## thread makes a connection from the same config, or shares it, is a data race. Finish it
  ## before it is given to anybody. The PEM strings you pass stay in your memory (the library
  ## wipes the copies it makes, not yours): overwrite the key when the config is built.
  result = TlsConfig(raw: gtls_conf_new())
  if result.raw.isNil: raise newException(TlsError, "out of memory")

proc fail(c: TlsConfig; what: string) {.noreturn.} =
  raise newException(TlsError, what & ": " & $gtls_conf_error(c.raw))

proc checkBuilding(c: TlsConfig) =
  ## Raises TlsError once the configuration is in use.
  if gtls_conf_frozen(c.raw) != 0:
    raise newException(TlsError, "the TlsConfig is in use (a connection, share, a server or " &
                       "a channel has it) and cannot change: build a new one")

proc freeze*(c: TlsConfig) =
  ## Ends the building: the setters raise TlsError from now on. Servers and channels call this
  ## on the configuration they are given; a connection and `share` do it as well.
  if c != nil: gtls_conf_freeze(c.raw)

proc addTrustedCa*(c: TlsConfig; pem: string) =
  ## Certificates (PEM) that may sign the peer's chain. All of them are added, or, if one is
  ## not valid, none. Raises TlsError once the configuration is in use.
  c.checkBuilding()
  if gtls_conf_add_ca(c.raw, pem.bytesOf, pem.len.csize_t) < 0: c.fail("CA")

proc setIdentity*(c: TlsConfig; certChainPem, privateKeyPem: string) =
  ## Our certificate chain (leaf first) and its key (RSA or EC; PKCS#1, SEC1
  ## or PKCS#8, unencrypted). The key must belong to the first certificate of the chain (EC: the
  ## same public point on the same curve; RSA: what the key signs, the certificate verifies); a key
  ## of another certificate is refused here, not in the handshake. The chain and the key replace the
  ## identity the configuration had (a second call does not add to the first); if either is not
  ## valid, or they do not fit, the configuration is unchanged. Raises TlsError once the
  ## configuration is in use.
  c.checkBuilding()
  if gtls_conf_set_identity(c.raw, certChainPem.bytesOf, certChainPem.len.csize_t,
                            privateKeyPem.bytesOf, privateKeyPem.len.csize_t) != 0:
    c.fail("identity")

proc setCipherOrder*(c: TlsConfig; order: CipherOrder) =
  ## The preferred cipher. On a server this order decides, whatever the client
  ## prefers; on a client it is the order offered. `coAuto` (the default)
  ## picks AES-GCM where the CPU does it in hardware, which is faster, and
  ## ChaCha20-Poly1305 elsewhere, where BearSSL's portable AES is slow.
  c.checkBuilding()
  if gtls_conf_set_cipher_order(c.raw, cint(ord(order))) != 0: c.checkBuilding()

proc share*(c: TlsConfig): TlsConfig =
  ## Another object for the same configuration, with the same resumable
  ## sessions: for a thread (or a connection) that must not touch the reference
  ## count of `c`, which another thread may be changing. The configuration is
  ## freed when the last object made from it and the last connection using it
  ## are gone. `c` is only read, so any number of threads may call `share` on it
  ## at once as long as none of them copies the reference. `share` ends the building of `c`: the
  ## setters raise from then on, and they must not run on another thread at the same moment.
  if c.isNil: return nil
  gtls_conf_retain(c.raw)
  TlsConfig(raw: c.raw)

const defaultSessionLifetime* = 600

proc setSessionLifetime*(c: TlsConfig; seconds: int) =
  ## How long a TLS session may be resumed, which skips the public-key work of
  ## a handshake (a new connection costs about half as much). A server keeps
  ## the sessions of authenticated peers for at most this long and a client
  ## offers the last one for the same server name for as long; 0 turns
  ## resumption off. A resumed session is not checked against the certificate
  ## again, so this is also how long a revoked or expired certificate still
  ## works for a client that already has a session. Default ten minutes.
  c.checkBuilding()
  if gtls_conf_set_lifetime(c.raw, cint(seconds)) != 0: c.checkBuilding()

proc setVersions*(c: TlsConfig; min = tls12; max = tls13) =
  ## The versions a connection made from this configuration may use. Default: 1.2 to 1.3; a
  ## client offers the highest and a server takes the highest both have. `setVersions(tls13,
  ## tls13)` refuses peers without TLS 1.3. Raises TlsError for `tlsNone`, for `min` above `max`,
  ## and once the configuration is in use.
  c.checkBuilding()
  if min == tlsNone or max == tlsNone or min > max:
    raise newException(TlsError, "versions: " & $min & " to " & $max & " is not a range of TLS 1.2 and 1.3")
  if gtls_conf_set_versions(c.raw, cuint(ord(min)), cuint(ord(max))) != 0: c.checkBuilding()

proc requireClientCert*(c: TlsConfig; on = true) =
  ## Server: refuse clients without a certificate that chains to a trusted CA.
  c.checkBuilding()
  if gtls_conf_require_client_cert(c.raw, cint(on)) != 0: c.checkBuilding()

proc allowNoClientCert*(c: TlsConfig; on = true) =
  ## Server that asks for client certificates (`requireClientCert`, or `clientCaPem` of
  ## `tlsServerConfig`): let in a client that shows none. A client that shows a certificate is
  ## still checked against the trusted CAs and the deny list, and one whose certificate does not
  ## pass is refused as before; only "no certificate at all" is new. For a client without one
  ## `peerCert` is empty, and `parsePeerCert` of it is not `authenticated`: the program decides
  ## what such a client may do (it was not authenticated by TLS). Sessions of such clients are not
  ## resumed. Off by default; without `requireClientCert` the server asks for nothing and it does
  ## nothing. Raises TlsError once the configuration is in use.
  c.checkBuilding()
  if gtls_conf_allow_no_client_cert(c.raw, cint(on)) != 0: c.checkBuilding()

proc enableMlkem768*(c: TlsConfig; on = true) =
  ## Offer the hybrid key exchange X25519MLKEM768 (TLS 1.3, post-quantum) and prefer it: a client
  ## offers it next to X25519, a server takes it when the client lists it. Off by default. A peer
  ## that does not have it gets the groups it had before, unless `requireHybridGroup` is on. It
  ## needs about 22 KiB of memory for each connection while it is on, wiped after the handshake.
  ## It does nothing for a configuration that allows TLS 1.2 only. Raises TlsError once the
  ## configuration is in use.
  c.checkBuilding()
  if gtls_conf_mlkem(c.raw) == 2: return      # a requirement is not lowered by this call
  if gtls_conf_set_mlkem(c.raw, cint(on)) != 0: c.checkBuilding()

proc requireHybridGroup*(c: TlsConfig; on = true) =
  ## Turns `enableMlkem768` on and makes a session that did not agree X25519MLKEM768 fail: after
  ## the handshake `checkPeer` raises, and no data moves. This holds for a TLS 1.2 session too
  ## (it has no hybrid group), so a configuration that must be post-quantum is built with
  ## `setVersions(tls13, tls13)`. Off by default. Raises TlsError once the configuration is in use.
  c.checkBuilding()
  if gtls_conf_set_mlkem(c.raw, if on: 2 else: 0) != 0: c.checkBuilding()

proc denyCertificate*(c: TlsConfig; sha256Fingerprint: string) =
  ## A peer that presents the certificate with this SHA-256 fingerprint (of its DER) is refused in
  ## the handshake: its own certificate or any other of the chain it sends. The fingerprint is 64
  ## hex digits, with or without colons, as `openssl x509 -fingerprint -sha256` prints it and as
  ## `PeerIdentity.fingerprint` has it. This is the library's answer to revocation: it reads no CRL
  ## and asks no OCSP responder. The list is part of the configuration, so a change of it needs a
  ## new config and a new server or channel. Raises TlsError for a text that is not a fingerprint
  ## and once the configuration is in use.
  c.checkBuilding()
  var raw: array[32, byte]
  var digits = 0
  for ch in sha256Fingerprint:
    if ch == ':': continue
    let v = case ch
            of '0'..'9': ord(ch) - ord('0')
            of 'a'..'f': ord(ch) - ord('a') + 10
            of 'A'..'F': ord(ch) - ord('A') + 10
            else: -1
    if v < 0 or digits >= 64:
      raise newException(TlsError, "not a SHA-256 fingerprint: " & sha256Fingerprint)
    raw[digits div 2] = byte((int(raw[digits div 2]) shl 4) or v)
    inc digits
  if digits != 64:
    raise newException(TlsError, "not a SHA-256 fingerprint: " & sha256Fingerprint)
  if gtls_conf_deny_cert(c.raw, raw[0].addr) != 0:
    c.checkBuilding()
    c.fail("deny list")

proc tlsClientConfig*(caPem: string; certChainPem = ""; privateKeyPem = "";
                      cipherOrder = coAuto): TlsConfig =
  ## A client trusting `caPem`; with a chain and key it also authenticates itself. The config comes
  ## back finished (build further on one thread only, before its first use: see `newTlsConfig`).
  result = newTlsConfig()
  result.setCipherOrder(cipherOrder)
  result.addTrustedCa(caPem)
  if certChainPem.len > 0: result.setIdentity(certChainPem, privateKeyPem)

proc tlsServerConfig*(certChainPem, privateKeyPem: string; clientCaPem = "";
                      cipherOrder = coAuto): TlsConfig =
  ## A server; with `clientCaPem` clients must present a certificate it signed. The config comes
  ## back finished (build further on one thread only, before its first use: see `newTlsConfig`).
  result = newTlsConfig()
  result.setCipherOrder(cipherOrder)
  result.setIdentity(certChainPem, privateKeyPem)
  if clientCaPem.len > 0:
    result.addTrustedCa(clientCaPem)
    result.requireClientCert()

proc newClientTls*(c: TlsConfig; serverName: string; alpn: openArray[string]): TlsConn =
  ## A client session. `serverName` must match a DNS name (dNSName entry or CN) in the server's
  ## certificate, or, if it is an IP address, an iPAddress entry; no SNI is sent for an IP address.
  ## `alpn` is what the client offers, in its order of preference (at most 8 names of 1 to 255
  ## bytes): the server must select one of them, or the session fails. With `alpn` empty no ALPN
  ## is sent, and whatever the server does about ALPN is accepted.
  let names = if alpn.len > 0: allocCStringArray(alpn) else: nil
  let raw = gtls_client_new(c.raw, serverName.cstring, names, csize_t(alpn.len))
  if names != nil: deallocCStringArray(names)   # the C side keeps copies
  if raw.isNil: c.fail("client session")
  TlsConn(raw: raw, protocols: @alpn, needHybrid: gtls_conf_mlkem(c.raw) == 2)

proc newServerTls*(c: TlsConfig; alpn: openArray[string]): TlsConn =
  ## A server session. `alpn` is what the server accepts, in its order of preference (at most 8
  ## names of 1 to 255 bytes): a client that offers none of them, or no ALPN at all, is refused in
  ## the handshake. With `alpn` empty the server takes no part in ALPN.
  let names = if alpn.len > 0: allocCStringArray(alpn) else: nil
  let raw = gtls_server_new(c.raw, names, csize_t(alpn.len))
  if names != nil: deallocCStringArray(names)
  if raw.isNil: c.fail("server session")
  TlsConn(raw: raw, protocols: @alpn, needHybrid: gtls_conf_mlkem(c.raw) == 2)

# ---------------------------------------------------------------- pump

proc isClosed*(t: TlsConn): bool = (gtls_state(t.raw) and stClosed) != 0

proc alpnFailure(t: TlsConn): string =
  "peer did not negotiate ALPN " & t.protocols.join(" or ")

proc errorMessage*(t: TlsConn): string =
  ## Why the session failed, from BearSSL's error code.
  let e = gtls_last_error(t.raw).int
  if gtls_alpn_refused(t.raw) != 0: return t.alpnFailure
  if gtls_cert_denied(t.raw) != 0: return "TLS: the peer's certificate is on the deny list"
  case e
  of 0: "TLS session closed"
  of 3, 4: "TLS: unsupported protocol version (TLS 1.2 or 1.3 is required)"
  of 29: "TLS: the client presented no certificate"
  of 35: "TLS: the peer presented no certificate"
  of 54: "TLS: certificate expired or not yet valid"
  of 56: "TLS: server name does not match the certificate"
  of 50: "TLS: certificate exceeds a limit (a client certificate of more than 128 KiB)"
  of 62: "TLS: certificate not signed by a trusted CA"
  else:
    if e >= 512: "TLS: sent fatal alert " & $(e - 512)
    elif e >= 256: "TLS: peer sent fatal alert " & $(e - 256)
    else: "TLS error " & $e

proc resumed*(t: TlsConn): bool =
  ## After the handshake: the session was resumed, not made afresh.
  gtls_resumed(t.raw) != 0

proc handshakeDone*(t: TlsConn): bool = (gtls_state(t.raw) and stSendApp) != 0

proc version*(t: TlsConn): TlsVersion =
  ## The version in use once the handshake is done; `tlsNone` before.
  case gtls_version(t.raw)
  of 0x0303: tls12
  of 0x0304: tls13
  else: tlsNone

proc keyExchangeGroup*(t: TlsConn): KeyExchangeGroup =
  ## The group of the key exchange, once the handshake is done (IANA's named groups); `kxNone`
  ## before that, and for a TLS 1.2 session that was resumed (no key exchange was made). A TLS 1.3
  ## session that was resumed has the group of its new key exchange.
  case gtls_group(t.raw)
  of 0: kxNone
  of 23: kxSecp256r1
  of 24: kxSecp384r1
  of 25: kxSecp521r1
  of 29: kxX25519
  of 4588: kxX25519Mlkem768
  else: kxOther

proc alpn*(t: TlsConn): string =
  ## The ALPN protocol the handshake selected; "" without one, and before the handshake is done.
  let p = gtls_alpn(t.raw)
  if p != nil: result = $p

proc settle(t: TlsConn) =
  ## Moves a pending peer to verified or failed as soon as the handshake is done (ALPN, if this
  ## connection has protocols, must be one of them; the peer authenticated as required), or has
  ## failed with an error. Never raises, and never goes back: a failed peer stays failed, however
  ## often it is asked.
  if t.peer != psPending: return
  if t.handshakeDone:
    if t.protocols.len > 0 and t.alpn notin t.protocols:
      t.peer = psFailed
      t.why = t.alpnFailure
    elif t.needHybrid and t.keyExchangeGroup != kxX25519Mlkem768:
      t.peer = psFailed
      t.why = "TLS: the key exchange is not the post-quantum hybrid group X25519MLKEM768 (it is " &
              $t.keyExchangeGroup & ")"
    elif gtls_peer_ok(t.raw) == 0:
      t.peer = psFailed
      t.why = if gtls_cert_denied(t.raw) != 0: "TLS: the peer's certificate is on the deny list"
              else: "peer did not present a trusted certificate"
    else:
      t.peer = psVerified
  elif gtls_last_error(t.raw) != 0:
    # The handshake ended in an error: the engine says which. It need not be closed yet: with
    # TLS 1.3 it holds the fatal alert it still has to send (state SENDREC), and the connection
    # is gone once that has gone, before anyone asks again.
    t.peer = psFailed
    t.why = t.errorMessage

proc checkPeer*(t: TlsConn) =
  ## Raises TlsError if the peer failed: ALPN is not one of ours, the peer did not authenticate as
  ## required, or the handshake ended in an error. Does nothing while the handshake is still
  ## going on, and once the peer is verified. A failure is final: asking again raises again, and
  ## `pullApp` and `pushApp` move no data for a peer that is not verified, so a caller that
  ## ignored the exception (or calls this too late) still sends and receives nothing.
  t.settle()
  if t.peer == psFailed: raise newException(TlsError, t.why)

proc peerCert*(t: TlsConn): seq[byte] =
  ## A server that asks for client certificates: the DER of the certificate of the client, once
  ## the peer is verified (also on a resumed session: it is the certificate of the connection
  ## the session was made on). Empty without mutual TLS, and before the handshake is done.
  t.settle()
  if t.peer != psVerified: return
  var n: csize_t
  let p = gtls_peer_cert(t.raw, n.addr)
  if p != nil and n > 0:
    result = newSeq[byte](int(n))
    copyMem(result[0].addr, p, int(n))

proc pushRecords*(t: TlsConn; data: openArray[byte]): int =
  ## Feeds bytes from the network; returns how many were taken.
  var off = 0
  while off < data.len:
    let n = gtls_push_records(t.raw, data[off].unsafeAddr, csize_t(data.len - off)).int
    if n == 0: break
    off += n
  off

proc pullApp*(t: TlsConn; dst: var seq[byte]) =
  ## Appends the plaintext received so far to `dst`: nothing until the peer is verified, and
  ## TlsError for a peer that failed (see `checkPeer`).
  t.checkPeer()
  if t.peer != psVerified: return
  while true:
    # Room for exactly what is ready (see gtls_ready_app): never ahead of the question.
    let ready = gtls_ready_app(t.raw).int
    if ready == 0: break
    let start = dst.len
    dst.setLenUninit(start + ready)
    let n = gtls_pull_app(t.raw, dst[start].addr, csize_t(ready)).int
    dst.setLen(start + n)
    if n == 0: break

proc pushApp*(t: TlsConn; data: openArray[byte]): int =
  ## Queues plaintext to send; returns how many bytes were taken (0 during the
  ## handshake, and for a peer that is not verified, or failed: nothing goes to a peer that did
  ## not pass `checkPeer`). Call `flush`, then `pullRecords`.
  t.settle()
  if t.peer != psVerified: return 0
  var off = 0
  while off < data.len:
    let n = gtls_push_app(t.raw, data[off].unsafeAddr, csize_t(data.len - off)).int
    if n == 0: break
    off += n
  off

proc flush*(t: TlsConn) = gtls_flush(t.raw)

proc pullRecords*(t: TlsConn): seq[byte] =
  ## Records ready for the network. The result takes the memory of what it holds: the adapters
  ## queue it as it is, and the limit of that queue counts bytes.
  while true:
    let ready = gtls_ready_records(t.raw).int
    if ready == 0: break
    let start = result.len
    result.setLenUninit(start + ready)
    let n = gtls_pull_records(t.raw, result[start].addr, csize_t(ready)).int
    result.setLen(start + n)
    if n == 0: break

proc close*(t: TlsConn) = gtls_close(t.raw)

when defined(gtlsProbe):
  # Tests only (tests/tcryptoimpl.nim, which also compiles gtls.c with -DGTLS_PROBE).
  proc gtls_probe(t: GtlsConnP; what: cstring): cstring {.importc, cdecl.}
  proc implementationOf*(t: TlsConn; what: string): string = $gtls_probe(t.raw, what.cstring)
  proc gtls_probe_tickets(t: GtlsConnP; count, ku: cint; outp: pointer; cap: csize_t): csize_t
    {.importc, cdecl.}
  proc ticketRecord*(t: TlsConn; count: int; keyUpdate = 0): seq[byte] =
    ## Tests only (tests/tmultimsg.nim): one record made with the sending keys of this TLS 1.3
    ## server, holding `count` NewSessionTicket messages. `keyUpdate`: 0 nothing more; 1 or 2 a
    ## KeyUpdate after them (1: nothing asked, 2: the peer must answer), and the sending key of
    ## this connection changes; 3 a KeyUpdate before them, which is not allowed. Empty if the
    ## record cannot be made.
    result = newSeq[byte](2048)
    let n = gtls_probe_tickets(t.raw, count.cint, keyUpdate.cint, result[0].addr,
                               csize_t(result.len)).int
    result.setLen(n)
