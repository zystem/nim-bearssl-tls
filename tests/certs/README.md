Test-only certificates. The CA keys were deleted after signing; never use
these anywhere but the test suite.

- `ca.pem` signs `server.pem`/`server.key` (EC P-256, SAN localhost and
  127.0.0.1), `rsaserver.pem`/`rsaserver.key` (RSA 2048, same SANs) and
  `client.pem`/`client.key` (clientAuth).
- `rsa4096.pem` is a self-signed certificate (SAN localhost and 127.0.0.1) of `rsa4096.key` (RSA
  4096), made on 2026-12-14 for the tests of the identity (`tidentity`, `twipe`).
- `rsa2048/{a,b,c,d}.key` and `.pem` are four more RSA 2048 keys with self-signed certificates (SAN
  localhost and 127.0.0.1), made on 2026-12-17 for dudect (`tests/dudect.nim`): it needs keys of one
  size to compare with `rsaserver.key`.
- `otherca.pem` signs `rogue.pem`/`rogue.key`, which must be rejected by
  anyone trusting only `ca.pem`.

Valid for 100 years from 2026-10-31.
