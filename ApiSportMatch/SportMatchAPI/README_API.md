# SportMatch API

Phạm vi: backend quản lý nhiều cơ sở theo chủ sở hữu, sân con, giá theo giờ/ngày,
khóa giờ, đặt giờ nguyên và thanh toán tại sân. Đã nối vào giao diện Flutter chính.
Đã có yêu cầu/duyệt hủy, ghi nhận hoàn tiền thủ công, nhân viên/phân quyền/phân ca cơ bản
và báo cáo thu chi. Đã bổ sung đăng ký khách, hồ sơ và đổi/khôi phục mật khẩu bằng mã riêng.
Đã có avatar, ảnh sân/ảnh bìa và giấy tờ riêng tư. Chưa nối ảnh chứng từ thanh toán,
nghiệp vụ admin đầy đủ, giải đấu, vé social hoặc push notification.

## Cấu hình và khởi tạo

Project dùng .NET 10, EF Core SQL Server 10.0.13, xác thực bearer tích hợp ASP.NET Core,
PasswordHasher cho mật khẩu và rowversion chống ghi nhận thu lặp.

1. Lưu ConnectionStrings:SportMatchDb trong appsettings.json hoặc User Secrets.
   Dùng appsettings.example.json làm mẫu, không chia sẻ mật khẩu thật.
2. Tại Terminal PowerShell của project, chạy `./scripts/Initialize-Database.ps1`.
   Script áp dụng migration, sau đó thêm dữ liệu mẫu. SQL login cần có quyền tạo
   database nếu SportMatchDb chưa tồn tại. Không cấp sysadmin cho app vận hành thật.
3. Chạy profile **http** trong Visual Studio hoặc `dotnet run --launch-profile http`.
4. Mở http://localhost:5006/health và /health/database. Health API chạy không có nghĩa
   SQL đã sẵn sàng; database phải báo ready. Định nghĩa API ở /openapi/v1.json.
5. Chạy `./scripts/Test-BookingApi.ps1` để kiểm tra SQL thật, tranh chấp đặt giờ,
   gửi lại yêu cầu và phân quyền. Script tạo một lịch kiểm thử trong 29 ngày tới.

Các tài khoản seed, mật khẩu Demo1234:
- demo@nvh.vn hoặc 0901234567: khách hàng.
- minhphat@nvh.demo hoặc 0909000014: khách hàng thứ hai.
- owner@nvh.demo: chủ sân cơ sở demo.
- other-owner@nvh.demo: kiểm thử chủ sân không có quyền trên cơ sở này.

Dữ liệu demo và đơn giá 120.000 VND/giờ không phải thông tin nhận tiền thật.
Seed chỉ thêm dữ liệu thiếu, không đặt lại mật khẩu hoặc xóa lịch đã tạo.

## Hợp đồng API

POST /api/auth/login: identifier, password -> accessToken, expiresIn.
GET /api/auth/me: danh tính đã xác thực.
GET /api/venues: danh mục cơ sở online.
GET /api/venues/{venueId}/availability?date=2026-11-20: sân con, giá và giờ khả dụng.
GET /api/bookings: tối đa 100 lịch gần nhất theo phạm vi tài khoản.
GET /api/bookings/{id}: một lịch thuộc khách hoặc cơ sở của chủ sân.
POST /api/bookings: requestId UUID, courtId, date yyyy-MM-dd, startHour, hours,
contactName, contactPhone, expectedHourlyPrice, expectedHourlyRates (mảng giá từng giờ).
Với khung giá thay đổi trong cùng đơn phải gửi đủ expectedHourlyRates. RequestId phải giữ nguyên khi thử
lại cùng đơn. API tự tính tổng, không nhận total hoặc customerId từ client.
POST /api/bookings/{id}/onsite-payment: revision lấy từ lần đọc gần nhất.
POST /api/bookings/{id}/cancellation: requestId, revision, reason, expectedRefundAmount.
POST /api/bookings/{id}/cancellation/review: requestId, revision, approve, note.
POST /api/bookings/{id}/refund: requestId, revision, method cash/transfer, reference.
PUT /api/owner/venues/{id}/cancellation-policy: revision, thresholdHours, minimumHours,
earlyPercent, latePercent. Đơn giữ snapshot chính sách; client đặt mới có thể gửi
expectedCancellationPolicy để yêu cầu xác nhận lại khi chính sách đã đổi.

