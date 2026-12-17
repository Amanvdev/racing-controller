using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;

namespace RacingReceiver;

/// <summary>Shows how to connect and live pad state (also serves as the test tool).</summary>
public sealed class MainForm : Form
{
    readonly ReceiverCore _core;
    readonly UdpHost _host;
    readonly StatusPill _status = new() { Size = new Size(512, 34) };
    readonly Label _diag = new()
    {
        AutoSize = false, Size = new Size(512, 32), ForeColor = Theme.Red,
        Font = new Font("Segoe UI", 9f), BackColor = Theme.Bg,
    };
    readonly LiveBar _steer = new(Theme.Cyan, centered: true) { Caption = "STEERING", Size = new Size(512, 36) };
    readonly LiveBar _brake = new(Theme.Red, centered: false) { Caption = "BRAKE (left trigger)", Size = new Size(512, 36) };
    readonly LiveBar _throttle = new(Theme.Green, centered: false) { Caption = "ACCELERATOR (right trigger)", Size = new Size(512, 36) };
    readonly Chip _handbrake = new(Theme.Red) { Caption = "HANDBRAKE" };
    readonly Chip _up = new(Theme.Cyan) { Caption = "GEAR UP" };
    readonly Chip _down = new(Theme.Cyan) { Caption = "GEAR DOWN" };
    readonly System.Windows.Forms.Timer _timer = new() { Interval = 50 };
    long _lastCount;
    string _rateText = "0 packets/s";
    DateTime _lastRateTime = DateTime.UtcNow;

    public MainForm(ReceiverCore core, UdpHost host, uint token, int port)
    {
        _core = core;
        _host = host;
        Text = "Racing Controller Receiver";
        ClientSize = new Size(560, 520);
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        BackColor = Theme.Bg;
        DoubleBuffered = true;

        void Place(Control c, int y) { c.Location = new Point(24, y); Controls.Add(c); }
        Place(new Label
        {
            AutoSize = true, Text = "Racing Controller Receiver", ForeColor = Theme.Text,
            Font = new Font("Segoe UI", 15f, FontStyle.Bold), BackColor = Theme.Bg,
        }, 16);
        Place(new Label
        {
            AutoSize = true, Text = "Turns your phone into a steering wheel for Windows games",
            ForeColor = Theme.Dim, Font = new Font("Segoe UI", 9f), BackColor = Theme.Bg,
        }, 46);
        Place(new ConnectCard(string.Join("\n", LocalAddresses()), port, TokenStore.Format(token)), 78);
        Place(_status, 226);
        Place(_diag, 266);
        Place(new Label
        {
            AutoSize = true, Text = "LIVE INPUT", ForeColor = Theme.Dim,
            Font = new Font("Segoe UI", 8f, FontStyle.Bold), BackColor = Theme.Bg,
        }, 306);
        Place(_steer, 326);
        Place(_brake, 372);
        Place(_throttle, 418);
        _handbrake.Location = new Point(24, 468); Controls.Add(_handbrake);
        _up.Location = new Point(24 + 176, 468); Controls.Add(_up);
        _down.Location = new Point(24 + 352, 468); Controls.Add(_down);

        _timer.Tick += (_, _) => Refresh_();
        _timer.Start();
        FormClosed += (_, _) => _host.Dispose();
    }

    static IEnumerable<string> LocalAddresses() =>
        NetworkInterface.GetAllNetworkInterfaces()
            .Where(n => n.OperationalStatus == OperationalStatus.Up &&
                        n.NetworkInterfaceType != NetworkInterfaceType.Loopback)
            .SelectMany(n => n.GetIPProperties().UnicastAddresses)
            .Select(a => a.Address)
            .Where(a => a.AddressFamily == AddressFamily.InterNetwork && LanFilter.IsAllowed(a))
            .Select(a => a.ToString())
            .DefaultIfEmpty("(no network found)");

    void Refresh_()
    {
        PadState s;
        long count, wrongCode, nonLocal;
        lock (_host.Gate)
        {
            s = _core.LastState;
            count = _core.PacketCount;
            wrongCode = _core.WrongCodeCount;
            nonLocal = _core.NonLocalCount;
        }
        _diag.Text = (wrongCode > 0 ? $"Ignored {wrongCode} packets with a WRONG CODE. Re-enter the code on the phone.\n" : "") +
                     (nonLocal > 0 ? $"Ignored {nonLocal} packets from a non-local address." : "");
        _steer.Value = s.StickX / 32768.0;
        _brake.Value = s.LeftTrigger / 255.0;
        _throttle.Value = s.RightTrigger / 255.0;
        _handbrake.On = s.A;
        _up.On = s.RightShoulder;
        _down.On = s.LeftShoulder;

        var now = DateTime.UtcNow;
        var dt = (now - _lastRateTime).TotalSeconds;
        if (dt >= 1)
        {
            _rateText = $"{(count - _lastCount) / dt:0} packets/s";
            _lastCount = count;
            _lastRateTime = now;
        }
        var receiving = IsReceiving(count);
        _status.Set(receiving, receiving ? $"RECEIVING FROM PHONE  \u2022  {_rateText}" : "WAITING FOR PHONE\u2026");
    }

    long _prevCountForStatus;
    DateTime _prevCountTime = DateTime.MinValue;

    // Receiving = packet count changed within the last 500 ms.
    bool IsReceiving(long count)
    {
        var now = DateTime.UtcNow;
        if (count != _prevCountForStatus)
        {
            _prevCountForStatus = count;
            _prevCountTime = now;
        }
        return (now - _prevCountTime).TotalMilliseconds < 500;
    }
}
