using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using SportMatchAPI.Data;

namespace SportMatchAPI.Data.Migrations;

[DbContext(typeof(SportMatchDbContext))]
[Migration("20261123160000_LegacyVenueBackfill")]
public sealed class LegacyVenueBackfill : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.Sql("""
            UPDATE Venues SET Name=N'Sân Cầu Lông Đại Học Công Thương',
                Address=N'73/1 Nguyễn Đỗ Cung, Tây Thạnh, TP.HCM',
                Phone='0901234567', Sport=N'Cầu lông', Active=1
            WHERE Id='cong-thuong-api' AND Address='';
            UPDATE Venues SET Sport=N'Cầu lông' WHERE Sport='';
            UPDATE Bookings SET HourlyRatesJson = '[' +
                REPLICATE(CONVERT(varchar(12), HourlyPrice) + ',', Hours-1) +
                CONVERT(varchar(12), HourlyPrice) + ']'
            WHERE ISJSON(HourlyRatesJson)<>1 OR HourlyRatesJson='[]';
            """);
    }
    protected override void Down(MigrationBuilder migrationBuilder) { }
}