Yêu cầu hủy giữ chỗ; chủ sân duyệt mới xóa BookingSlots trong cùng giao dịch. Từ chối
giữ nguyên lịch. Tiền hoàn chốt khi máy chủ nhận yêu cầu, kiểm tra số dự kiến và chỉ có
nếu đơn đã thu. Ghi nhận hoàn là khai báo của chủ sân sau khi thực trả, không gọi ngân hàng.
Mỗi thao tác dùng requestId và rowversion để chặn xử lý lặp; lưu người xử lý/thời gian.

GET /api/owner/venues: danh sách cơ sở của chủ sân, gồm sân con, bảng giá và giờ khóa.
POST /api/owner/venues: name, address, sport, phone, openHour, closeHour, active, requestId UUID.
PUT /api/owner/venues/{id}: các trường hồ sơ trên và revision.
POST /api/owner/venues/{id}/courts: name, pricePerHour, active.
PUT /api/owner/venues/{id}/courts/{courtId}: các trường sân con và revision.
PUT /api/owner/venues/{id}/courts/{courtId}/prices: revision sân con, bands[].
Mỗi band gồm weekday ISO 1–7, fromHour, toHour, fromDate, toDate, price.
POST /api/owner/venues/{id}/blocks: requestId UUID, courtId, date, startHour, hours, reason.
DELETE /api/owner/venues/{id}/blocks/{blockId}?revision=...: phiên bản URL-encoded từ lần đọc.

Các endpoint owner yêu cầu role owner và kiểm tra chủ sở hữu trong SQL Server.
Tạm ngừng cơ sở/sân con thay cho xóa cứng; không xóa lịch cũ. Bảng giá áp dụng trực tiếp
cho đơn mới, chưa có luồng admin duyệt bảng giá API. Đơn đã đặt giữ nguyên giá chốt.
Mọi thao tác cấu hình, giá, khóa giờ và tạo đơn dùng cùng sp_getapplock trong transaction
theo cơ sở; khóa giờ không thể thắng đồng thời với đơn đặt chiếm cùng giờ.

Ngày/giờ chọn theo Việt Nam UTC+7; CreatedAt và PaidAt là DateTimeOffset UTC.
Mỗi đơn chiếm 1–4 giờ nguyên. Khóa chính BookingSlots(courtId,date,hour) đảm bảo
không đặt chồng; SaveChanges ghi đơn và mọi ô giờ trong cùng transaction.
Bearer token có thời hạn 2 giờ. API không cung cấp refresh/logout server ở đợt này;
Flutter sẽ xóa token khi đăng xuất, yêu cầu đăng nhập khi hết hạn. Trạng thái active
và vai trò được kiểm tra lại từ database mỗi request đã đăng nhập.

## Mạng và giới hạn

Profile **lan-demo** mở cổng 5006 trên mạng nội bộ, chỉ dùng với dữ liệu demo.
Chạy `dotnet run --launch-profile lan-demo` khi muốn test điện thoại thật.
Máy ảo Android dùng http://10.0.2.2:5006; điện thoại dùng IP Wi-Fi của PC.
Chỉ mở cổng API cần thiết ở mạng riêng. Không công khai cổng SQL Server hoặc profile
HTTP này trên Internet. Profile https vẫn giữ chuyển hướng HTTPS.

HTTP dev không bảo vệ token khỏi nghe lén trên Wi-Fi. Dùng HTTPS với chứng chỉ được
thiết bị tin cậy nếu ra ngoài mạng thử nghiệm. Chưa cần CORS cho Flutter Android.

