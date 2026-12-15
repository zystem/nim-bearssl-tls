## Fuzz target: `parsePeerCert`, the reader of the certificate a stranger sends.
##
## libFuzzer calls `LLVMFuzzerTestOneInput` with the bytes it made; the target calls the same
## entry point as a program does, and checks what the page of `parsePeerCert` promises whatever the
## input was (docs/api.md): the certificate and its fingerprint come back unchanged, `authenticated`
## is true exactly when there was an input, no name holds a control character or is empty, a
## commonName is UTF-8, an iPAddress entry is an address, and no kind of name has more than 1000
## entries. A crash, a read past the end (AddressSanitizer), an undefined operation (UBSan), a leak
## (LeakSanitizer) or a broken promise (`doAssert`, which stops the program under `--panics:on`) is
## a finding.
##
## Build and run: `python3 -I tools/fuzz.py build peer_cert` and `python3 -I tools/fuzz.py run
## peer_cert --seconds 60` (clang with libFuzzer; docs/fuzzing.md).
##
## Weak form, said plainly: the target checks the promises above, not that the names are the ones
## in the certificate; a differential target against another X.509 reader would.

import std/[net, unicode]
import bearssl_tls/peerid
import bearssl/abi/bearssl_hash

proc NimMain() {.importc: "NimMain", cdecl.}

proc LLVMFuzzerInitialize(argc: ptr cint; argv: ptr ptr cstring): cint {.exportc, cdecl.} =
  NimMain()               # the runtime, because libFuzzer owns `main`
  0

proc sha256Hex(d: openArray[byte]): string =
  var ctx: Sha256Context
  sha256Init(ctx)
  if d.len > 0: sha256Update(ctx, d[0].unsafeAddr, csize_t(d.len))
  var h: array[32, byte]
  sha256Out(ctx, h[0].addr)
  const hexd = "0123456789abcdef"
  for b in h:
    result.add hexd[int(b shr 4)]
    result.add hexd[int(b and 15)]

proc check(id: PeerIdentity; der: seq[byte]) =
  doAssert id.certDer == der, "certDer is not the input"
  doAssert id.fingerprint == sha256Hex(der), "the fingerprint is not the SHA-256 of the input"
  doAssert id.authenticated == (der.len > 0), "authenticated differs from 'there was an input'"
  proc clean(s: string) =
    for c in s:
      doAssert c >= ' ' and c != '\x7f', "a control character in a name"
  clean id.subject
  for n in id.dnsNames: doAssert n.len > 0, "an empty dNSName"; clean n
  for n in id.uris: doAssert n.len > 0, "an empty URI"; clean n
  for n in id.emails: doAssert n.len > 0, "an empty email"; clean n
  for n in id.ipAddresses:
    doAssert n.len > 0, "an empty address"
    try: discard parseIpAddress(n)
    except ValueError: doAssert false, "'" & n & "' is not an address"
  for names in [id.dnsNames.len, id.uris.len, id.emails.len, id.ipAddresses.len]:
    doAssert names <= 1000, "more than 1000 names"
  if id.subject.len > 0:
    doAssert validateUtf8(id.subject) == -1, "a commonName that is not UTF-8"

proc LLVMFuzzerTestOneInput(data: ptr UncheckedArray[byte]; size: csize_t): cint
    {.exportc, cdecl.} =
  var der = newSeq[byte](int(size))
  if size > 0: copyMem(addr der[0], data, int(size))
  check(parsePeerCert(der), der)
  0
