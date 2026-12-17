using System.Net;

namespace RacingReceiver.Tests;

public class FilterTests
{
    [Fact]
    public void Seq_first_packet_accepted() => Assert.True(new SeqFilter().Accept(40000));

    [Fact]
    public void Seq_increasing_accepted()
    {
        var f = new SeqFilter();
        Assert.True(f.Accept(1));
        Assert.True(f.Accept(2));
        Assert.True(f.Accept(10));
    }

    [Fact]
    public void Seq_duplicate_rejected()
    {
        var f = new SeqFilter();
        Assert.True(f.Accept(7));
        Assert.False(f.Accept(7));
    }

    [Fact]
    public void Seq_older_rejected()
    {
        var f = new SeqFilter();
        Assert.True(f.Accept(100));
        Assert.False(f.Accept(99));
    }

    [Fact]
    public void Seq_wraps()
    {
        var f = new SeqFilter();
        Assert.True(f.Accept(65535));
        Assert.True(f.Accept(0));
        Assert.True(f.Accept(1));
    }

    [Fact]
    public void Seq_after_Reset_accepts_any()
    {
        var f = new SeqFilter();
        Assert.True(f.Accept(5000));
        Assert.False(f.Accept(0));
        f.Reset();
        Assert.True(f.Accept(0));
    }

    [Theory]
    [InlineData("10.0.0.5")]
    [InlineData("172.16.0.1")]
    [InlineData("172.31.255.255")]
    [InlineData("192.168.1.9")]
    [InlineData("169.254.1.1")]
    [InlineData("fe80::1")]
    [InlineData("::ffff:192.168.1.9")]
    public void Lan_allows_private_and_link_local(string ip) =>
        Assert.True(LanFilter.IsAllowed(IPAddress.Parse(ip)));

    [Theory]
    [InlineData("8.8.8.8")]
    [InlineData("172.32.0.1")]
    [InlineData("172.15.0.1")]
    [InlineData("127.0.0.1")]
    [InlineData("2001:4860:4860::8888")]
    [InlineData("::ffff:8.8.8.8")]
    public void Lan_rejects_public_and_loopback(string ip) =>
        Assert.False(LanFilter.IsAllowed(IPAddress.Parse(ip)));
}