appsettings.json bị bỏ qua bởi .gitignore vì người dùng chọn chứa mật khẩu local.
Ignore không xóa file đã từng commit: nếu đã push mật khẩu phải thay mật khẩu và
xử lý lịch sử Git. Không chép một snapshot JSON của khách lên thay cả database.

## Flutter hiện tại

Đã dùng API ở các màn hình chính: đăng nhập, danh mục sân, chọn lịch, xác nhận đặt,
lịch của khách, lịch/danh sách đơn chủ sân, quản lý cơ sở, sân con, bảng giá, khóa/mở giờ.
Không còn mục thử đặt sân trực tuyến riêng. Debug Android mặc định dùng 10.0.2.2:5006;
điện thoại thật truyền API_BASE_URL bằng IPv4 của PC. Hướng dẫn thao tác ở
`D:\PTUDDD\test_do_an\ONLINE_BOOKING.md`.

Dữ liệu API không ghi đè snapshot demo, không tự nhập cơ sở cục bộ/OSM hoặc trộn ID NVH.
Avatar và ảnh cơ sở đã lưu qua API. Giấy tờ cơ sở được tải lên riêng tư; quy trình
gửi/phê duyệt admin, giải đấu, social, chat và thông báo còn ở luồng cục bộ.
Nhân viên, ca cơ bản, điểm danh khách và báo cáo thu chi đã nối API ở bước 4.

## Kiểm tra tại thời điểm triển khai

Build .NET đã đạt với 0 lỗi và 0 cảnh báo. Migrations InitialOnlineBooking,
VenueManagement và LegacyVenueBackfill đã áp dụng vào SportMatchDb; model khớp migrations.
Migration BookingCancellation bổ sung snapshot chính sách, trạng thái hủy/hoàn, audit
và các ràng buộc dữ liệu; giữ nguyên các đơn cũ với chính sách mặc định.
`scripts/Test-VenueManagement.ps1` đạt 25 kiểm tra trên SQL thật, gồm phân quyền, giá,
phiên bản cũ, tổng nhiều giờ, bảo toàn giá đơn cũ và tranh chấp khóa giờ/đặt sân.
Test dùng cơ sở riêng rồi tạm ngừng; giữ đơn kiểm thử để bảo toàn dữ liệu.

`scripts/Test-CancellationApi.ps1` đạt 38 kiểm tra SQL thật cho hủy/hoàn tiền, bao gồm
hoàn đồng thời chỉ ghi nhận một lần, mức 0%, thời hạn, giữ/trả chỗ và số dự kiến thay đổi.
Hướng dẫn giao diện: `D:\PTUDDD\test_do_an\CANCELLATION_API.md`.

Các bảng: Users, Venues, Courts, Bookings, BookingSlots, PriceBands, CourtBlocks,
StaffProfiles, StaffVenues, StaffShifts, __EFMigrationsHistory. schema.sql đã được sinh lại dạng idempotent.
schema.sql được xuất từ migration cho SQL Server, không chứa mật khẩu. Tạo database
bằng migration trước; nếu kiểm tra script trong SSMS phải chọn đúng SportMatchDb,
không chạy vào master. Không cần chạy lại script sau khi migration đã áp dụng.

NuGet.Config giữ cache package trong .tmp trên ổ D vì ổ C đang gần đầy. Không commit
thư mục cache hoặc bin/obj. Đổi profile Docker sang http/https trong Visual Studio
để chạy trực tiếp, không cần cài Docker cho luồng này.

## Bước 4: Nhân viên và báo cáo thu chi

Migration StaffPermissionsAndRevenue đã áp dụng, giữ dữ liệu cũ. DemoSeeder chỉ thêm
nhân viên còn thiếu, không đổi mật khẩu hiện có: 0909000001 (Trần Minh Hoàng, đủ 5 quyền),
0909000002 (Lê Thanh Tùng, xem lịch), 0909000003 (Nguyễn Thảo Vy, lịch/điểm danh),
mật khẩu khởi tạo Demo1234. Phạm vi là cong-thuong-api thuộc owner@nvh.demo.

