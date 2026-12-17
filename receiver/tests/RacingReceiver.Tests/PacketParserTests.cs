using RacingReceiver;

namespace RacingReceiver.Tests;

public class PacketParserTests
{
    const uint Token = 0xAABBCCDD;

    static byte[] Hex(string s) =>
        s.Split(' ').Select(b => Convert.ToByte(b, 16)).ToArray();

    static readonly byte[] State = Hex("52 43 01 01 02 01 DD CC BB AA 18 FC FF 00 03 00");
    static readonly byte[] Ping = Hex("52 43 02 01 DD CC BB AA 04 03 02 01");

    [Fact]
    public void State_golden_vector_parses_to_expected_fields()
    {
        Assert.True(PacketParser.TryParseState(State, Token, out var p));
        Assert.Equal((ushort)0x0102, p.Seq);
        Assert.Equal(Token, p.Token);
        Assert.Equal((short)-1000, p.Steer);
        Assert.Equal((byte)255, p.Throttle);
        Assert.Equal((byte)0, p.Brake);
        Assert.Equal((ushort)3, p.Buttons);
    }

    [Fact]
    public void Ping_golden_vector_parses()
    {
        Assert.True(PacketParser.TryParsePing(Ping, Token, out var p));
        Assert.Equal(Token, p.Token);
        Assert.Equal(0x01020304u, p.Timestamp);
    }

    static byte[] With(byte[] src, int index, byte value)
    {
        var copy = (byte[])src.Clone();
        copy[index] = value;
        return copy;
    }

    [Fact] public void State_rejects_wrong_token() => Assert.False(PacketParser.TryParseState(State, 1u, out _));
    [Fact] public void State_rejects_wrong_magic() => Assert.False(PacketParser.TryParseState(With(State, 0, 0x00), Token, out _));
    [Fact] public void State_rejects_wrong_version() => Assert.False(PacketParser.TryParseState(With(State, 3, 2), Token, out _));
    [Fact] public void State_rejects_wrong_type() => Assert.False(PacketParser.TryParseState(With(State, 2, 0x02), Token, out _));
    [Fact] public void State_rejects_length_15() => Assert.False(PacketParser.TryParseState(State.AsSpan(0, 15), Token, out _));
    [Fact] public void State_rejects_length_17() => Assert.False(PacketParser.TryParseState(State.Append((byte)0).ToArray(), Token, out _));
    [Fact] public void State_rejects_empty() => Assert.False(PacketParser.TryParseState(ReadOnlySpan<byte>.Empty, Token, out _));

    [Fact] public void Ping_rejects_wrong_token() => Assert.False(PacketParser.TryParsePing(Ping, 1u, out _));
    [Fact] public void Ping_rejects_length_11() => Assert.False(PacketParser.TryParsePing(Ping.AsSpan(0, 11), Token, out _));
    [Fact] public void Ping_rejects_state_packet() => Assert.False(PacketParser.TryParsePing(State, Token, out _));

    [Fact]
    public void Random_bytes_never_throw()
    {
        var rng = new Random(12345);
        for (var i = 0; i < 1000; i++)
        {
            var buf = new byte[rng.Next(0, 65)];
            rng.NextBytes(buf);
            PacketParser.TryParseState(buf, Token, out _);
            PacketParser.TryParsePing(buf, Token, out _);
        }
    }
}
