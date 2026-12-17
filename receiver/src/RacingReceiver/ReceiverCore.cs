using System.Net;

namespace RacingReceiver;

/// <summary>Pure receiver logic: validates packets, drives the pad, runs the watchdog.</summary>
public sealed class ReceiverCore
{
    const long WatchdogMs = 250;

    readonly IGamepad _pad;
    readonly uint _token;
    readonly SeqFilter _seq = new();
    long _lastStateMs;
    bool _released = true;

    public ReceiverCore(IGamepad pad, uint token)
    {
        _pad = pad;
        _token = token;
    }

    public PadState LastState { get; private set; }
    public long PacketCount { get; private set; }

    /// <summary>Exceptions thrown by the gamepad (e.g. driver gone). Never propagated: the receiver keeps running.</summary>
    public long PadErrorCount { get; private set; }

    /// <summary>Well-formed packets ignored because the code (token) did not match. Shown in the window to help setup.</summary>
    public long WrongCodeCount { get; private set; }

    /// <summary>Well-formed packets ignored because the sender is not on a private network.</summary>
    public long NonLocalCount { get; private set; }

    /// <summary>Returns the echo for a valid ping, otherwise null.</summary>
    public byte[]? Handle(ReadOnlySpan<byte> data, IPAddress source, long nowMs)
    {
        if (!LanFilter.IsAllowed(source))
        {
            if (PacketParser.LooksLikeOurs(data)) NonLocalCount++;
            return null;
        }

        if (PacketParser.TryParseState(data, _token, out var state))
        {
            if (!_seq.Accept(state.Seq)) return null;
            var pad = PadMapper.Map(state);
            LastState = pad;
            Guarded(() => _pad.Apply(pad));
            _lastStateMs = nowMs;
            _released = false;
            PacketCount++;
            return null;
        }

        if (PacketParser.TryParsePing(data, _token, out _)) return data.ToArray();
        if (PacketParser.LooksLikeOurs(data)) WrongCodeCount++;
        return null;
    }

    /// <summary>Call every ~20 ms. Releases the pad once after 250 ms without a valid state packet.</summary>
    public void Tick(long nowMs)
    {
        if (_released || nowMs - _lastStateMs <= WatchdogMs) return;
        Guarded(_pad.Release);
        _seq.Reset();
        LastState = default;
        _released = true;
    }

    void Guarded(Action padCall)
    {
        try { padCall(); }
        catch (Exception) { PadErrorCount++; }
    }

    public bool IsActive(long nowMs) => !_released && nowMs - _lastStateMs <= WatchdogMs;
}
