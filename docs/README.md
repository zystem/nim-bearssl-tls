# Documentation

What bearssl_tls is, and a try in a minute: [the README](../README.md). The rest, by what you want
to do.

## I want to know whether it fits
- [faq.md](faq.md): short answers (OpenSSL, TLS 1.3, threads, revocation, platforms)
- [architecture.md](architecture.md): the parts, a connection step by step, and why it is built so
- [threat-model.md](threat-model.md): what it protects, from whom, and what it leaves to you
- [roadmap.md](roadmap.md): what is next, and what was considered and not done

## I use it in a program
- [guides/blocking-socket.md](guides/blocking-socket.md): TLS over `std/net` sockets, the loop you write
- [guides/chronos.md](guides/chronos.md): the same over chronos transports
- [api.md](api.md): every exported name, its default and when it raises
- [production.md](production.md): the checklist before real traffic
- [building.md](building.md): build, test, the dependencies and how they are pinned
- [upgrading.md](upgrading.md), [supported-versions.md](supported-versions.md), [verifying-releases.md](verifying-releases.md)

## It does not work
- [troubleshooting.md](troubleshooting.md): every message, what it means, what to do

## I check how it is made
- [assurance-case.md](assurance-case.md): the security claims and their evidence
- [security-policies.md](security-policies.md): the gates every change passes, dependencies, secrets
- [SECURITY.md](../SECURITY.md): reporting a problem, what is supported

## I contribute
- [fuzzing.md](fuzzing.md): the fuzz targets, how to run one, and how a finding becomes a test
- [wycheproof.md](wycheproof.md): the Wycheproof vectors of key exchanges, run against a server session
- [timecop.md](timecop.md): the constant-time check of the private key under Valgrind, and what it does not cover
- [dudect.md](dudect.md): the statistical timing check of the signature (long run on GitHub Actions)
- [tlsfuzzer.md](tlsfuzzer.md): the scripts of tlsfuzzer against a server made with this package
- [CONTRIBUTING.md](../CONTRIBUTING.md), [GOVERNANCE.md](../GOVERNANCE.md), [releasing.md](releasing.md), [CODE_OF_CONDUCT.md](../CODE_OF_CONDUCT.md), [DCO.md](../DCO.md)

## What kind of page is it

Each page is one kind ([Diátaxis](https://diataxis.fr/)); a page that would mix them links instead.

| Kind | Answers | Pages |
|---|---|---|
| **Tutorial** | "Show me it works" | [README, "Try it"](../README.md#try-it) |
| **How-to** | "How do I ...?" | [guides/blocking-socket.md](guides/blocking-socket.md), [guides/chronos.md](guides/chronos.md), [production.md](production.md), [building.md](building.md), [fuzzing.md](fuzzing.md), [timecop.md](timecop.md), [dudect.md](dudect.md), [tlsfuzzer.md](tlsfuzzer.md), [wycheproof.md](wycheproof.md), [troubleshooting.md](troubleshooting.md), [upgrading.md](upgrading.md), [verifying-releases.md](verifying-releases.md), [releasing.md](releasing.md) |
| **Reference** | "What exactly does X do, and its default?" | [api.md](api.md), [supported-versions.md](supported-versions.md), [security-policies.md](security-policies.md) |
| **Explanation** | "Why is it like this? Is it right for me?" | [faq.md](faq.md), [architecture.md](architecture.md), [threat-model.md](threat-model.md), [assurance-case.md](assurance-case.md), [roadmap.md](roadmap.md) |

`tests/tdocs.nim` fails when a page of `docs/` is missing from this index, when a relative link of
any page points nowhere, when an exported name has no line in [api.md](api.md), and when a message
of the code has no line in [troubleshooting.md](troubleshooting.md).
