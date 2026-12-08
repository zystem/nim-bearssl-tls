# Security policy

## Supported versions

There is no release yet. Fixes go to the head of `main`.

## Reporting a problem

Anything that could weaken TLS (a peer accepted that should be refused, a secret left in memory,
a crash on what a peer sends) is reported privately: open a
[private security advisory](https://github.com/zystem/nim-bearssl-tls/security/advisories/new) on
GitHub. Do not open a public issue for it.

You get an answer within 14 days. Details of a problem are not made public until a fix is out, or
until we agree on a date with you.

A problem in BearSSL itself belongs to the fork [zystem/BearSSL](https://github.com/zystem/BearSSL)
(and, if it is in the original code too, to BearSSL's author); report it there in the same way.
