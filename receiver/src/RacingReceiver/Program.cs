namespace RacingReceiver;

static class Program
{
    const int Port = 9876;
    const string DriverUrl = "https://github.com/nefarius/ViGEmBus/releases";

    [STAThread]
    static void Main()
    {
        ApplicationConfiguration.Initialize();

        ViGEmGamepad pad;
        try { pad = new ViGEmGamepad(); }
        catch (DriverMissingException)
        {
            MessageBox.Show(
                "The ViGEmBus driver is not installed, so no virtual gamepad can be created.\n\n" +
                $"Install it from:\n{DriverUrl}\n\nThen start this program again.",
                "Racing Controller Receiver", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return;
        }
        catch (PadStartException e)
        {
            MessageBox.Show(
                $"The virtual gamepad could not be created:\n{e.Message}\n\n" +
                $"Try restarting the PC or reinstalling ViGEmBus:\n{DriverUrl}",
                "Racing Controller Receiver", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return;
        }

        var token = TokenStore.LoadOrCreate(TokenStore.DefaultPath);
        var core = new ReceiverCore(pad, token);
        var host = new UdpHost(core, Port);
        try { host.Start(); }
        catch (PortInUseException)
        {
            MessageBox.Show($"Port {Port} is already in use. Close the other receiver and try again.",
                "Racing Controller Receiver", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            pad.Dispose();
            return;
        }

        Application.Run(new MainForm(core, host, token, Port));
        pad.Dispose();
    }
}