- GET/POST api/owner/employees, PUT api/owner/employees/{id}: chủ sân quản lý hồ sơ,
  ngừng hoạt động, mật khẩu, quyền schedule/attendance/onsite/refund/reports và cơ sở của mình.
- GET/POST api/staff/shifts, DELETE api/staff/shifts/{id}?revision=...: xem, phân/hủy ca cơ bản.
  Nhân viên chỉ đọc ca riêng trong cơ sở được giao; chỉ chủ sân phân/hủy, không trùng giờ.
- POST api/bookings/{id}/attendance: checked_in/completed/absent; kiểm tra giờ và trạng thái tiền.
- onsite-payment/refund cho owner hoặc employee có đúng quyền và cơ sở; duyệt hủy vẫn owner-only.
- GET api/reports/revenue?from=yyyy-MM-dd&to=yyyy-MM-dd[&venue=id]: báo cáo tối đa 93 ngày,
  receipt/refund theo thời điểm thực ghi nhận (UTC+7), tổng thu/hoàn/ròng, chờ hoàn mọi thời điểm,
  audit người xử lý, CSV chống công thức đầu ô. Hơn 5.000 đơn yêu cầu thu hẹp kỳ báo cáo.
- Quyền nhân viên kiểm tra DB mỗi thao tác, không tin quyền gửi từ client. Đổi mật khẩu/
  ngừng hoạt động tăng SecurityVersion; token cũ không dùng được kể cả sau khi bật lại.
  Khóa transaction theo employee rồi venue để tuần tự việc thu hồi quyền với thao tác ghi tiền.
- scripts/Test-StaffApi.ps1: kiểm thử SQL/API; -AttendanceFixture dùng sqlcmd Windows auth
  cho đơn fixture riêng, không sửa đơn thật. Giữ cơ sở và tài khoản kiểm thử inactive sau chạy.

Hướng dẫn thử UI đầy đủ trong D:\PTUDDD\test_do_an\ONLINE_BOOKING.md. Chưa có chuyển tiền/
đối soát ngân hàng tự động, đồng bộ admin toàn bộ, xin đổi ca hoặc chấm công vào/ra ca API.

## Tài khoản: đăng ký, hồ sơ, mật khẩu và mã khôi phục

Migration AccountLifecycle đã áp dụng; Users giữ nguyên GUID và liên kết lịch đặt.
Email từ Identifier của tài khoản cũ được backfill; RegisteredAt cũ có thể trống.
API bổ sung POST auth/register, PUT auth/profile, POST auth/change-password,
POST auth/recovery-code, POST auth/reset-password, đều dưới /api.

Đăng ký chỉ tạo customer, kiểm tra trùng email/phone/identifier, mật khẩu gồm chữ và số,
đồng ý điều khoản, requestId gửi lại an toàn. Hồ sơ cập nhật bằng rowversion. Tên đăng nhập
gốc giữ nguyên; phone/email liên hệ chưa được xác minh bằng SMS/email. Không công bố là đã xác minh.

Mã khôi phục sinh ngẫu nhiên 160 bit ở client, máy chủ chỉ lưu SHA-256. Mã mới thay mã cũ;
khôi phục tiêu thụ mã và thay bằng mã mới trong cùng giao dịch. Request reset đã hoàn tất
có thể gửi lại đúng nội dung mà không đổi mật khẩu lần thứ hai. 5 mã sai hợp lệ về định dạng
khóa khôi phục 15 phút; giới hạn thêm 10 yêu cầu/phút theo tài khoản/IP và endpoint.
Đổi/khôi phục mật khẩu tăng SecurityVersion, chặn mọi token cũ. Không reset mật khẩu demo cũ.

