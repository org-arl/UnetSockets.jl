# special handling of message properties

function Base.getproperty(msg::BasebandSignal, p::Symbol)
  if p === :signal
    s = getfield(msg, :signal)
    return s === nothing ? nothing : transpose(reshape(s, Int64(msg.channels), :))
  end
  getfield(msg, p)
end

function Base.setproperty!(msg::BasebandSignal, p::Symbol, v::AbstractVecOrMat)
  if p === :signal
    msg.channels = size(v, 2)
    v = vec(transpose(v))
    if eltype(v) == Complex{Float64}
      v = convert(Array{ComplexF32}, v)
    elseif eltype(v) == Float64
      v = Float32.(v)
    end
  end
  setfield!(msg, p, v)
end

# called by the keyword constructor when a signal is given; the signal is assigned
# as a property so that it is flattened and the number of channels is set
function TxBasebandSignalReq(txStartTime, wakeup, powerLevel, signal::AbstractVecOrMat, fc, args...)
  eltype(signal) <: Complex && fc == 0 && error("fc must be non-zero for complex (baseband) signals")
  if eltype(signal) <: Real
    fc > 0 && error("fc must be zero for real (passband) signals")
    fc = 0f0
  end
  msg = TxBasebandSignalReq(txStartTime, wakeup, powerLevel, nothing, fc, args...)
  msg.signal = signal
  msg
end
