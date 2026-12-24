"""
Julia UnetSocket API for UnetStack 7.
"""
module UnetSockets

using Reexport
@reexport using Fjage
using Dates

export UnetSocket, Protocol, Services, Address, Topics, ReservationStatus, Priority, Robustness, MimeType
export NON_BLOCKING, SEMI_BLOCKING
export isclosed, isbound, isconnected, host, unbind, connect, disconnect, cancel

include("Messages.jl")
include("Properties.jl")

function __init__()
  Fjage.registermessages()
end

# default timeout for the socket's own request-response interactions with the stack
const REQUEST_TIMEOUT = 5000

"""
When used as a timeout value, indicates a non-blocking receive(). When used as
a send mode, indicates non-blocking send(): a request is made to send data, but
the call does not wait for acceptance or transmission.
"""
const NON_BLOCKING = 0

"""
When used as a send mode, indicates semi-blocking send(): the call waits until
the data is accepted for transmission, but does not wait for the actual
transmission of unreliable datagrams. If reliability is enabled, the call waits
until delivery is acknowledged or fails. This is the default send mode.

Not a valid timeout value for receive(). A blocking receive()/send() uses
`BLOCKING` (-1), and a non-blocking one uses `NON_BLOCKING` (0).
"""
const SEMI_BLOCKING = -2

"Well-known addresses."
module Address
  const BROADCAST = 0
end

"Well-known protocol number assignments."
module Protocol
  const DATA = 0
  const RANGING = 1
  const LINK = 2
  const REMOTE = 3
  const MAC = 4
  const ROUTING = 5
  const TRANSPORT = 6
  const ROUTE_MAINTENANCE = 7
  const WORMHOLE = 8
  const LINK2 = 9
  const ENCRYPTED_LINK = 10
  const USER = 32
  const MAX = 63
  const TEST = -1
end

"Well-known topics."
module Topics
  const PARAMCHANGE = "org.arl.unet.Topics.PARAMCHANGE"
  const LIFECYCLE = "org.arl.unet.Topics.LIFECYCLE"
  const DATAGRAM = "org.arl.unet.Topics.DATAGRAM"
  const SYSTEM = "org.arl.unet.Topics.SYSTEM"
end

"Well-known service names."
module Services
  const NODE_INFO = "org.arl.unet.Services.NODE_INFO"
  const ADDRESS_RESOLUTION = "org.arl.unet.Services.ADDRESS_RESOLUTION"
  const DATAGRAM = "org.arl.unet.Services.DATAGRAM"
  const PHYSICAL = "org.arl.unet.Services.PHYSICAL"
  const RANGING = "org.arl.unet.Services.RANGING"
  const BASEBAND = "org.arl.unet.Services.BASEBAND"
  const LINK = "org.arl.unet.Services.LINK"
  const LINK_TUNING = "org.arl.unet.Services.LINK_TUNING"
  const MAC = "org.arl.unet.Services.MAC"
  const ROUTING = "org.arl.unet.Services.ROUTING"
  const ROUTE_MAINTENANCE = "org.arl.unet.Services.ROUTE_MAINTENANCE"
  const TRANSPORT = "org.arl.unet.Services.TRANSPORT"
  const REMOTE = "org.arl.unet.Services.REMOTE"
  const SCHEDULER = "org.arl.unet.Services.SCHEDULER"
  const DEVICE_INFO = "org.arl.unet.Services.DEVICE_INFO"
  const DOA = "org.arl.unet.Services.DOA"
  const SHELL = "org.arl.fjage.shell.Services.SHELL"
end

"Priority of transmitted datagrams."
module Priority
  const URGENT = :URGENT
  const HIGH = :HIGH
  const NORMAL = :NORMAL
  const LOW = :LOW
  const IDLE = :IDLE
end

"Robustness of transmitted datagrams."
module Robustness
  const ROBUST = :ROBUST
  const NORMAL = :NORMAL
end

"Well-known MIME types for remote messages."
module MimeType
  const TEXT = "text/plain"
  const BIN = "application/octet-stream"
  const CMD = "application/x-command"
  const CHAT = "application/x-chat"
  const UDP_PORTAL = "application/x-udp-portal"
end

