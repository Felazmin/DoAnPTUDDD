using System.ComponentModel.DataAnnotations;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public static class AccountIdentity
{
    public static string Normalize(string value) => value.Contains('@') ? value.Trim().ToLowerInvariant() : Regex.Replace(value.Trim(), @"[\s()-]", "");
    public static bool IsPhone(string value) => Regex.IsMatch(value, @"^0[35789]\d{8}$");
    public static bool IsEmail(string value) => value.Length <= 160 && new EmailAddressAttribute().IsValid(value) && Regex.IsMatch(value, @"^[^\s@]+@[^\s@]+\.[^\s@]+$");
    public static bool Password(string value) => value.Length is >= 8 and <= 128 && Regex.IsMatch(value, "[A-Za-z]") && Regex.IsMatch(value, "[0-9]");
    public static string CodeHash(string code) { var normalized = Regex.Replace(code, @"[-\s]", "").ToUpperInvariant(); return Regex.IsMatch(normalized, "^[A-F0-9]{40}$") ? Convert.ToHexString(SHA256.HashData(Encoding.ASCII.GetBytes(normalized))) : ""; }
    public static bool Matches(string expected, string actual) => expected.Length == 64 && actual.Length == 64 && CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(expected), Encoding.ASCII.GetBytes(actual));
    public static Task LockIdentities(SportMatchDbContext db, CancellationToken ct) => db.Database.ExecuteSqlRawAsync("DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource='SportMatch:account-identities', @LockMode='Exclusive', @LockOwner='Transaction', @LockTimeout=10000; IF @r<0 THROW 51003,'Account busy. Retry.',1;", ct);
}