scripts/Test-AccountApi.ps1 -SqlFixture: 36 kiểm tra vòng đời tài khoản trên SQL/API.
scripts/Test-AccountRaces.ps1: 8 kiểm tra đăng ký/khôi phục đồng thời và chuẩn hóa mã.
Cả hai đạt; fixture riêng được giữ inactive, không sửa tài khoản demo đang dùng.
Hồi quy scripts/Test-StaffApi.ps1 -AttendanceFixture: 49 kiểm tra đạt.
Hướng dẫn Flutter: D:\PTUDDD\test_do_an\ACCOUNT_API.md.

Firebase, gửi mã qua email và xác minh liên hệ bằng dịch vụ bên ngoài được để sau.
Nếu mất cả mật khẩu và mã riêng thì hiện chưa có khôi phục tự động cho khách hàng.

## Bước 2: Ảnh và tệp (25/11/2026)

Migration MediaFiles đã áp dụng. Nội dung lưu mặc định App_Data/uploads ngoài web root,
SQL giữ MediaFiles, Users.AvatarFileId, Venues.CoverFileId. Thư mục upload đã bỏ qua Git.
Đổi vị trí bằng Media:Root (đường dẫn tuyệt đối); sao lưu cả database và uploads.
Không cần Firebase hoặc thay cơ chế đăng nhập. IMediaStore tách lớp lưu trữ khỏi controller.

GET/POST /api/media/avatar cho tài khoản đang đăng nhập. GET /api/media/{id} trả nội dung
với quyền công khai hoặc sở hữu. GET /api/owner/venues/{id}/media liệt kê ảnh và giấy tờ;
POST .../media/photo hoặc .../media/document tải một tệp multipart với requestId/revision;
POST .../media/{fileId}/cover chọn ảnh bìa; DELETE /api/media/{id} cần revision/targetRevision.
Avatar/JPG/PNG tối đa 5 MB; PDF giấy tờ tối đa 10 MB; mỗi cơ sở 10 ảnh và 5 giấy tờ.
Kiểm tra nội dung định dạng, kích thước ảnh, chủ sở hữu, phiên bản và gửi lại cùng yêu cầu.

Ở bước 2 ban đầu, chỉ chủ sân sở hữu đọc giấy tờ. Bước 3 bên dưới đã nối admin xác thực
từ SQL; admin chỉ đọc tệp đã gửi để xét hồ sơ, không tin role do client khai báo. Nhân viên được giao ca cũng không có quyền đọc giấy tờ riêng tư.
Ảnh sân chỉ tải công khai khi cơ sở đang mở; giấy tờ không nằm trong danh mục public.

34 kiểm tra scripts/Test-MediaApi.ps1 trên SQL/API đạt. 68 kiểm thử Flutter mới/hồi quy đạt,
12 kiểm thử media chạy lại đạt; kiểm tra tĩnh phần vừa sửa sạch. Hướng dẫn thao tác, sao lưu
và giới hạn kiểm chứng native: D:\PTUDDD\test_do_an\MEDIA_API.md.

## Bước 3: Hồ sơ cơ sở và admin (25/11/2026)

Migration VenueReview đã áp dụng, schema.sql đã xuất lại. Seed thêm admin@nvh.demo
(Demo1234 ban đầu) nếu chưa có; không đổi mật khẩu tài khoản đã tồn tại.
Users.Role hỗ trợ admin; đăng ký công khai vẫn chỉ tạo customer.

VenueSubmissions giữ bản chụp, kết quả, nhận xét và người/thời điểm duyệt.
SubmissionFiles giữ bằng chứng theo từng lần gửi. AdminActions ghi khóa/mở khóa.
Venue có HasPublished, DraftJson, ReviewState, ReviewNote, AdminSuspended.
Cơ sở SQL cũ giữ công bố; cơ sở tạo mới bắt đầu draft, không nhận đặt trước khi duyệt.
Bản sửa của cơ sở đã duyệt không thay thế thông tin public cho đến khi duyệt lại.
Khóa do admin độc lập với trạng thái mở cửa của owner; không hủy đơn/hoàn tiền tự động.

