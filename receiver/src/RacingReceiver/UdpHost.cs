using System.Diagnostics;
using System.Net;
using System.Net.Sockets;

namespace RacingReceiver;

/// <summary>UDP socket and timer around <see cref="ReceiverCore"/>. All core access is locked.</summary>
public sealed class UdpHost : IDisposable
{
    const int SioUdpConnReset = -1744830452;

    readonly ReceiverCore _core;
    readonly int _port;
    readonly Stopwatch _clock = Stopwatch.StartNew();
    UdpClient? _client;
    Thread? _thread;
    System.Threading.Timer? _tick;

    public UdpHost(ReceiverCore core, int port)
    {
        _core = core;
        _port = port;
    }

    public object Gate { get; } = new();

    public void Start()
    {
        try { _client = new UdpClient(new IPEndPoint(IPAddress.Any, _port)); }
        catch (SocketException e) when (e.SocketErrorCode == SocketError.AddressAlreadyInUse)
        {
            throw new PortInUseException(_port);
        }
        // Without this, an ICMP "port unreachable" after we reply kills Receive on Windows.
        _client.Client.IOControl((IOControlCode)SioUdpConnReset, new byte[4], null);

        _thread = new Thread(ReceiveLoop) { IsBackground = true, Name = "udp-receive" };
        _thread.Start();
        _tick = new System.Threading.Timer(_ =>
        {
            lock (Gate) _core.Tick(_clock.ElapsedMilliseconds);
        }, null, 20, 20);
    }

    void ReceiveLoop()
    {
        var client = _client!;
        var from = new IPEndPoint(IPAddress.Any, 0);
        while (true)
        {
            try
            {
                var data = client.Receive(ref from);
                byte[]? reply;
                lock (Gate) reply = _core.Handle(data, from.Address, _clock.ElapsedMilliseconds);
                if (reply != null) client.Send(reply, reply.Length, from);
            }
            catch (ObjectDisposedException) { return; }
            catch (SocketException e) when (e.SocketErrorCode == SocketError.Interrupted) { return; }
            catch (SocketException)
            {
                // Transient (e.g. connection reset): keep listening, but never spin at full CPU.
                Thread.Sleep(20);
            }
        }
    }

    public void Dispose()
    {
        // Stop the timer (waiting for a running tick) and the socket, then let the receive thread
        // finish, so nothing touches the pad after the caller disposes it.
        using (var done = new ManualResetEvent(false))
        {
            if (_tick != null && _tick.Dispose(done)) done.WaitOne(1000);
        }
        _client?.Dispose();
        _thread?.Join(1000);
    }
}