"Status indicator for a particular request during the reservation process."
module ReservationStatus
  const START = :START        # start of channel reservation for a reservation request
  const END = :END            # end of channel reservation for a reservation request
  const FAILURE = :FAILURE    # failure to reserve channel for a reservation request
  const CANCEL = :CANCEL      # cancel channel reservation for a reservation request
  const REQUEST = :REQUEST    # request information from a client agent for a reservation request
end

"""
    sock = UnetSocket(host, port; request_timeout=5000, kwargs...)

Open a new UnetSocket via TCP/IP to communicate with UnetStack. Throws
`ConnectionFailedError` if the connection cannot be made.

`request_timeout` is the time in milliseconds that the socket waits for the node
to respond to its own requests, such as a request to send a datagram or to
resolve a node name. Other keyword arguments are passed to the fjåge `Gateway`.
Of these, `timeout` and `directory_timeout` set the default timeouts for
low-level access through the gateway.

In addition to the socket API functions, a socket carries a set of attributes,
read and set as properties. `timeout` controls datagram reception,
`serviceprovider` selects the agent used for sending, and the others are
applied to all datagrams sent using the socket:

| Property           | Type                    | Default          | Description                                        |
|:-------------------|:------------------------|:-----------------|:---------------------------------------------------|
| `timeout`          | `Int`                   | `BLOCKING`       | receive timeout in milliseconds                    |
| `request_timeout`  | `Int`                   | `5000`           | timeout for the socket's requests to the node      |
| `sendmode`         | `Int`                   | `SEMI_BLOCKING`  | `NON_BLOCKING`, `SEMI_BLOCKING` or `BLOCKING`      |
| `serviceprovider`  | `AgentID` or `nothing`  | `nothing` (auto) | agent used for sending datagrams                   |
| `ttl`              | `Float32`               | `NaN32` (unset)  | time-to-live in seconds                            |
| `priority`         | `Symbol`                | `:NORMAL`        | one of the `Priority.*` constants                  |
| `robustness`       | `Symbol`                | `:NORMAL`        | one of the `Robustness.*` constants                |
| `reliability`      | `Bool` or `nothing`     | `nothing`        | request acknowledged delivery                      |
| `route`            | `String` or `nothing`   | `nothing`        | route ID                                           |
| `mimetype`         | `String` or `nothing`   | `nothing`        | MIME type (sends a `RemoteMessageReq`)             |
| `messageclass`     | `String` or `nothing`   | `nothing`        | message class (sends a `RemoteMessageReq`)         |
| `remoterecipient`  | `String` or `nothing`   | `nothing`        | remote recipient (sends a `RemoteMessageReq`)      |
| `mailbox`          | `String` or `nothing`   | `nothing`        | mailbox (sends a `RemoteMessageReq`)               |

Reading `serviceprovider` resolves the provider automatically if one has not
been set: the remote service is preferred, followed by transport, routing, link
and physical, in that order. Setting it to `nothing` reverts to automatic
selection.

Read-only properties: `gateway` (the underlying fjåge gateway, for low-level
access), `localaddress` (the local node address), and the socket state
`localprotocol`, `remoteaddress` and `remoteprotocol` (set via `bind` and
`connect`). The camelCase spellings used in other language bindings
(`sock.sendMode`, `sock.serviceProvider`, `sock.mimeType`, ...) are accepted
as aliases.

Functions return `nothing` or `false` for outcomes that are expected in a
working system, such as a receive timeout, an unknown node name or a datagram
that could not be sent. Failures of the socket itself throw a `FjageError`:
`FjageTimeoutError` if the node does not respond, and `GatewayClosedError` if
the socket is closed.

A socket may be used from several tasks at the same time, for example to
receive in one task and send from another. Only one task may wait in `receive()`
on a socket at a time.

Example:
```julia
sock = UnetSocket("localhost", 1100)
sock.ttl = 60.0
sock.priority = Priority.HIGH
sock.reliability = true
send(sock, "hello!", 31, Protocol.USER)
```
"""
mutable struct UnetSocket
  gw::Gateway
  closed::Bool
  localprotocol::Int
  remoteaddress::Int
  remoteprotocol::Int
  timeout::Int
  provider::Union{AgentID, Nothing}
  waiting::Bool
  sendmode::Int
  ttl::Float32
  priority::Symbol
  robustness::Symbol
  reliability::Union{Bool, Nothing}
  route::Union{String, Nothing}
  mimetype::Union{String, Nothing}
  messageclass::Union{String, Nothing}
  remoterecipient::Union{String, Nothing}
  mailbox::Union{String, Nothing}
  request_timeout::Int
  function UnetSocket(host::String, port::Integer; request_timeout=REQUEST_TIMEOUT, kwargs...)
    gw = Gateway(host, port; kwargs...)
    sock = new(gw, false, -1, -1, 0, -1, nothing, false,
               SEMI_BLOCKING, NaN32, Priority.NORMAL, Robustness.NORMAL,
               nothing, nothing, nothing, nothing, nothing, nothing, request_timeout)
    subscribe(gw, topic(Topics.DATAGRAM))
    return sock
  end