GET owner/venues/{id}/submissions; POST owner/venues/{id}/submission;
POST owner/venues/{id}/submission/{submissionId}/withdraw (đều có tiền tố /api).
GET admin/submissions?state=pending&page=1; GET admin/submissions/{id};
POST admin/submissions/{id}/decision với requestId, revision, venueRevision,
decision=approved|supplement|rejected, reason, password.
GET admin/venues, admin/users?role=owner&page=1;
POST admin/venues/{id}/status hoặc admin/users/{id}/status với requestId, revision,
active, reason, password. Danh sách admin chia 20 mục/trang. Không khóa admin tại đây.

Tệp đã gắn hồ sơ không xóa vật lý sau khi gỡ khỏi thư viện; admin và chủ sở hữu được
xem lại qua lịch sử. Admin không đọc được giấy tờ chưa gửi. Backup SQL cùng uploads.
SQL application lock + rowversion bảo vệ xét duyệt/khóa. Phiên bị khóa không dùng lại được.
Không có JWT/role do client tự cấp hoặc bỏ qua xác thực để dùng admin cục bộ khi lỗi mạng.

Đạt 43 kiểm tra SQL/API mới; hồi quy quản lý sân 25, hủy/hoàn 38, nhân viên 49, media 34:
tổng 189 kiểm tra; bổ sung 3 kiểm tra Test-AdminProfileApi.ps1, thành 192 kiểm tra SQL/API đạt. Approve-TestVenue.ps1 chuẩn bị fixture qua quy trình duyệt thật.
Hướng dẫn UI và giới hạn: D:\PTUDDD\test_do_an\VENUE_REVIEW_API.md.
Các module admin nội dung/OSM claim, social, cộng đồng và giải đấu chưa chuyển hết.

## Bước 4 mới: Xin đổi ca và chấm công (25/11/2026)

Migration StaffShiftWork đã áp dụng. StaffShifts thêm CheckedInAt, CheckedOutAt,
CheckInRequestId, CheckOutRequestId; bảng ShiftChanges giữ lịch sử đề xuất/xử lý.
Quy trình employee gửi/rút, owner xét: pending → approved/rejected/withdrawn.
Chỉ điều chỉnh thời gian ca của mình tại cùng cơ sở; không giả danh chấm công hoặc đổi nhân viên.
Ca gốc giữ nguyên trong lúc chờ; duyệt kiểm tra lại quyền, rowversion, giờ mở cửa và trùng ca.
Khóa nhân viên dùng chung với phân ca/phân quyền; unique pending theo ca trong SQL.
Hủy ca/vào ca đóng đề xuất chờ liên quan; không hủy hoặc đổi giờ ca đã vào.

GET /api/staff/shift-changes?state=pending&page=1 (20 mục/trang).
POST /api/staff/shifts/{id}/change: requestId, revision, start, hours, reason.
POST /api/staff/shift-changes/{id}/decision: requestId, revision, approve, note (owner).
POST /api/staff/shift-changes/{id}/withdraw: requestId, revision (employee sở hữu).
POST /api/staff/shifts/{id}/clock/in hoặc /out: requestId, revision (employee sở hữu).
GET /api/staff/shifts?from=yyyy-MM-dd&to=yyyy-MM-dd trả thêm timestamps, state,
canClockIn/canClockOut, lateMinutes. Timestamp luôn lấy từ server, bỏ qua giờ do client gửi.
Vào ca từ 15 phút trước lúc bắt đầu đến trước kết thúc; ra ca sau giờ kết thúc.
Không dùng quyền attendance của điểm danh khách để thay thế quyền chấm công nhân viên.

Đạt 45 SQL/API checks trong Test-ShiftWorkApi.ps1 -ClockFixture;
49 SQL hồi quy trong Test-StaffApi.ps1 -AttendanceFixture. Chỉ đưa dữ liệu fixture riêng
vào ranh giới thời gian bằng SQL; không có endpoint đổi giờ để vượt kiểm tra trong app.
Fixture cuối được vô hiệu hóa; giữ lịch sử. Schema.sql đã xuất lại sau migration.
Hướng dẫn: D:\PTUDDD\test_do_an\STAFF_SHIFT_WORK_API.md.
Chưa GPS/xác minh vị trí, tính lương, hoán đổi hai nhân viên hoặc đồng bộ hai thiết bị thật.
Firebase để sau. Bước tiếp theo trong lộ trình mới là vé social API.

