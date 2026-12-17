using System.Buffers.Binary;
using System.Net;

namespace RacingReceiver.Tests;

public class ReceiverCoreTests
{
    const uint Token = 0xAABBCCDD;
    static readonly IPAddress Lan = IPAddress.Parse("192.168.1.20");
    static readonly IPAddress Public = IPAddress.Parse("8.8.8.8");

    sealed class FakePad : IGamepad
    {
        public List<PadState> Applied = new();
        public int Releases;
        public void Apply(PadState s) => Applied.Add(s);
        public void Release() => Releases++;
    }

    static byte[] StateBytes(ushort seq, uint token = Token, short steer = 0,
        byte throttle = 0, byte brake = 0, ushort buttons = 0)
    {
        var b = new byte[16];
        b[0] = 0x52; b[1] = 0x43; b[2] = 0x01; b[3] = 0x01;
        BinaryPrimitives.WriteUInt16LittleEndian(b.AsSpan(4), seq);
        BinaryPrimitives.WriteUInt32LittleEndian(b.AsSpan(6), token);
        BinaryPrimitives.WriteInt16LittleEndian(b.AsSpan(10), steer);
        b[12] = throttle; b[13] = brake;
        BinaryPrimitives.WriteUInt16LittleEndian(b.AsSpan(14), buttons);
        return b;
    }

    static byte[] PingBytes(uint token = Token, uint ts = 0x01020304)
    {
        var b = new byte[12];
        b[0] = 0x52; b[1] = 0x43; b[2] = 0x02; b[3] = 0x01;
        BinaryPrimitives.WriteUInt32LittleEndian(b.AsSpan(4), token);
        BinaryPrimitives.WriteUInt32LittleEndian(b.AsSpan(8), ts);
        return b;
    }

    [Fact]
    public void Mapper_steer_throttle_brake_buttons()
    {
        var p = new StatePacket(1, Token, -1000, 255, 7,
            (ushort)(Buttons.Handbrake | Buttons.ShiftUp | Buttons.ShiftDown));
        var s = PadMapper.Map(p);
        Assert.Equal((short)-1000, s.StickX);
        Assert.Equal((byte)255, s.RightTrigger);
        Assert.Equal((byte)7, s.LeftTrigger);
        Assert.True(s.A);
        Assert.True(s.RightShoulder);
        Assert.True(s.LeftShoulder);
        var none = PadMapper.Map(new StatePacket(1, Token, 0, 0, 0, 0));
        Assert.False(none.A || none.RightShoulder || none.LeftShoulder);
    }

    [Fact]
    public void Valid_state_applies_to_pad()
    {
        var pad = new FakePad();
        var core = new ReceiverCore(pad, Token);
        Assert.Null(core.Handle(StateBytes(1, steer: 500, throttle: 200), Lan, 1000));
        Assert.Single(pad.Applied);
        Assert.Equal((short)500, pad.Applied[0].StickX);
        Assert.Equal((byte)200, pad.Applied[0].RightTrigger);
        Assert.Equal(1, core.PacketCount);
        Assert.True(core.IsActive(1100));
    }

    [Fact]
    public void Wrong_token_ignored()
    {
        var pad = new FakePad();
        new ReceiverCore(pad, Token).Handle(StateBytes(1, token: 1), Lan, 0);
        Assert.Empty(pad.Applied);
    }

    [Fact]
    public void Public_source_ignored()
    {
        var pad = new FakePad();
        new ReceiverCore(pad, Token).Handle(StateBytes(1), Public, 0);
        Assert.Empty(pad.Applied);
    }

    [Fact]
    public void Old_seq_ignored()
    {
        var pad = new FakePad();
        var core = new ReceiverCore(pad, Token);
        core.Handle(StateBytes(10), Lan, 0);
        core.Handle(StateBytes(9), Lan, 5);
        Assert.Single(pad.Applied);
    }

    [Fact]
    public void Garbage_ignored_without_exception()
    {
        var pad = new FakePad();
        var core = new ReceiverCore(pad, Token);
        var rng = new Random(7);
        for (var i = 0; i < 500; i++)
        {
            var buf = new byte[rng.Next(0, 40)];
            rng.NextBytes(buf);
            Assert.Null(core.Handle(buf, Lan, i));
        }
        Assert.Empty(pad.Applied);
    }

