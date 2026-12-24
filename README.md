![CI](https://github.com/org-arl/UnetSockets.jl/workflows/CI/badge.svg)<br>
_[ UnetStack 7 ]_

# UnetStack Julia API

Julia UnetSocket API to connect to [UnetStack](https://unetstack.net).

> [!IMPORTANT]
> Version 0.6 onwards of this package requires **UnetStack 7**. It is not compatible with
> UnetStack 3.x: if you need to talk to an older modem or simulator, pin the previous
> release with `pkg> add UnetSockets@0.5`.

The `UnetSocket` API is modeled on the datagram socket APIs available on many platforms,
and is consistent with the UnetSocket APIs in other languages (Java/Groovy, Python,
JavaScript, C). The underlying concepts are described in the
[Unet handbook](https://org-arl.github.io/unet/handbook/206_api.html).

## Installation

In the Julia REPL:
```julia
julia> # press "]" to enter package manager
pkg> add UnetSockets
```

## Quick start

```julia
using UnetSockets

sock = UnetSocket("192.168.1.42", 1100)     # IP address and API port of the node
addr = host(sock, "B")                      # resolve node name "B" to an address
send(sock, "hello world!", addr)            # send a datagram to node B
close(sock)
```

The basic steps to send/receive data with a `UnetSocket` are:

1. Open the socket.
2. Set socket attributes (optional).
3. Send / receive data using the socket.
4. Close the socket.

## Opening and closing a socket

A socket connects to a UnetStack node over TCP/IP, given the node's IP address and API
port number (1100 by default; simulated modems on one machine typically use 1101, 1102,
etc):
```julia
sock = UnetSocket("localhost", 1101)
isclosed(sock)          # false
close(sock)
isclosed(sock)          # true
```
A node accepts only a limited number of simultaneous connections, so always close
sockets when done with them. After `close()`, the socket can no longer be used.
`UnetSocket()` throws a `ConnectionFailedError` if it cannot connect to the node.

The socket waits up to 5 seconds for the node to respond to its own requests, such as a
request to send a datagram or to resolve a node name. A slow link to the node may need
longer:
```julia
sock = UnetSocket("localhost", 1101; request_timeout=10000)
```
Other keyword arguments are passed to the underlying fjåge gateway (see Gateway and
low-level access below).

## Protocol numbers, bind and connect

Every datagram carries a *protocol number* that lets applications distinguish their own
traffic from other traffic flowing through the stack. `Protocol.DATA` (0) is the default
for general-purpose data. Protocol numbers 1–31 are reserved for internal use by the
stack. Application protocols use `Protocol.USER` (32) to `Protocol.MAX` (63).

To *receive* only datagrams with a particular protocol number, bind the socket:
```julia
bind(sock, Protocol.USER)   # listen only for protocol 32 datagrams
isbound(sock)               # true
sock.localprotocol          # 32
unbind(sock)                # listen for all unreserved protocols again
```
An unbound socket (the default) receives datagrams of all unreserved protocols, as well
as broadcast datagrams. `bind` returns `false` for reserved protocol numbers.

To set a default destination address and protocol number for *sending*, connect the
socket:
```julia
addr = host(sock, "B")      # resolve node name to address
connect(sock, addr, Protocol.USER)
isconnected(sock)           # true
sock.remoteaddress          # address of node B
sock.remoteprotocol         # 32
disconnect(sock)            # clear the default destination
```
`host(sock, name)` resolves a node name to its address, or returns `nothing` if the
name cannot be resolved. `sock.localaddress` gives the address of the local node.

## Sending datagrams

The `send` function transmits a datagram, where `data` is a byte vector or string:
```julia
send(sock, data)                 # to the connected default destination/protocol
send(sock, data, to)             # to address `to`, using the default protocol
send(sock, data, to, protocol)   # to address `to`, using the given protocol
```
`send` returns `true` if the datagram was accepted (and, depending on the send mode and
reliability, transmitted or delivered), or `false` if it could not be sent, for example
because the node refused it or failed to deliver it. The first form requires the socket
to be connected, and returns `false` otherwise. A failure of the socket itself, such as
a closed socket or a node that does not respond, throws an error (see Errors below).

The agent that carries the datagram is chosen automatically: the socket picks the
highest-level datagram service provider available (remote, then transport, routing,
link, physical), so an application normally does not need to care whether the data goes
single-hop or multi-hop. To override the choice:
```julia
sock.serviceprovider                       # AgentID of the automatically chosen provider
sock.serviceprovider = agent(sock, "phy")  # force transmission through an agent
sock.serviceprovider = nothing             # revert to automatic selection
```

### Send modes

The *send mode* controls how long a `send` call blocks:

| Mode            | Value | Behavior                                                                 |
|:----------------|:-----:|:-------------------------------------------------------------------------|
| `NON_BLOCKING`  |  `0`  | request transmission and return immediately                              |
| `SEMI_BLOCKING` | `-2`  | wait until the datagram is accepted for transmission (default)           |
| `BLOCKING`      | `-1`  | wait until the datagram is transmitted (or delivered, if reliable)       |

```julia
sock.sendmode = BLOCKING
```
When `reliability` is enabled, `SEMI_BLOCKING` and `BLOCKING` sends wait for delivery to
be acknowledged (or to fail) before returning.

### Socket attributes

Socket attributes are read and set as properties. `timeout` controls datagram
reception, `request_timeout` controls how long the socket waits for the node to
respond to its own requests, and `serviceprovider` selects the agent used for sending;
the others carry quality-of-service and metadata attributes that mirror those on a `DatagramReq`, and
apply to all subsequent `send` calls:

| Property          | Type                   | Default          | Description                                    |
|:------------------|:-----------------------|:-----------------|:-----------------------------------------------|
| `timeout`         | `Int`                  | `BLOCKING`       | receive timeout in milliseconds                |
| `request_timeout` | `Int`                  | `5000`           | timeout for the socket's requests to the node  |
| `sendmode`        | `Int`                  | `SEMI_BLOCKING`  | send mode (see above)                          |
| `serviceprovider` | `AgentID` or `nothing` | `nothing` (auto) | agent used for sending datagrams               |
| `ttl`             | `Float32`              | `NaN32` (unset)  | time-to-live in seconds                        |
| `priority`        | `Symbol`               | `:NORMAL`        | one of the `Priority.*` constants              |
| `robustness`      | `Symbol`               | `:NORMAL`        | one of the `Robustness.*` constants            |
| `reliability`     | `Bool` or `nothing`    | `nothing`        | request acknowledged delivery                  |
| `route`           | `String` or `nothing`  | `nothing`        | route ID                                       |
| `mimetype`        | `String` or `nothing`  | `nothing`        | MIME type (sends a `RemoteMessageReq`)         |
| `messageclass`    | `String` or `nothing`  | `nothing`        | message class (sends a `RemoteMessageReq`)     |
| `remoterecipient` | `String` or `nothing`  | `nothing`        | remote recipient (sends a `RemoteMessageReq`)  |
| `mailbox`         | `String` or `nothing`  | `nothing`        | mailbox (sends a `RemoteMessageReq`)           |

```julia
sock.reliability = true             # request acknowledged end-to-end delivery
sock.priority = Priority.HIGH       # Priority.URGENT/HIGH/NORMAL/LOW/IDLE
sock.robustness = Robustness.ROBUST # more robust (slower) coding
sock.ttl = 60.0                     # time-to-live in seconds
```
The camelCase spellings used in other language bindings (`sock.sendMode`,
`sock.serviceProvider`, `sock.mimeType`, `sock.messageClass`, `sock.remoteRecipient`)
are accepted as aliases.

Read-only properties expose the rest of the socket state: `sock.gateway` (the
underlying fjåge gateway), `sock.localaddress` (the local node address), and
`sock.localprotocol`, `sock.remoteaddress`, `sock.remoteprotocol` (set via `bind` and
`connect`).

When any of `mimetype`, `messageclass`, `remoterecipient` or `mailbox` is set, datagrams
are sent as remote messages (`RemoteMessageReq`) through the remote service. Remote
messages travel over a fixed protocol number, so `send` with an explicit non-zero
protocol returns `false` in that case. Well-known MIME types are available as
`MimeType.*` constants (`TEXT`, `BIN`, `CMD`, `CHAT`, `UDP_PORTAL`):
```julia
sock.mimetype = MimeType.TEXT       # "text/plain"
```

## Receiving datagrams

The `receive` function returns the next incoming datagram as a `DatagramNtf` (or a
subtype such as `RxFrameNtf` or `RemoteMessageNtf`), or `nothing` if the socket timeout
is reached (or the call is cancelled) before a datagram arrives:
```julia
bind(sock, Protocol.USER)   # optional: only receive protocol 32 datagrams
sock.timeout = 10000        # wait at most 10 seconds
ntf = receive(sock)
if ntf !== nothing
  ntf.from                  # sender's node address
  ntf.to                    # recipient address (our address, or broadcast)
  ntf.protocol              # protocol number
  String(copy(ntf.data))    # convert the received bytes to a string
end
```
The `timeout` attribute is in milliseconds: `BLOCKING` (-1) blocks forever (the
default), and `NON_BLOCKING` (0) returns immediately if no datagram is available.

A socket may be used from several tasks at the same time, for example to receive in
one task while sending from another. Only one task may wait in `receive` on a socket at
a time. To receive in several tasks, open a socket for each. A blocking `receive`
running in another task can be interrupted:
```julia
cancel(sock)                # causes the pending receive() to return nothing
```
Closing the socket also ends a pending `receive`, which then throws a
`GatewayClosedError`.

## Errors

Functions return `nothing` or `false` for outcomes that are expected in a working
system: a receive timeout, a node name that cannot be resolved, a service that no
agent provides, or a datagram that the node refused or failed to deliver. A failure of the socket itself
throws an error instead:

| Error                   | Cause                                                   |
|:------------------------|:--------------------------------------------------------|
| `ConnectionFailedError` | `UnetSocket()` could not connect to the node            |
| `FjageTimeoutError`     | the node did not respond                                |
| `GatewayClosedError`    | the socket is closed, or was closed during the call     |

All of them are subtypes of `FjageError`, so a single `catch` clause can handle them:
```julia
try
  addr = sock.localaddress
catch ex
  ex isa FjageError || rethrow()
  @warn "Unable to get the local address" ex
end
```

## Gateway and low-level access

The `UnetSocket` API is intended for sending and receiving datagrams. Under the hood, it
is built on a fjåge `Gateway` that connects the application to the agents running on the
Unet node, and gives lower-level access to the stack: exchanging arbitrary messages with
agents, looking up agents by service, and getting/setting agent parameters.

```julia
gw = sock.gateway                              # underlying fjåge Gateway
phy = agentforservice(sock, Services.PHYSICAL) # find the physical-layer agent
phy.MTU                                        # read a parameter
phy[2].frameLength = 64                        # set an indexed parameter
subscribe(gw, phy)                             # subscribe to the agent's notifications
ntf = receive(gw, 10000)                       # receive any message, waiting up to 10 s
ntf = receive(gw, RxFrameNtf, 10000)           # receive only messages of one type
```
`agent(sock, name)` returns a named agent, and `agentsforservice(sock, svc)` all agents
providing a service. `agentforservice` returns `nothing` if no agent provides the
service.

### Parameters

The property notation is a shorthand that suits interactive use. Reading a parameter
gives `nothing` if it cannot be read, and setting one logs a warning if it cannot be
set. The `get` and `set!` functions do the same work but throw on failure, and can
return a value of a known type:
```julia
get(phy, "MTU")                             # read a parameter
get(phy, "MTU", Int)                        # read it as an Int
set!(phy, "frameLength", 64; index=2)       # set an indexed parameter
```
`set!` returns the value reported by the agent, which may differ from the one
requested.

### Requests

`request` sends a message to an agent and waits for the reply:
```julia
arp = agentforservice(sock, Services.ADDRESS_RESOLUTION)
rsp = request(arp, AddressResolutionReq(name="B"))
rsp = request(arp, AddressResolutionReq(name="B"), AddressResolutionRsp, 1000)
```
The first call returns any reply, or `nothing` on timeout. The second waits for a
reply of the given type, so the type of the result is known.

Requests and parameter access through the gateway wait up to 1 second, and lookups of
agents and services up to 6 seconds, unless a timeout in milliseconds is given. These
defaults can be set when opening the socket, and are separate from the socket's
`request_timeout`:
```julia
sock = UnetSocket("localhost", 1101; timeout=2000, directory_timeout=10000)
```

A request with a `do` block does not wait. It returns a task at once, and the block is
called later with the reply. This makes it easy to send several requests and collect
the replies:
```julia
tasks = [request(rsp -> rsp.address, arp, AddressResolutionReq(name=n)) for n in ["A", "B"]]
addresses = fetch.(tasks)
```

Some requests get several replies, such as an agreement followed by a notification
when the work is done. A `send` with a `do` block reads them one at a time. This
example transmits a frame through the physical layer, and waits until it has been
transmitted:
```julia
task = send(phy, TxFrameReq(to=31, data=UInt8[1,2,3])) do c
  rsp = receive(c, BareMessage, 1000)
  rsp === nothing && return false
  rsp.performative == Performative.AGREE || return false
  receive(c, TxFrameNtf, 10000) !== nothing
end
fetch(task)                                 # true once the frame is transmitted
```
For plain datagrams this is not needed: `send(sock, data, to)` with
`sock.sendmode = BLOCKING` waits for transmission. An error thrown inside a block
fails its task, and is seen only when the task is fetched, so either `fetch` the task
or wrap the call in `errormonitor()`.

See the [Fjage.jl](https://github.com/org-arl/Fjage.jl) documentation for the full
gateway API.

## Constants

- `Protocol` — well-known protocol numbers (`DATA`, `USER`, `MAX`, ...)
- `Services` — service names for agent lookup (`PHYSICAL`, `LINK`, `ROUTING`, ...)
- `Topics` — topics that can be subscribed to (`DATAGRAM`, `PARAMCHANGE`, ...)
- `Priority` — datagram priorities (`URGENT`, `HIGH`, `NORMAL`, `LOW`, `IDLE`)
- `Robustness` — datagram robustness (`ROBUST`, `NORMAL`)
- `MimeType` — well-known MIME types for remote messages (`TEXT`, `BIN`, `CMD`, ...)
- `Address` — well-known addresses (`BROADCAST`)
- `ReservationStatus` — channel reservation status indicators

For more details, see help (press "?" in the Julia REPL) for `UnetSockets`.