end

Base.show(io::IO, sock::UnetSocket) = Base.show(io, sock.gw)

# aliases allow the camelCase attribute names used in other language bindings
const _aliases = Dict{Symbol,Symbol}(
  :sendMode => :sendmode,
  :serviceProvider => :serviceprovider,
  :localAddress => :localaddress,
  :localProtocol => :localprotocol,
  :remoteAddress => :remoteaddress,
  :remoteProtocol => :remoteprotocol,
  :mimeType => :mimetype,
  :messageClass => :messageclass,
  :remoteRecipient => :remoterecipient
)

const _priorities = (Priority.URGENT, Priority.HIGH, Priority.NORMAL, Priority.LOW, Priority.IDLE)
const _robustnesses = (Robustness.ROBUST, Robustness.NORMAL)
const _sendmodes = (NON_BLOCKING, BLOCKING, SEMI_BLOCKING)
const _readonly = (:gateway, :localaddress, :localprotocol, :remoteaddress, :remoteprotocol)

function Base.setproperty!(sock::UnetSocket, p::Symbol, v)
  p = get(_aliases, p, p)
  p ∈ _readonly && throw(ArgumentError("$p is a read-only property"))
  if p === :serviceprovider
    v isa Union{AgentID, Nothing} || throw(ArgumentError("serviceprovider must be an AgentID or nothing"))
    return setfield!(sock, :provider, v)
  elseif p === :priority
    v ∈ _priorities || throw(ArgumentError("priority must be one of the Priority.* constants"))
  elseif p === :robustness
    v ∈ _robustnesses || throw(ArgumentError("robustness must be one of the Robustness.* constants"))
  elseif p === :sendmode
    v ∈ _sendmodes || throw(ArgumentError("sendmode must be NON_BLOCKING, SEMI_BLOCKING or BLOCKING"))
  elseif p === :timeout
    v isa Real && v < 0 && (v = -1)
  end
  setfield!(sock, p, convert(fieldtype(UnetSocket, p), v))
end

function Base.getproperty(sock::UnetSocket, p::Symbol)
  p = get(_aliases, p, p)
  p === :gateway && return getfield(sock, :gw)
  p === :serviceprovider && return _serviceprovider(sock)
  p === :localaddress && return _localaddress(sock)
  getfield(sock, p)
end

Base.propertynames(::UnetSocket) = (:gateway, :localaddress, :localprotocol, :remoteaddress,
  :remoteprotocol, :timeout, :request_timeout, :sendmode, :serviceprovider, :ttl, :priority, :robustness,
  :reliability, :route, :mimetype, :messageclass, :remoterecipient, :mailbox)

"""
Close the socket. A `receive()` that is waiting on the socket throws
`GatewayClosedError`. Use `cancel()` to end it quietly before closing.
"""
function close(sock::UnetSocket)
  Base.close(sock.gw)
  sock.closed = true
  nothing
end

"Checks if a socket has been closed using `close()`."
function isclosed(sock::UnetSocket)
  return sock.closed
end

"""
Binds a socket to listen to a specific protocol datagrams.

Protocol numbers between Protocol.DATA+1 and Protocol.USER-1 are reserved
protocols and cannot be bound. Unbound sockets listen to all unreserved
protocols.
"""
function bind(sock::UnetSocket, protocol::Integer)
  if protocol == Protocol.DATA || (protocol >= Protocol.USER && protocol <= Protocol.MAX)
    setfield!(sock, :localprotocol, Int(protocol))
    return true
  end
  return false
end

