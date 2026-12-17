using System.Globalization;
using System.Security.Cryptography;

namespace RacingReceiver;

/// <summary>Pairing token: random number 0-9999 kept in a small file, shown as 4 digits (enough for a home network).</summary>
public static class TokenStore
{
    public static string DefaultPath =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
            "RacingReceiver", "token.txt");

    public static string Format(uint token) => token.ToString("D4", CultureInfo.InvariantCulture);

    public static uint LoadOrCreate(string path)
    {
        try
        {
            var text = File.Exists(path) ? File.ReadAllText(path).Trim() : "";
            if (text.Length == 4 && uint.TryParse(text, NumberStyles.None,
                    CultureInfo.InvariantCulture, out var existing))
                return existing;
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }

        var token = (uint)RandomNumberGenerator.GetInt32(10000);
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            File.WriteAllText(path, Format(token));
        }
        catch (IOException) { /* not persisted: the code changes next start, but the receiver still runs */ }
        catch (UnauthorizedAccessException) { }
        return token;
    }
}
