using System.Drawing.Drawing2D;

namespace RacingReceiver;

/// <summary>Colours shared by the receiver window (match the phone app).</summary>
static class Theme
{
    public static readonly Color Bg = Color.FromArgb(0x0B, 0x0E, 0x11);
    public static readonly Color Card = Color.FromArgb(0x14, 0x1A, 0x20);
    public static readonly Color Border = Color.FromArgb(0x2A, 0x33, 0x3B);
    public static readonly Color Track = Color.FromArgb(0x10, 0x15, 0x1A);
    public static readonly Color Text = Color.FromArgb(0xE6, 0xF1, 0xF6);
    public static readonly Color Dim = Color.FromArgb(0x8A, 0x96, 0xA0);
    public static readonly Color Cyan = Color.FromArgb(0x4F, 0xC3, 0xF7);
    public static readonly Color Red = Color.FromArgb(0xFF, 0x4B, 0x4B);
    public static readonly Color Green = Color.FromArgb(0x2E, 0xE5, 0x9D);

    public static GraphicsPath Rounded(Rectangle r, int radius)
    {
        var d = radius * 2;
        var p = new GraphicsPath();
        p.AddArc(r.X, r.Y, d, d, 180, 90);
        p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }
}

/// <summary>Base for the custom-drawn controls: flicker-free, smooth edges.</summary>
abstract class Panel2 : Control
{
    protected Panel2()
    {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint |
                 ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        BackColor = Theme.Bg;
    }
}

/// <summary>Horizontal level bar. Centred bars fill from the middle (steering).</summary>
sealed class LiveBar : Panel2
{
    readonly Color _color;
    readonly bool _centered;
    double _value;
    public string Caption { get; init; } = "";

    public LiveBar(Color color, bool centered)
    {
        _color = color;
        _centered = centered;
        Height = 36;
    }

    /// <summary>0..1, or -1..1 for a centred bar.</summary>
    public double Value
    {
        get => _value;
        set { value = Math.Clamp(value, _centered ? -1 : 0, 1); if (value != _value) { _value = value; Invalidate(); } }
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
        using var small = new Font("Segoe UI", 8.5f, FontStyle.Bold);
        TextRenderer.DrawText(g, Caption, small, new Point(0, 0), Theme.Dim);
        var pct = _centered ? $"{_value * 100:+0;-0;0}%" : $"{_value * 100:0}%";
        TextRenderer.DrawText(g, pct, small, new Point(Width - TextRenderer.MeasureText(pct, small).Width, 0), Theme.Text);

        var track = new Rectangle(0, 18, Width - 1, 16);
        using (var tp = Theme.Rounded(track, 8))
        {
            using var tb = new SolidBrush(Theme.Track);
            g.FillPath(tb, tp);
            using var pen = new Pen(Theme.Border);
            g.DrawPath(pen, tp);
        }
        var inner = Rectangle.Inflate(track, -3, -3);
        var mid = inner.Left + inner.Width / 2;
        var from = _centered ? mid : inner.Left;
        var to = _centered ? mid + (int)(_value * inner.Width / 2) : inner.Left + (int)(_value * inner.Width);
        var fill = new Rectangle(Math.Min(from, to), inner.Top, Math.Abs(to - from), inner.Height);
        if (fill.Width > 1)
        {
            using var fp = Theme.Rounded(fill, Math.Min(5, fill.Width / 2));
            using var glow = new Pen(Color.FromArgb(70, _color), 5);
            g.DrawPath(glow, fp);
            using var fb = new LinearGradientBrush(fill, ControlPaint.Light(_color, 0.35f), _color, LinearGradientMode.Vertical);
            g.FillPath(fb, fp);
        }
        if (_centered)
        {
            using var tick = new Pen(Color.FromArgb(120, Theme.Dim));
            g.DrawLine(tick, mid, track.Top + 2, mid, track.Bottom - 2);
        }
    }
}

/// <summary>Small lit label for a button (handbrake, gear up, gear down).</summary>
sealed class Chip : Panel2
{
    readonly Color _color;
    bool _on;
    public string Caption { get; init; } = "";

    public Chip(Color color) { _color = color; Size = new Size(160, 30); }

