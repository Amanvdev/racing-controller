using Nefarius.ViGEm.Client;
using Nefarius.ViGEm.Client.Exceptions;
using Nefarius.ViGEm.Client.Targets;
using Nefarius.ViGEm.Client.Targets.Xbox360;

namespace RacingReceiver;

public sealed class DriverMissingException : Exception
{
    public DriverMissingException() : base("ViGEmBus driver not found.") { }
}

/// <summary>The virtual pad could not be created for a reason other than a missing driver (access, version, no free slot…).</summary>
public sealed class PadStartException : Exception
{
    public PadStartException(string message, Exception inner) : base(message, inner) { }
}

public sealed class PortInUseException : Exception
{
    public PortInUseException(int port) : base($"Port {port} is already in use.") { }
}

/// <summary>Virtual Xbox 360 pad via ViGEmBus. Callers serialize access.</summary>
public sealed class ViGEmGamepad : IGamepad, IDisposable
{
    readonly ViGEmClient _client;
    readonly IXbox360Controller _pad;

    public ViGEmGamepad()
    {
        try { _client = new ViGEmClient(); }
        catch (VigemBusNotFoundException) { throw new DriverMissingException(); }
        catch (Exception e) { throw new PadStartException(e.Message, e); }

        try
        {
            _pad = _client.CreateXbox360Controller();
            _pad.AutoSubmitReport = false;
            _pad.Connect();
        }
        catch (Exception e)
        {
            _client.Dispose();
            throw new PadStartException(e.Message, e);
        }
    }

    public void Apply(PadState s)
    {
        _pad.SetAxisValue(Xbox360Axis.LeftThumbX, s.StickX);
        _pad.SetSliderValue(Xbox360Slider.LeftTrigger, s.LeftTrigger);
        _pad.SetSliderValue(Xbox360Slider.RightTrigger, s.RightTrigger);
        _pad.SetButtonState(Xbox360Button.A, s.A);
        _pad.SetButtonState(Xbox360Button.RightShoulder, s.RightShoulder);
        _pad.SetButtonState(Xbox360Button.LeftShoulder, s.LeftShoulder);
        _pad.SubmitReport();
    }

    public void Release() => Apply(default);

    public void Dispose()
    {
        _pad.Disconnect();
        _client.Dispose();
    }
}
