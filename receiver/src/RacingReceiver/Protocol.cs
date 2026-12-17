using System.Buffers.Binary;

namespace RacingReceiver;

public readonly record struct StatePacket(
    ushort Seq, uint Token, short Steer, byte Throttle, byte Brake, ushort Buttons);

public readonly record struct PingPacket(uint Token, uint Timestamp);

public static class Buttons
{
    public const ushort Handbrake = 1 << 0;
    public const ushort ShiftUp = 1 << 1;
    public const ushort ShiftDown = 1 << 2;
}

/// <summary>Wire format: see docs/protocol.md. Never throws on bad input.</summary>
public static class PacketParser
{
    public const int StateLength = 16;
    public const int PingLength = 12;

    const byte Magic0 = 0x52, Magic1 = 0x43, TypeState = 0x01, TypePing = 0x02, Version = 1;

    static bool HeaderOk(ReadOnlySpan<byte> d, byte type) =>
        d[0] == Magic0 && d[1] == Magic1 && d[2] == type && d[3] == Version;

    /// <summary>True when length, magic, type and version all match a state or ping packet (any token).</summary>
    public static bool LooksLikeOurs(ReadOnlySpan<byte> data) =>
        (data.Length == StateLength && HeaderOk(data, TypeState)) ||
        (data.Length == PingLength && HeaderOk(data, TypePing));

    public static bool TryParseState(ReadOnlySpan<byte> data, uint expectedToken, out StatePacket p)
    {
        p = default;
        if (data.Length != StateLength || !HeaderOk(data, TypeState)) return false;
        var token = BinaryPrimitives.ReadUInt32LittleEndian(data[6..]);
        if (token != expectedToken) return false;
        p = new StatePacket(
            BinaryPrimitives.ReadUInt16LittleEndian(data[4..]),
            token,
            BinaryPrimitives.ReadInt16LittleEndian(data[10..]),
            data[12],
            data[13],
            BinaryPrimitives.ReadUInt16LittleEndian(data[14..]));
        return true;
    }

    public static bool TryParsePing(ReadOnlySpan<byte> data, uint expectedToken, out PingPacket p)
    {
        p = default;
        if (data.Length != PingLength || !HeaderOk(data, TypePing)) return false;
        var token = BinaryPrimitives.ReadUInt32LittleEndian(data[4..]);
        if (token != expectedToken) return false;
        p = new PingPacket(token, BinaryPrimitives.ReadUInt32LittleEndian(data[8..]));
        return true;
    }
}
