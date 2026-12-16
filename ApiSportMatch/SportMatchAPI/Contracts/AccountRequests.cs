using System.ComponentModel.DataAnnotations;
namespace SportMatchAPI.Contracts;

public sealed record RegisterAccountRequest(Guid RequestId,
    [Required, StringLength(100, MinimumLength = 2)] string Name,
    [Required, StringLength(160)] string Identifier,
    [Required, StringLength(128, MinimumLength = 8)] string Password,
    [Required, StringLength(64, MinimumLength = 40)] string RecoveryCode, bool Consent);
public sealed record ProfileRequest([Required, StringLength(64)] string Revision,
    [Required, StringLength(100, MinimumLength = 2)] string Name,
    [StringLength(20)] string? Phone, [StringLength(160)] string? Email,
    [Range(1900, 2100)] int? BirthYear);
public sealed record PasswordRequest([Required, StringLength(128, MinimumLength = 8)] string CurrentPassword,
    [Required, StringLength(128, MinimumLength = 8)] string NewPassword);
public sealed record RecoveryCodeRequest([Required, StringLength(128, MinimumLength = 8)] string CurrentPassword,
    [Required, StringLength(64, MinimumLength = 40)] string NewRecoveryCode,
    [Required, StringLength(64)] string Revision);
public sealed record ResetAccountRequest(Guid RequestId,
    [Required, StringLength(160)] string Identifier,
    [Required, StringLength(64, MinimumLength = 40)] string RecoveryCode,
    [Required, StringLength(128, MinimumLength = 8)] string NewPassword,
    [Required, StringLength(64, MinimumLength = 40)] string NewRecoveryCode);
