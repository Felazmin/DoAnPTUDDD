using System.ComponentModel.DataAnnotations;

namespace SportMatchAPI.Contracts;

public sealed record LoginRequest(
    [Required, StringLength(160)] string Identifier,
    [Required, StringLength(128, MinimumLength = 8)] string Password);

public sealed record BookingRequest(
    Guid RequestId,
    [Range(1, int.MaxValue)] int CourtId,
    DateOnly Date,
    [Range(0, 23)] int StartHour,
    [Range(1, 4)] int Hours,
    [Required, StringLength(60, MinimumLength = 2)] string ContactName,
    [Required, RegularExpression(@"^0[35789]\d{8}$")] string ContactPhone,
    [Range(1, int.MaxValue)] int ExpectedHourlyPrice,
    [MaxLength(4)] int[]? ExpectedHourlyRates = null, CancellationPolicyQuote? ExpectedCancellationPolicy=null,
    [Required,RegularExpression("^(onsite|transfer)$")] string PaymentMethod="onsite",
    [StringLength(64)] string? ExpectedBankRevision=null,
    [StringLength(30)]string? VoucherCode=null,[Range(0,10000000)]int? ExpectedDiscount=null,
    [StringLength(64)]string? ExpectedVoucherRevision=null);
public sealed record CancellationPolicyQuote(int ThresholdHours,int MinimumHours,int EarlyPercent,int LatePercent);

public sealed record ReceiptRequest([Required, StringLength(64)] string Revision);
public sealed record StaffRequest(Guid RequestId,[Required,StringLength(100,MinimumLength=2)]string Name,
    [Required,RegularExpression(@"^0[35789]\d{8}$")]string Phone,[Required,StringLength(80,MinimumLength=2)]string Position,
    bool Active,[Required,MaxLength(5)]string[] Permissions,[Required,MinLength(1),MaxLength(100)]string[] VenueIds,
    [StringLength(128,MinimumLength=8)]string? Password=null,string? Revision=null);
public sealed record ShiftRequest(Guid RequestId,Guid UserId,[Required,StringLength(80)]string VenueId,
    DateTimeOffset Start,[Range(1,12)]int Hours,[StringLength(300)]string Note="");
public sealed record AttendanceRequest([Required,StringLength(64)]string Revision,[Required,RegularExpression("^(checked_in|completed|absent)$")]string State);
public sealed record CancellationRequest(Guid RequestId, [Required, StringLength(64)] string Revision,
    [Required, StringLength(300, MinimumLength=5)] string Reason,
    [Range(0,int.MaxValue)] int? ExpectedRefundAmount=null);
public sealed record CancellationDecisionRequest(Guid RequestId, [Required, StringLength(64)] string Revision,
    bool Approve, [Required, StringLength(300, MinimumLength=5)] string Note);
public sealed record RefundRecordRequest(Guid RequestId, [Required, StringLength(64)] string Revision,
    [Required, RegularExpression("^(cash|transfer)$")] string Method,
    [Required, StringLength(100, MinimumLength=5)] string Reference);
public sealed record CancellationPolicyRequest([Required, StringLength(64)] string Revision,
    [Range(1,168)] int ThresholdHours, [Range(0,168)] int MinimumHours,
    [Range(0,100)] int EarlyPercent, [Range(0,100)] int LatePercent);

public sealed record VenueRequest(
    [Required, StringLength(200, MinimumLength = 3)] string Name,
    [Required, StringLength(400, MinimumLength = 5)] string Address,
    [Required, StringLength(40)] string Sport,
    [Required, RegularExpression(@"^0[35789]\d{8}$")] string Phone,
    [Range(0, 23)] int OpenHour, [Range(1, 24)] int CloseHour, bool Active,
    string? Revision = null, Guid? RequestId = null);
public sealed record CourtRequest(
    [Required, StringLength(100, MinimumLength = 2)] string Name,
    [Range(10000, 1000000)] int PricePerHour, bool Active, string? Revision = null);
public sealed record BandRequest([Range(1,7)] int Weekday, [Range(0,23)] int FromHour,
    [Range(1,24)] int ToHour, DateOnly FromDate, DateOnly ToDate,
    [Range(10000,1000000)] int Price);
public sealed record BandsRequest([Required, StringLength(64)] string Revision,
    [Required, MaxLength(100)] BandRequest[] Bands);
public sealed record BlockRequest([Range(1,int.MaxValue)] int CourtId, DateOnly Date,
    [Range(0,23)] int StartHour, [Range(1,24)] int Hours,
    [Required, StringLength(300, MinimumLength=3)] string Reason, Guid RequestId);
