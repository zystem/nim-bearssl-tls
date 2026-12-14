# TLS over a blocking socket

How-to: make a TLS client and server on `std/net` sockets. The whole program is
[examples/socket.nim](../../examples/socket.nim): a server on 127.0.0.1, on a port the kernel picks,
and a client in a thread of its own. Every API name is in [api.md](../api.md).

## Run it

From a checkout, with the dependencies installed (`nimble install -d -y`):

```sh
nim c -r --hints:off examples/socket.nim
```

It prints (after the compiler's own lines):

```text
server: tls13, ALPN h2, read 'ping'
client: tls13, read 'pong'
```

`tests/texample.nim` runs it and compares its output with this block.

## The one loop you write

`bearssl_tls` does no I/O. Your program moves bytes between the `TlsConn` and the socket, in a loop
like this one (from the example):

```nim
proc drive(t: TlsConn; s: Socket; until: Until): string =
  var buf = newString(16 * 1024)
  var got: seq[byte]
  while true:
    t.send(s)                  # flush, pullRecords, socket send
    t.checkPeer()              # a failed handshake or peer raises here
    case until
    of handshake:
      if t.handshakeDone: return
    of data:
      t.pullApp(got)
      if got.len > 0: return cast[string](got)
    if t.isClosed: raise newException(IOError, "the TLS session closed")
    let n = s.recv(buf[0].addr, buf.len)
    if n <= 0: raise newException(IOError, "the peer closed the connection")
    discard t.pushRecords(buf.toOpenArrayByte(0, n - 1))
```

The order matters:

1. **Send first.** What the engine has for the network (a ClientHello, a Finished, an alert) goes
   out before the loop waits to read, or both ends wait for each other.
2. **`checkPeer` before using the connection.** It raises `TlsError` with the reason when the
   handshake failed, when ALPN is not one of yours, or when the peer did not authenticate as
   required. Until the peer is verified, `pullApp` gives nothing and `pushApp` takes nothing.
3. **Read only when there is nothing to do.** `recv` blocks.

## Steps

1. **Configurations, once.** A server: `tlsServerConfig(chainPem, keyPem)`; add `clientCaPem` to
   require client certificates. A client: `tlsClientConfig(caPem)`. Change the defaults (versions,
   session lifetime, deny list) with the setters before the first connection; after it the
   configuration is fixed ([api.md](../api.md), "Configuration").
2. **A socket that returns what has arrived.** Make the sockets with `newSocket(buffered = false)`.
   A buffered `std/net` socket's `recv(pointer, size)` waits until `size` bytes have come, so a
   handshake (a few hundred bytes) never gets read and both ends wait for ever. An accepted socket
   inherits the setting of the listening one.
3. **A `TlsConn` for each connection.** `newServerTls(cfg, ["h2"])` after `accept`,
   `newClientTls(cfg, "server.name", ["h2"])` after `connect`. The name is checked against the
   server's certificate.
4. **Handshake**: `drive(t, s, handshake)`.
5. **Data**: `pushApp` the plaintext, then send; read with `drive(t, s, data)`.
6. **Close**: `t.close()`, send what it queued (the close_notify alert), close the socket.

## Threads

The example's client runs in another thread and builds its own configuration there. To use one
configuration from several threads, build it on one, then give each thread `share(cfg)`: a Nim
`ref` must not be copied between threads ([api.md](../api.md), "Threads").

## With an event loop

The same steps hold with chronos or asyncdispatch: replace `recv` and `send` by the loop's
`await`ed calls. The chronos version of this example is in [chronos.md](chronos.md). nimgrpc's
adapters do this for blocking sockets and for chronos
([zystem/nimgrpc, src/nimgrpc/h2](https://github.com/zystem/nimgrpc/tree/main/src/nimgrpc/h2)).
Not shown here: asyncdispatch; no example of this repository runs under it.

Run on 2026-12-09 on Linux x86-64 (Nim 2.4.0, gcc 13.3): the example 30 times in a row, the same
two lines each time.
