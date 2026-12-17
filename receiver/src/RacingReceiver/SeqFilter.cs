namespace RacingReceiver;

/// <summary>Accepts a sequence number only if it is newer than the last accepted (wrap-aware).</summary>
public sealed class SeqFilter
{
    ushort _last;
    bool _any;

    public bool Accept(ushort seq)
    {
        if (_any)
        {
            var diff = (ushort)(seq - _last);
            if (diff == 0 || diff > 32767) return false;
        }
        _last = seq;
        _any = true;
        return true;
    }

    public void Reset() => _any = false;
}