"Unbinds a socket so that it listens to all unreserved protocols."
function unbind(sock::UnetSocket)
  setfield!(sock, :localprotocol, -1)
  nothing
end

"Checks if a socket is bound."
function isbound(sock::UnetSocket)
  return sock.localprotocol >= 0
end

"""
Sets the default destination address and destination protocol number for
datagrams sent using this socket. The defaults can be overridden for specific
send() calls.
"""
function connect(sock::UnetSocket, to::Integer, protocol::Integer)
  if to >= 0 && (protocol == Protocol.DATA || (protocol >= Protocol.USER && protocol <= Protocol.MAX))
    setfield!(sock, :remoteaddress, Int(to))
    setfield!(sock, :remoteprotocol, Int(protocol))
    return true
  end
  return false
end

"Resets the default destination address to undefined, and the default protocol number to Protocol.DATA."
function disconnect(sock::UnetSocket)
  setfield!(sock, :remoteaddress, -1)
  setfield!(sock, :remoteprotocol, 0)
  nothing
end

"Checks if a socket is connected, i.e., has a default destination address and protocol number."
function isconnected(sock::UnetSocket)
  return sock.remoteaddress >= 0
end

# local node address, backing the read-only localaddress property
function _localaddress(sock::UnetSocket)
  nodeinfo = agentforservice(sock.gw, Services.NODE_INFO)
  nodeinfo === nothing && throw(ParameterUnavailableError("no node information agent"))
  return get(nodeinfo, "address", Int; timeout=sock.request_timeout)
end

# service provider used for sending datagrams, backing the serviceprovider
# property; resolved automatically if not set explicitly
function _serviceprovider(sock::UnetSocket)
  if sock.provider === nothing
    providers = agentsforservice(sock.gw, Services.DATAGRAM)
    isempty(providers) && return nothing
    p = agentforservice(sock.gw, Services.REMOTE)
    p !== nothing && p ∉ providers && (p = nothing)
    p === nothing && (p = agentforservice(sock.gw, Services.TRANSPORT))
    p === nothing && (p = agentforservice(sock.gw, Services.ROUTING))
    p === nothing && (p = agentforservice(sock.gw, Services.LINK))
    p === nothing && (p = agentforservice(sock.gw, Services.PHYSICAL))
    p === nothing && (p = first(providers))
    sock.provider = p
  end
  return sock.provider
end

# create a DatagramReq (or RemoteMessageReq, if remote message attributes are
# set on the socket) carrying the socket's QoS attributes
function createdatagramreq(sock::UnetSocket)
  local req
  if sock.mimetype === nothing && sock.messageclass === nothing &&
     sock.remoterecipient === nothing && sock.mailbox === nothing
    req = DatagramReq()
  else
    req = RemoteMessageReq()
    sock.mimetype === nothing || (req.mimeType = sock.mimetype)
    req.messageClass = sock.messageclass
    req.remoteRecipient = sock.remoterecipient
    req.mailbox = sock.mailbox
  end
  req.ttl = sock.ttl
  req.priority = sock.priority
  req.robustness = sock.robustness
  req.reliability = sock.reliability
  req.route = sock.route
  return req
end

function _sendto(sock::UnetSocket, data, to::Integer, protocol::Integer)
  req = createdatagramreq(sock)
  req.data = Vector{UInt8}(data)
  req.to = to
  if protocol > 0
    req isa RemoteMessageReq && return false  # remote messages have a fixed protocol
    req.protocol = protocol
  end
  return send(sock, req)
end

"""
Transmits a datagram to the default node address using the default protocol.

Returns `true` if the datagram was accepted (and, depending on the send mode and
reliability, transmitted or delivered), and `false` if it could not be sent, for
example if the socket is not connected, or the node refused it or failed to
deliver it. Throws `GatewayClosedError` if the socket is closed, and
`FjageTimeoutError` if the node does not respond.
"""
function Fjage.send(sock::UnetSocket, data)
  sock.remoteaddress < 0 && return false
  return _sendto(sock, data, sock.remoteaddress, sock.remoteprotocol)
end

"Transmits a datagram to the specified node address using the default protocol."
function Fjage.send(sock::UnetSocket, data, to::Integer)
  return _sendto(sock, data, to, sock.remoteprotocol)
end

