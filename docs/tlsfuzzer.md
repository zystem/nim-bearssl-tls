# tlsfuzzer: scripts against a server made with this package

How-to: run the scripts of [tlsfuzzer](https://github.com/tlsfuzzer/tlsfuzzer) against a TLS server
that is built from this package, and what the result means. tlsfuzzer talks to a server as a
client that does things a normal client never does (a bad length, a record of the wrong type, a
missing extension) and checks the answer: the right alert, or a closed connection, or a normal
handshake. It checks the protocol, not the cryptography ([wycheproof.md](wycheproof.md),
[timecop.md](timecop.md) and [dudect.md](dudect.md) do that).

## What runs

- `tests/tlsfuzzer_server.nim`: a small server (127.0.0.1, a test certificate of `tests/certs`, TLS 1.3 or
  TLS 1.2), one child process for each connection. It does what the scripts expect of a server: it
  echoes the application data when what it has read ends with a newline; after an error it sends the
  alert, reads what the peer still sends until nothing comes for 300 ms, and closes. It is a test tool,
  not an example of a server.
- `tools/tlsfuzzer.py`: gets tlsfuzzer and tlslite-ng from git at pinned commits
  (`51aad6e9ae42f5b045fa9b76129fe0746631784d`, `7e95ea1a86c0d42d8d931ff14134d31f01ce1d76`) and the python
  package `ecdsa` 0.19.2 into `build/tlsfuzzer/` (the network is needed the first time), builds the
  server, starts it and runs the scripts. The pins are the same as those of the BearSSL fork's own run.
- `tools/tlsfuzzer-gate.json`: the scripts that must pass, with their arguments and the probes that are
  left out. **A probe that is left out has its reason written there; the runner refuses one that has
  none**, and the JUnit text of the script says how many it left out.

## Run it

```bash
python3 -I tools/tlsfuzzer.py gate
```

It runs the 33 scripts of the gate one after the other (about 7 minutes) and writes
`build/junit/tlsfuzzer/tlsfuzzer.xml`. Output, cut (run on 2026-12-18):

```text
tls13-conversation rc=0 TOTAL: 3 SKIP: 0 PASS: 3 XFAIL: 0 FAIL: 0 XPASS: 0
tls13-count-tickets rc=0 TOTAL: 3 SKIP: 0 PASS: 3 XFAIL: 0 FAIL: 0 XPASS: 0
tls13-connection-abort rc=0 TOTAL: 150 SKIP: 0 PASS: 150 XFAIL: 0 FAIL: 0 XPASS: 0
...
tls12-zero-length-data rc=0 TOTAL: 3 SKIP: 0 PASS: 3 XFAIL: 0 FAIL: 0 XPASS: 0
tlsfuzzer: ok
```

The exit code is the verdict, and the XML is read as well (`tools/check_junit.py build/junit/tlsfuzzer
tlsfuzzer`): a missing or unclosed file fails. The same is the job `tlsfuzzer` of `ci.yml`, on every
pull request. A survey of every script of the checkout, with its default arguments, is
`python3 -I tools/tlsfuzzer.py table` (prints a table; takes about 10 minutes for the TLS 1.3 scripts
and writes `build/tlsfuzzer/table.tsv`).

## What the gate holds

TLS 1.3 (25 scripts): `conversation`, `count-tickets` (with `-t 1`: the server sends one ticket and
the script expects none by default), `connection-abort`, `ccs`, `multiple-ccs-messages`,
`empty-alert`, `finished-plaintext`, `finished` (`-n 0`: every probe), `hrr`, `invalid-ciphers`,
`keyshare-omitted`, `keyupdate`, `large-number-of-extensions`, `legacy-version`, `lengths`,
`nociphers`, `pkcs-signature`, `record-layer-limits`, `record-padding`, `rsa-signatures`,
`signature-algorithms`, `unencrypted-alert`, `ecdhe-curves`, `zero-content-type`, `zero-length-data`.
TLS 1.2 (8 scripts, with `-C TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256`): `connection-abort`,
`conversation`, `cve-2004-0079`, `cve-2016-6309`, `early-application-data`, `invalid-content-type`,
`lengths`, `zero-length-data`. Most of the TLS 1.3 scripts are also in the gate of the fork's own run
([zystem/BearSSL](https://github.com/zystem/BearSSL), `test/tlsfuzzer/run.py`).

Probes that are left out (each with its reason in the JSON file):

| Script | Probes | Why |
|---|---|---|
| `ecdhe-curves` | 5 (X448) | the fork does not offer X448 |
| `multiple-ccs-messages` | 3 | a ChangeCipherSpec after the ClientHello is dropped and the handshake goes on (RFC 8446 section 5, RFC 9846); the script wants an alert |
| `multiple-ccs-messages` | 1 ("in one TLS record") | the connection is refused with `unexpected_message`, as the script wants, but the alert comes before the end of the server's flight; the order, not the refusal, differs. **Not looked at in the engine** |
| `cve-2004-0079` (TLS 1.2) | 2 (interleaved ClientHello fragment) | BearSSL closes without an alert when a record of another type comes in the middle of a fragmented ClientHello (its design; no security consequence: the connection is closed) |

## What the survey of the other scripts showed (2026-12-18)

Not in the gate and not looked at one by one; the numbers say where the gate could grow.
- TLS 1.3 scripts with default arguments: 20 of 57 pass. The rest test what the fork does not
  have (PSK, FFDHE groups, Brainpool curves, EdDSA/ML-DSA certificates, post-handshake authentication,
  certificate compression, 0-RTT), or want an alert where BearSSL closes the connection without one
  (the fork's `docs/conformance.md` lists them), or need arguments that were not tried.
- TLS 1.2 scripts: most take other options (`-d`, a different cipher or none), so the default
  survey with one cipher only says that 9 of 111 pass and the rest were not run in a usable form. Two
  failures looked at: `ccs` ("two bytes long CCS": the connection is closed, no alert) and
  `invalid-compression-methods` (`handshake_failure` where the script wants `illegal_parameter`).
  Neither has a security consequence; they are not in the gate and are not decided.

## What it does not cover

The server key is RSA 2048: most scripts assume an RSA certificate (the same run with the EC
certificate fails nearly all of them for that reason, and says nothing about the package). The client
side of this package is not tested here (tlsfuzzer has a few client scripts; none was run). Session
resumption scripts and the post-quantum group scripts of tlsfuzzer were not run. The result depends on
the test server's behaviour (above): a failure of the first version of it (it did not read the
application data between two pushes of input) looked like a flaky script and was found by running the
two scripts 25 times each.

## What was and was not run

Run on 2026-12-18, laptop, Linux x86-64, Nim 2.4.0, tlsfuzzer `51aad6e`: the gate (33 scripts, 6 min 55 s:
3 475 probes, 3 464 passed, 11 left out as expected failures, 0 failed); the survey of the TLS 1.3 scripts
and of the TLS 1.2 scripts with one cipher. Not run: the gate on arm64, in CI (the job is new: its first
run is that of the pull request), with the client role, with another certificate.