    public bool On { get => _on; set { if (value != _on) { _on = value; Invalidate(); } } }

    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        var r = new Rectangle(1, 1, Width - 3, Height - 3);
        using var p = Theme.Rounded(r, 9);
        using var bg = new SolidBrush(_on ? Color.FromArgb(0x1E, _color.R / 4, _color.G / 4, _color.B / 4) : Theme.Card);
        g.FillPath(bg, p);
        using var pen = new Pen(_on ? _color : Theme.Border, _on ? 1.6f : 1f);
        if (_on) { using var glow = new Pen(Color.FromArgb(70, _color), 5); g.DrawPath(glow, p); }
        g.DrawPath(pen, p);
        using var f = new Font("Segoe UI", 9f, FontStyle.Bold);
        var size = TextRenderer.MeasureText(Caption, f);
        TextRenderer.DrawText(g, Caption, f, new Point((Width - size.Width) / 2, (Height - size.Height) / 2),
            _on ? Theme.Text : Theme.Dim);
    }
}

/// <summary>Connection status with a coloured dot.</summary>
sealed class StatusPill : Panel2
{
    bool _active;
    string _text = "";

    public void Set(bool active, string text)
    {
        if (active == _active && text == _text) return;
        _active = active; _text = text; Invalidate();
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        var c = _active ? Theme.Green : Theme.Dim;
        var r = new Rectangle(0, 0, Width - 1, Height - 1);
        using var p = Theme.Rounded(r, 10);
        using var bg = new SolidBrush(_active ? Color.FromArgb(0x0B, 0x16, 0x12) : Theme.Card);
        g.FillPath(bg, p);
        using var pen = new Pen(Color.FromArgb(_active ? 190 : 255, _active ? c : Theme.Border), 1.3f);
        g.DrawPath(pen, p);
        using var dotGlow = new SolidBrush(Color.FromArgb(_active ? 70 : 0, c));
        g.FillEllipse(dotGlow, 10, Height / 2 - 9, 18, 18);
        using var dot = new SolidBrush(c);
        g.FillEllipse(dot, 14, Height / 2 - 5, 10, 10);
        using var f = new Font("Segoe UI", 10f, FontStyle.Bold);
        TextRenderer.DrawText(g, _text, f, new Point(36, (Height - f.Height) / 2 - 1), _active ? c : Theme.Dim);
    }
}

/// <summary>The "connect your phone" box: address, port and code in large type.</summary>
sealed class ConnectCard : Panel2
{
    readonly string _addresses, _port, _code, _hint;

    public ConnectCard(string addresses, int port, string code)
    {
        _addresses = addresses; _port = port.ToString(); _code = code;
        _hint = $"Allow UDP {port} on Private networks in Windows Firewall.";
        Size = new Size(512, 136);
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        var r = new Rectangle(0, 0, Width - 1, Height - 1);
        using var p = Theme.Rounded(r, 14);
        using var bg = new LinearGradientBrush(r, Color.FromArgb(0x1A, 0x22, 0x2A), Theme.Card, LinearGradientMode.Vertical);
        g.FillPath(bg, p);
        using var pen = new Pen(Theme.Border, 1.3f);
        g.DrawPath(pen, p);

        using var cap = new Font("Segoe UI", 8f, FontStyle.Bold);
        using var mono = new Font("Consolas", 13f, FontStyle.Bold);
        using var code = new Font("Consolas", 34f, FontStyle.Bold);
        TextRenderer.DrawText(g, "ENTER THESE ON YOUR PHONE", cap, new Point(18, 12), Theme.Dim);
        TextRenderer.DrawText(g, "ADDRESS", cap, new Point(18, 38), Theme.Dim);
        TextRenderer.DrawText(g, _addresses, mono, new Point(18, 54), Theme.Text);
        TextRenderer.DrawText(g, "PORT", cap, new Point(18, 92), Theme.Dim);
        TextRenderer.DrawText(g, _port, mono, new Point(18, 106), Theme.Text);

        // Code: big, glowing, in its own inset.
        var box = new Rectangle(Width - 190, 30, 172, 72);
        using var bp = Theme.Rounded(box, 12);
        using var bb = new SolidBrush(Theme.Track);
        g.FillPath(bb, bp);
        using var glow = new Pen(Color.FromArgb(60, Theme.Cyan), 5);
        g.DrawPath(glow, bp);
        using var bpen = new Pen(Theme.Cyan, 1.4f);
        g.DrawPath(bpen, bp);
        TextRenderer.DrawText(g, "CODE", cap, new Point(box.X + 12, box.Y + 6), Theme.Dim);
        var sz = TextRenderer.MeasureText(_code, code);
        TextRenderer.DrawText(g, _code, code, new Point(box.X + (box.Width - sz.Width) / 2, box.Y + 18), Theme.Cyan);

        using var small = new Font("Segoe UI", 7.5f);
        TextRenderer.DrawText(g, _hint, small, new Rectangle(box.X, 106, box.Width, 26), Theme.Dim,
            TextFormatFlags.WordBreak | TextFormatFlags.HorizontalCenter);
    }
}
