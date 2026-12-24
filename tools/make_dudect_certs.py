"""Make the certificates that tests/dudect.nim signs with: one self-signed certificate for each
test key, all of one length inside a group (EC P-256, RSA 2048).

Why: the time of the signing call depends on the length of the certificate (a measured fact, see
docs/dudect.md), so two classes of keys must come with certificates of one length, or dudect reports
the length and not the key. Run from the root of the repository:

    python3 -I tools/make_dudect_certs.py

It starts `openssl` with an argument list, never through a shell, and writes tests/certs/dudect/*.pem.
The ECDSA signature of a certificate is 70 to 72 bytes by chance, so a certificate is made again until
its DER length is the one of the group.
"""
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CERTS = ROOT / "tests" / "certs"
OUT = CERTS / "dudect"

GROUPS = {
    "ec-p256": ["ident/alice", "server", "client", "ident/bob", "ident/carol"],
    "rsa2048": ["rsaserver", "rsa2048/a", "rsa2048/b", "rsa2048/c", "rsa2048/d"],
}


def make(key: pathlib.Path) -> bytes:
    """One self-signed certificate (DER) of a key: the same names and fields for every key."""
    p = subprocess.run(
        ["openssl", "req", "-x509", "-new", "-key", str(key), "-subj", "/CN=dudect",
         "-days", "36500", "-set_serial", "1", "-outform", "DER",
         "-addext", "subjectAltName=DNS:localhost,IP:127.0.0.1"],
        check=True, capture_output=True)
    return p.stdout


def pem(der: bytes) -> str:
    import base64
    b = base64.b64encode(der).decode()
    lines = [b[i:i + 64] for i in range(0, len(b), 64)]
    return "-----BEGIN CERTIFICATE-----\n" + "\n".join(lines) + "\n-----END CERTIFICATE-----\n"


def main() -> int:
    OUT.mkdir(exist_ok=True)
    for group, keys in GROUPS.items():
        target = None
        for k in keys:
            for _ in range(200):
                der = make(CERTS / (k + ".key"))
                if target is None:
                    target = len(der)
                if len(der) == target:
                    break
            else:
                print("no certificate of", target, "bytes for", k, file=sys.stderr)
                return 1
            (OUT / (pathlib.PurePosixPath(k).name + ".pem")).write_text(pem(der))
            print(group, k, len(der), "bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