    sealed class ThrowingPad : IGamepad
    {
        public void Apply(PadState s) => throw new InvalidOperationException("bus gone");
        public void Release() => throw new InvalidOperationException("bus gone");
    }

    [Fact]
    public void Pad_exception_on_apply_does_not_propagate_and_is_counted()
    {
        var core = new ReceiverCore(new ThrowingPad(), Token);
        core.Handle(StateBytes(1), Lan, 0);
        core.Handle(StateBytes(2), Lan, 5);
        Assert.Equal(2, core.PadErrorCount);
    }

    [Fact]
    public void Pad_exception_on_release_does_not_propagate()
    {
        var core = new ReceiverCore(new ThrowingPad(), Token);
        core.Handle(StateBytes(1), Lan, 0);
        core.Tick(1000); // watchdog tries Release, which throws
        Assert.Equal(2, core.PadErrorCount);
        core.Tick(2000); // and does not retry forever
        Assert.Equal(2, core.PadErrorCount);
    }

    [Fact]
    public void Wrong_code_packets_are_counted_not_applied()
    {
        var pad = new FakePad();
        var core = new ReceiverCore(pad, Token);
        core.Handle(StateBytes(1, token: 1), Lan, 0);
        core.Handle(PingBytes(token: 2), Lan, 1);
        Assert.Equal(2, core.WrongCodeCount);
        Assert.Equal(0, core.NonLocalCount);
        Assert.Empty(pad.Applied);
    }

    [Fact]
    public void Non_local_source_packets_are_counted()
    {
        var core = new ReceiverCore(new FakePad(), Token);
        core.Handle(StateBytes(1), Public, 0);
        Assert.Equal(1, core.NonLocalCount);
        Assert.Equal(0, core.WrongCodeCount);
    }

    [Fact]
    public void Garbage_is_not_counted_as_wrong_code_or_non_local()
    {
        var core = new ReceiverCore(new FakePad(), Token);
        core.Handle(new byte[] { 1, 2, 3 }, Lan, 0);
        core.Handle(new byte[16], Public, 0);
        Assert.Equal(0, core.WrongCodeCount);
        Assert.Equal(0, core.NonLocalCount);
    }

    [Fact]
    public void Valid_ping_returns_identical_bytes()
    {
        var core = new ReceiverCore(new FakePad(), Token);
        var ping = PingBytes();
        Assert.Equal(ping, core.Handle(ping, Lan, 0));
    }

    [Fact]
    public void Ping_from_public_source_or_wrong_token_returns_null()
    {
        var core = new ReceiverCore(new FakePad(), Token);
        Assert.Null(core.Handle(PingBytes(), Public, 0));
        Assert.Null(core.Handle(PingBytes(token: 1), Lan, 0));
    }

    [Fact]
    public void Tick_releases_pad_once_after_250ms_silence()
    {
        var pad = new FakePad();
        var core = new ReceiverCore(pad, Token);
        core.Tick(100);
        Assert.Equal(0, pad.Releases); // nothing applied yet
        core.Handle(StateBytes(1), Lan, 1000);
        core.Tick(1249);
        Assert.Equal(0, pad.Releases);
        core.Tick(1251);
        Assert.Equal(1, pad.Releases);
        core.Tick(1600);
        Assert.Equal(1, pad.Releases);
        Assert.False(core.IsActive(1600));
    }

    [Fact]
    public void After_watchdog_phone_restart_seq_zero_is_accepted()
    {
        var pad = new FakePad();
        var core = new ReceiverCore(pad, Token);
        core.Handle(StateBytes(5000), Lan, 0);
        core.Tick(300);
        core.Handle(StateBytes(0, steer: 123), Lan, 400);
        Assert.Equal(2, pad.Applied.Count);
        Assert.Equal((short)123, pad.Applied[1].StickX);
    }

    [Fact]
    public void Pings_alone_do_not_keep_pad_active()
    {
        var pad = new FakePad();
        var core = new ReceiverCore(pad, Token);
        core.Handle(StateBytes(1), Lan, 0);
        core.Handle(PingBytes(), Lan, 200);
        core.Tick(260);
        Assert.Equal(1, pad.Releases);
    }
}