"""
Transmits a datagram to the specified node address using the specified protocol.

Protocol numbers between Protocol.DATA+1 and Protocol.USER-1 are considered
reserved, and cannot be used for sending datagrams using the socket.
"""
function Fjage.send(sock::UnetSocket, data, to::Integer, protocol::Integer)
  return _sendto(sock, data, to, protocol)
end

# transmits a datagram request over the socket, honoring the socket's send
# mode; prefer setting socket attributes and using send(sock, data, ...)
function Fjage.send(sock::UnetSocket, req::Message)
  req isa DatagramReq || return false
  protocol = req.protocol
  (protocol == Protocol.DATA || (protocol >= Protocol.USER && protocol <= Protocol.MAX)) || return false
  provider = sock.serviceprovider
  provider === nothing && return false
  # unlike the Java API, an explicitly set recipient is respected here
  req.recipient === nothing && (req.recipient = provider)
  if sock.sendmode == NON_BLOCKING
    send(sock.gw, req) || throw(GatewayClosedError("gateway is closed"))
    return true
  end
  waitfortx = req.reliability === true
  rsp = request(sock.gw, req, sock.request_timeout)
  rsp === nothing && throw(FjageTimeoutError("no response from $(req.recipient.name)"))
  rsp.performative == Performative.AGREE || return false
  sock.sendmode == SEMI_BLOCKING && !waitfortx && return true
  ntf = receive(sock.gw, req, BLOCKING)
  return ntf isa DatagramDeliveryNtf || ntf isa DatagramTransmissionNtf
end

"""
Receives a datagram sent to the local node and the bound protocol number. If the
socket is unbound, then datagrams with all unreserved protocols are received. Any
broadcast datagrams are also received.

This call blocks until a datagram is available, the socket timeout is reached,
or until cancel() is called. Returns `nothing` on timeout or cancellation.
Throws `GatewayClosedError` if the socket is closed, or is closed while waiting.

Only one task may wait in `receive()` on a socket at a time. To receive in
several tasks, open a socket for each.
"""
function Fjage.receive(sock::UnetSocket)
  timeout = sock.timeout
  deadline = timeout > 0 ? now() + Millisecond(timeout) : nothing
  sock.waiting = true
  try
    while true
      remaining = timeout
      if deadline !== nothing
        remaining = (deadline - now()).value
        remaining <= 0 && return nothing
      end
      ntf = receive(sock.gw, DatagramNtf, remaining)
      ntf === nothing && return nothing
      p = ntf.protocol
      if p == Protocol.DATA || p >= Protocol.USER
        (sock.localprotocol < 0 || sock.localprotocol == p) && return ntf
      elseif p == -1    # sentinel injected by cancel()
        return nothing
      end
    end
  finally
    sock.waiting = false
  end
end

"Cancels an ongoing blocking receive()."
function cancel(sock::UnetSocket)
  sock.waiting && send(sock.gw, DatagramNtf(recipient=AgentID(sock.gw), protocol=-1))
  nothing
end

"""
Gets an AgentID providing a specified service for low-level access to UnetStack.
Returns `nothing` if no agent provides the service.
"""
Fjage.agentforservice(sock::UnetSocket, svc::String) = agentforservice(sock.gw, svc)

"Gets a list of AgentIDs providing a specified service for low-level access to UnetStack."
Fjage.agentsforservice(sock::UnetSocket, svc::String) = agentsforservice(sock.gw, svc)

"Gets a named AgentID for low-level access to UnetStack."
Fjage.agent(sock::UnetSocket, name::String) = agent(sock.gw, name)

"""
    address = host(sock, name)

Resolve node name to node address. Returns `nothing` if the name cannot be resolved.
"""
function host(sock::UnetSocket, name::String)
  arp = agentforservice(sock.gw, Services.ADDRESS_RESOLUTION)
  arp === nothing && return nothing
  rsp = request(sock.gw, AddressResolutionReq(recipient=arp, name=name), sock.request_timeout)
  rsp === nothing && throw(FjageTimeoutError("no response from $(arp.name)"))
  rsp isa AddressResolutionRsp || return nothing
  return rsp.address
end

# Base functions to add local methods
Base.close(sock::UnetSocket) = close(sock)
Base.bind(sock::UnetSocket, protocol::Integer) = bind(sock, protocol)

end