## Bước 5: Social API (25/11/2026)

Migration SocialTickets đã áp dụng; schema.sql đã xuất lại. Bảng mới SocialEvents,
SocialCourts, SocialOrders, SocialProofs, SocialActions. CourtBlocks dùng chung bảo vệ lịch sân;
không xóa trực tiếp block của sự kiện. Sức chứa 2–500, mỗi đơn 1–2 vé; 2 vé giảm 10%.
Giữ chỗ tối đa 15 phút, không vượt giờ kết thúc. SocialExpiryWorker chạy mỗi 30 giây,
khởi động lại API xử lý deadline đã lưu. Giao dịch mua/đọc đơn cũng xử lý hạn dưới khóa.
Tải ảnh riêng không coi là đã gửi; complete mới thành pending, không tự coi là đã trả tiền.
Đã gửi pending giữ vé để đối chiếu; bị từ chối mở lại hạn bổ sung tối đa 15 phút.

GET /api/social/events?venue=...&from=yyyy-MM-dd&to=yyyy-MM-dd, GET /events/{id};
owner POST /events, PUT /events/{id}, POST /events/{id}/cancel; GET /manage/events.
GET/POST /api/social/orders; GET /orders/{id}; GET /orders?state=all|pending|attended|expired|cancelled&page=1.
POST /orders/{id}/proof (multipart requestId/revision/file JPG/PNG <=400000 bytes),
/submit-proof, /payment-review, /cancellation, /cancellation-review, /refund, /check-in.
GET /api/social/proofs/{id} luôn kiểm quyền; không có URL file công khai. Ảnh lưu IMediaStore,
giữ chứng từ đã thay làm lịch sử. Không xóa file sau commit chưa rõ kết quả; retry chỉ phục hồi
tệp cùng nội dung, không ghi đè tệp khác hoặc dùng ID đã thuộc MediaFiles.

Customer chỉ mua/đọc/gửi chứng từ/hủy đơn mình; owner xử lý cơ sở mình. Employee cần scope
schedule để đọc, onsite xét chứng từ, attendance đối chiếu QR, refund ghi tiền đã hoàn,
reports xem báo cáo. Chỉ owner tạo/sửa/hủy sự kiện và duyệt yêu cầu hủy. Không tự hoàn ngân hàng.
Đơn giữ snapshots và rowversion; SocialActions lưu requestId/hash/người/thời điểm thao tác.
QR chỉ sau xác nhận tiền; check-in từ 15 phút trước đến trước lúc kết thúc, chặn dùng lại.
Yêu cầu hủy >=24 giờ, chưa check-in; chỉ duyệt mới trả chỗ, ghi hoàn riêng sau trả tiền thực tế.
Hủy sự kiện tương lai chưa ai check-in trả court blocks và queue refunds. Tiền được đối chiếu
muộn cho đơn đã hủy chỉ tạo khoản cần hoàn, không hồi sinh vé.

RevenueController bao gồm social theo thời điểm xác nhận tiền/ghi hoàn, nguồn social tách
booking trong JSON/CSV; không tính pending proof là tiền đã nhận. 68 social checks + 3
validation boundaries + 25 venue + 38 cancellation + 49 staff/revenue = 183 SQL/API checks đạt.
53 Flutter tests đạt, analyze sạch, build .NET và APK debug x64 thành công.
scripts/Seed-SocialDemo.ps1 thêm hai buổi mẫu 26–27/11 ở khung giờ trống sân chính;
không reset dữ liệu cũ. scripts/Test-SocialApi.ps1 -TimeFixture chỉ chỉnh thời gian fixture riêng.
Hướng dẫn: D:\PTUDDD\test_do_an\SOCIAL_API.md. Chưa ngân hàng/webhook, camera QR,
admin review social, Firebase hoặc nghiệm thu đồng thời hai thiết bị thật.


