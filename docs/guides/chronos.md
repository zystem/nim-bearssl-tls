# TLS over chronos

How-to: make a TLS client and server on chronos `StreamTransport`s. The whole program is
[examples/chronostls.nim](../../examples/chronostls.nim): a server on 127.0.0.1, on a port the
kernel picks, and a client in the same event loop. It is the program of
[blocking-socket.md](blocking-socket.md) with `await` where that one blocks; read that page first
for why the loop is shaped as it is. Every API name is in [api.md](../api.md).

## Run it

From a checkout, with the dependencies installed (`nimble install -d -y`). chronos is not a
dependency of the package: it is asked for by the tasks of `bearssl_tls.nimble` (`nimble -y test`
fetches it, pinned by commit) and, to build the example by hand, has to be on Nim's path (`nimble
install chronos`):

```sh
nim c -r --hints:off examples/chronostls.nim
```

It prints (after the compiler's own lines):

```text
server: tls13, ALPN h2, read 'ping'
client: tls13, read 'pong'
```

`tests/texample.nim` runs it and compares its output with this block.

## What changes from the blocking loop

```nim
proc drive(t: TlsConn; s: StreamTransport; until: Until): Future[string] {.async.} =
  var buf = newSeq[byte](16 * 1024)
  var got: seq[byte]
  while true:
    await t.send(s)            # flush, pullRecords, transport write
    t.checkPeer()              # a failed handshake or peer raises here
    case until
    of handshake:
      if t.handshakeDone: return ""
    of data:
      t.pullApp(got)
      if got.len > 0: return cast[string](got)
    if t.isClosed: raise newException(IOError, "the TLS session closed")
    let n = await s.readOnce(addr buf[0], buf.len)
    if n <= 0: raise newException(IOError, "the peer closed the connection")
    discard t.pushRecords(buf.toOpenArray(0, n - 1))
```

1. **`readOnce`, not `read`.** `readOnce` returns what has arrived, at least one byte; `read(n)`
   waits for `n` bytes, which is the hang of the buffered socket in the blocking guide.
2. **Send first, then `checkPeer`, then read**: the order of the blocking loop, for the same
   reasons.
3. **One task for each `TlsConn`.** The engine is not thread-safe, and two tasks that interleave
   at an `await` would mix the records of one connection. Read and write from one loop, as
   `drive` does; do not run a reader task and a writer task on the same connection.
4. **`send` takes the records out of the engine before it writes them.** That is why the bytes
   are not asked for twice; it does not make two tasks on one connection safe (see 3).
5. **Close**: `t.close()`, `await t.send(s)` (the close_notify alert), `await s.closeWait()`.

## What was and was not run

Run on 2026-12-14 on Linux x86-64 (Nim 2.4.0, chronos 4.6.0, gcc 13.3): the example, and the
comparison of its output with the block above by `tests/texample.nim`. Not run: another event
loop (`std/asyncdispatch`), many connections at once, a client that stops sending in the middle of
a handshake (a chronos timeout around `drive` is what a server needs for it), Nim 2.2.12.
