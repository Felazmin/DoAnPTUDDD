using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace SportMatchAPI.Data;

public static class DemoSeeder
{
    public static async Task SeedAsync(SportMatchDbContext db, IPasswordHasher<ApiUser> hasher)
    {
        await using var transaction = await db.Database.BeginTransactionAsync();
        var identities = new[] {
            ("admin@nvh.demo", "", "Trần Thu Hà", "admin"),
            ("demo@nvh.vn", "0901234567", "Nguyễn Văn Hùng", "customer"),
            ("minhphat@nvh.demo", "0909000014", "Lê Minh Phát", "customer"),
            ("owner@nvh.demo", "", "Nguyễn Văn Hùng", "owner"),
            ("other-owner@nvh.demo", "", "Chủ sân kiểm thử khác", "owner"),
        };
        foreach (var (identifier, phone, name, role) in identities)
        {
            if (await db.Users.AnyAsync(u => u.Identifier == identifier)) continue;
            var user = new ApiUser {
                Id = Guid.NewGuid(), Identifier = identifier, Phone = phone.Length == 0 ? null : phone,
                DisplayName = name, Role = role, PasswordHash = "",
            };
            user.PasswordHash = hasher.HashPassword(user, "Demo1234");
            db.Users.Add(user);
        }
        await db.SaveChangesAsync();
        const string venueId = "cong-thuong-api";
        if (!await db.Venues.AnyAsync(v => v.Id == venueId))
        {
            var owner = await db.Users.SingleAsync(u => u.Identifier == "owner@nvh.demo");
            db.Venues.Add(new Venue { Id = venueId, Name = "Sân Cầu Lông Đại Học Công Thương", Address="73/1 Nguyễn Đỗ Cung, Tây Thạnh, TP.HCM", Phone="0901234567", Sport="Cầu lông", HasPublished=true, ReviewState="approved", Active=true, OwnerId = owner.Id, OpenHour = 6, CloseHour = 22 });
            for (var i = 1; i <= 3; i++)
                db.Courts.Add(new Court { VenueId = venueId, Name = $"Sân {i}", PricePerHour = 120000 });
            await db.SaveChangesAsync();
        }
        var employer=await db.Users.SingleAsync(u=>u.Identifier=="owner@nvh.demo");
        var staff=new[]{("0909000001","Trần Minh Hoàng","Điều phối",true,true,true,true),
            ("0909000002","Lê Thanh Tùng","Theo dõi lịch",false,false,false,false),
            ("0909000003","Nguyễn Thảo Vy","Lễ tân",true,false,false,false)};
        foreach(var (phone,name,position,attendance,onsite,refund,reports) in staff){
            if(await db.Users.AnyAsync(u=>u.Identifier==phone||u.Phone==phone))continue;
            var u=new ApiUser{Id=Guid.NewGuid(),Identifier=phone,Phone=phone,DisplayName=name,Role="employee",PasswordHash=""};
            u.PasswordHash=hasher.HashPassword(u,"Demo1234");db.Users.Add(u);
            db.StaffProfiles.Add(new StaffProfile{UserId=u.Id,OwnerId=employer.Id,Position=position,Schedule=true,Attendance=attendance,Onsite=onsite,Refund=refund,Reports=reports});
            db.StaffVenues.Add(new StaffVenue{UserId=u.Id,VenueId=venueId});
            var today=DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).Date;
            for(var day=1;day<=3;day++)db.StaffShifts.Add(new StaffShift{Id=Guid.NewGuid(),UserId=u.Id,VenueId=venueId,Start=new DateTimeOffset(today.AddDays(day).AddHours(8),TimeSpan.FromHours(7)),Hours=8,Note="Ca demo kiểm thử"});
        }
        await db.SaveChangesAsync();
        await transaction.CommitAsync();
    }
}