## Bước 6 — Giải đấu qua API

Đăng ký đội, chứng từ thanh toán, mã tham gia, hủy/hoàn, lịch trận và kết quả
đã được nối vào ASP.NET Core + SQL Server. Dùng lối vào giải đấu hiện có.
Xem `TOURNAMENT_API.md` để chạy và kiểm thử theo vai trò. Luồng thanh toán demo
cục bộ trước đây chỉ còn dùng trong chế độ không kết nối API; không dùng nó
để xác nhận giao dịch trên máy chủ. Thanh toán/hoàn tiền qua API vẫn được
đối chiếu thủ công. Firebase và kiểm thử đồng thời hai thiết bị được để sau.


## Bước 7 — Đánh giá, cộng đồng và hỗ trợ qua API

Đánh giá từ lịch đặt đã hoàn thành, điểm sân, diễn đàn/hội nhóm và yêu cầu hỗ trợ
đã dùng API/SQL Server trong chế độ API. Admin kiểm duyệt nội dung, xét nhóm và
trả lời hỗ trợ; dữ liệu hỗ trợ được cách ly với tài khoản khác. Xem
[ENGAGEMENT_API.md](ENGAGEMENT_API.md) để thử theo vai trò và hiểu phạm vi còn lại.
Hỗ trợ không tự tạo hoàn tiền hoặc thay đổi lịch đặt. Chat, yêu thích, thông báo
thuộc bước 8; Firebase để gần cuối lộ trình.


## Bước 9 — Báo cáo tổng hợp và cập nhật trực tiếp

Admin đọc báo cáo SQL ở Tổng quan/Báo cáo; chủ sân và nhân viên có quyền báo cáo
xem thêm thống kê hoạt động theo ba nguồn ở Báo cáo thu chi. Thời điểm thu/hoàn
được tách khỏi ngày sử dụng; khoản chờ hoàn không tự trừ vào thu ròng.
SignalR tải lại dữ liệu liên quan khi có thay đổi, có kiểm tra quyền, phục hồi
kết nối và cơ chế đọc dự phòng. Xem [REPORTS_REALTIME_API.md](REPORTS_REALTIME_API.md)
để chạy, thử theo vai trò và đọc kết quả kiểm thử. Firebase đã được cấu hình và thử nhận thật ở bước 10; xem FIREBASE_PUSH.md.


## Bước 10 — Firebase thông báo đẩy

Đã thêm tích hợp FCM Android, đăng ký/thu hồi thiết bị, opt-in theo tài khoản,
hàng đợi SQL, gửi thử của chính tài khoản và mở chi tiết qua API có kiểm tra quyền.
Giữ cơ chế đăng nhập và dữ liệu nghiệp vụ ở API/SQL Server. Đã cấu hình và nhận FCM
thật trên máy ảo foreground, hiển thị thông báo Android, đọc chi tiết riêng tư và lưu
trạng thái đã đọc. Còn thử nền/cold start và hai thiết bị thật. Xem
[FIREBASE_PUSH.md](FIREBASE_PUSH.md) để đọc hướng dẫn và bằng chứng kiểm thử.


## Firebase Authentication — bước 1–4

Đã bổ sung Google vào giao diện đăng nhập/đăng ký hiện có, form thông tin liên hệ
cho khách hàng mới, bảng liên kết Firebase UID–SQL và API xác minh ID token bằng
Firebase Admin trước khi cấp phiên SportMatch. Không tự gộp tài khoản trùng email;
đăng nhập cũ của bốn vai trò tiếp tục dùng API/SQL. Email/Password qua Firebase và
liên kết tài khoản cũ là các bước tiếp theo. Người dùng chọn tự thử Google thật sau.
Xem [FIREBASE_AUTH.md](FIREBASE_AUTH.md) để chạy, kiểm thử và đọc phạm vi đã hoàn thành.
