namespace RacingReceiver;

public readonly record struct PadState(
    short StickX, byte LeftTrigger, byte RightTrigger,
    bool A, bool RightShoulder, bool LeftShoulder);

public interface IGamepad
{
    void Apply(PadState s);
    void Release();
}

public static class PadMapper
{
    /// <summary>steer = left stick X, brake = LT, throttle = RT, handbrake = A, shift up/down = RB/LB.</summary>
    public static PadState Map(StatePacket p) => new(
        p.Steer,
        p.Brake,
        p.Throttle,
        (p.Buttons & Buttons.Handbrake) != 0,
        (p.Buttons & Buttons.ShiftUp) != 0,
        (p.Buttons & Buttons.ShiftDown) != 0);
}
