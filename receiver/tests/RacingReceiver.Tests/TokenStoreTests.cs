namespace RacingReceiver.Tests;

public class TokenStoreTests : IDisposable
{
    readonly string _dir = Path.Combine(Path.GetTempPath(), "racing-token-" + Guid.NewGuid());
    string FilePath => Path.Combine(_dir, "token.txt");

    public void Dispose()
    {
        if (Directory.Exists(_dir)) Directory.Delete(_dir, true);
    }

    [Fact]
    public void Token_created_when_missing_and_reloaded_same()
    {
        var first = TokenStore.LoadOrCreate(FilePath);
        Assert.True(File.Exists(FilePath));
        Assert.Equal(first, TokenStore.LoadOrCreate(FilePath));
    }

    [Fact]
    public void Token_file_with_garbage_is_replaced()
    {
        Directory.CreateDirectory(_dir);
        File.WriteAllText(FilePath, "not a token");
        var t = TokenStore.LoadOrCreate(FilePath);
        Assert.Equal(t, TokenStore.LoadOrCreate(FilePath));
        Assert.Matches("^[0-9]{4}$", File.ReadAllText(FilePath).Trim());
    }

    [Fact]
    public void Token_still_returned_when_file_cannot_be_written()
    {
        Directory.CreateDirectory(_dir);
        File.WriteAllText(FilePath, "x");
        // A path below a regular file: CreateDirectory and WriteAllText both fail.
        var bad = Path.Combine(FilePath, "sub", "token.txt");
        var t = TokenStore.LoadOrCreate(bad);
        Assert.Matches("^[0-9]{4}$", TokenStore.Format(t));
    }

    [Fact]
    public void Token_formats_as_4_digits_with_leading_zeros()
    {
        Assert.Equal("0010", TokenStore.Format(10));
        Assert.Equal("9999", TokenStore.Format(9999));
    }

    [Fact]
    public void Old_8_digit_token_file_is_replaced_by_a_4_digit_code()
    {
        Directory.CreateDirectory(_dir);
        File.WriteAllText(FilePath, "AABBCCDD");
        var t = TokenStore.LoadOrCreate(FilePath);
        Assert.InRange(t, 0u, 9999u);
        Assert.Matches("^[0-9]{4}$", File.ReadAllText(FilePath).Trim());
    }

    [Fact]
    public void Existing_4_digit_token_file_is_kept()
    {
        Directory.CreateDirectory(_dir);
        File.WriteAllText(FilePath, "0042");
        Assert.Equal(42u, TokenStore.LoadOrCreate(FilePath));
    }

    [Fact]
    public void Created_tokens_are_always_below_10000()
    {
        for (var i = 0; i < 200; i++)
        {
            var path = Path.Combine(_dir, $"t{i}.txt");
            Assert.InRange(TokenStore.LoadOrCreate(path), 0u, 9999u);
        }
    }
}
