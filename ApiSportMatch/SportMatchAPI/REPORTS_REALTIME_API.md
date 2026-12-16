# Báo cáo tổng hợp và SignalR — bước 9

Cập nhật ngày 26/11/2026, dựa trên mã SportMatch hiện tại.
Flutter: `D:\PTUDDD\test_do_an`.
API: `D:\PTUDDD\apiSportMatch\SportMatchAPI`.

## Phần đã tích hợp

Admin mở **Tổng quan** hoặc **Báo cáo** bằng các lối vào hiện có để đọc thống kê
từ SQL Server. Có chọn hôm nay/7 ngày/30 ngày hoặc khoảng tùy chọn, lọc môn thể
thao của cơ sở, số đơn theo ba nguồn, thu–hoàn theo ngày và xuất PDF/CSV. Màn hình
API không lấy số liệu từ bản demo cục bộ khi server lỗi hoặc từ chối quyền.

Chủ sân và nhân viên có quyền **Xem báo cáo thu chi** tiếp tục dùng màn hình báo
cáo hiện có. Báo cáo bổ sung số đơn, số đơn hủy và số đơn đã điểm danh theo ngày
sử dụng cho đặt sân theo giờ, vé social và giải đấu. Sổ thu–hoàn và CSV chi tiết
vẫn có người ghi nhận, thời điểm và nguồn giao dịch, trong phạm vi cơ sở được phép.

SignalR nối vào các màn hình lịch đặt/lịch trống, cơ sở và duyệt hồ sơ, nhân viên/
ca làm, social, giải đấu, cộng đồng/hỗ trợ, chat, yêu thích, thông báo và báo cáo.
Tín hiệu chỉ cho biết nhóm dữ liệu đã đổi; Flutter đọc lại qua REST API có kiểm
tra quyền. Các form đang nhập được giữ nguyên, không tự ghi đè bản nháp.

## Cách tính số liệu

| Nội dung | Quy tắc |
|---|---|
| Đã thu | `PaidAt` trong kỳ; cộng `Total` một lần, kể cả đơn đã hủy sau khi thu |
| Đã hoàn | `RefundedAt` trong kỳ; cộng `RefundAmount` thực ghi nhận |
| Thu ròng | Đã thu trừ đã hoàn; không tự trừ khoản đang chờ hoàn |
| Chờ hoàn | Đơn đã thu, đã duyệt hủy, số hoàn dương nhưng chưa ghi nhận hoàn; mọi thời điểm |
| Số đơn/đã hủy/điểm danh | Theo ngày sử dụng sân hoặc bắt đầu sự kiện; trạng thái hiện tại |
| Số vé social | Phân biệt số vé với số đơn; một đơn có thể có hai vé |
| Tài khoản | Tổng hiện tại toàn hệ thống, gồm cả tài khoản đã khóa; số đang hoạt động ghi riêng |
| Khách đăng ký mới | `RegisteredAt` trong kỳ; tài khoản thiếu ngày không tự gán ngày đăng ký |

Database demo có các tài khoản/nhân viên kiểm thử đã vô hiệu hóa; tổng tài khoản
vì vậy có thể lớn hơn số tài khoản đang hoạt động dùng để trình diễn.

Mốc ngày dùng giờ Việt Nam UTC+7, bắt đầu 00:00 ngày đầu đến trước 00:00 ngày sau
ngày cuối. Không lấy ngày sử dụng sân thay cho ngày ghi nhận thu tiền. Tổng tài
khoản/hàng chờ toàn hệ thống không đổi theo bộ lọc môn; số cơ sở, đơn và tiền áp
dụng phạm vi cơ sở/môn đang chọn. Không suy đoán địa bàn từ chuỗi địa chỉ chưa
chuẩn hóa và không tạo tỷ lệ tăng trưởng từ dữ liệu thiếu ngày.

`GET /api/reports/summary?from=yyyy-MM-dd&to=yyyy-MM-dd&venue=...&sport=...`
cho admin/chủ sân/nhân viên có quyền báo cáo. Chủ sân chỉ xem cơ sở của mình;
nhân viên chỉ xem cơ sở và quyền hiện được cấp. `system` chỉ có đối với admin.
Khoảng tối đa 93 ngày, từ năm 2000 đến hôm nay. Báo cáo tổng hợp đọc tối đa
20.000 bản ghi liên quan; vượt giới hạn trả lỗi để người dùng thu hẹp kỳ/phạm vi.
Không cắt bớt số liệu rồi hiển thị như tổng đầy đủ.

`GET /api/reports/revenue` giữ API thu–hoàn chi tiết cũ, giới hạn 93 ngày và
5.000 đơn liên quan, bổ sung trường `activity`. Các truy vấn báo cáo đọc trong
giao dịch SQL để giữ nhất quán. Khi database bận hoặc đọc lỗi, giao diện cho
tải lại; không tự xác nhận thanh toán, hoàn tiền hoặc đối soát ngân hàng.

## Cách SignalR hoạt động

1. API ghi thay đổi nghiệp vụ, lịch sử thông báo và hàng đợi `LiveChange` trong
   cùng giao dịch. Nếu giao dịch ngoài rollback, tín hiệu cũng rollback.
2. `LiveDispatcher` đọc hàng đã commit mỗi 500 ms và phát `Changed` qua hub
   `/hubs/updates`. Payload chỉ có `sequence` và `scope`, không có tên/số điện
   thoại, nội dung chat, mã đơn, chứng từ, token hay dữ liệu ngân hàng.
3. Tín hiệu riêng được gửi đến các kết nối của tài khoản liên quan; danh mục
   công khai dùng tín hiệu chung. Client không có hàm tự chọn tài khoản/nhóm
   của người khác để đăng ký nhận dữ liệu.
4. Flutter gom các tín hiệu gần nhau trong 150 ms, bỏ tín hiệu trùng/cũ và tải
   lại màn hình đang mở. Nếu đang tải thì xếp lại lần tải tiếp theo để không
   bỏ sót tín hiệu, kể cả số tin/thông báo chưa đọc trên trang chính.
5. Một phiên đăng nhập dùng một kết nối chung. Chuyển nền/đăng xuất/đổi phiên
   sẽ đóng kết nối; trở lại sẽ nối lại và tải bù bằng REST. Thử nối lại sau
   1, 2, 5, 10 rồi tối đa 30 giây. Server kiểm tra tài khoản/vai trò/phiên bảo
   mật đang còn hợp lệ; khóa tài khoản sẽ đóng cả kết nối đã mở.

Khi SignalR không kết nối được, cơ chế tải lại khoảng 8 giây vẫn hoạt động.
Khi đã kết nối, các màn hình có lượt đọc dự phòng khoảng 30–32 giây để phục hồi
lỗi tạm thời. Bộ đếm 1 giây của thời hạn thanh toán vẫn là bộ đếm thời gian.
Khách chưa đăng nhập dùng REST/tải lại dự phòng. Màn thử đặt sân trực tuyến cũ
độc lập vẫn giữ cách tải lại cũ; luồng chính dùng các màn hình đã tích hợp.

Đây là tín hiệu cập nhật trong lúc app hoạt động, không phải thông báo đẩy khi
đóng app. Lịch sử chat/thông báo vẫn nằm trong SQL. Hàng tín hiệu đã phát được
dọn dần sau 7 ngày. Phương án hiện tại dành cho một tiến trình API; chưa cấu hình
cụm nhiều máy chủ, Redis hoặc Azure SignalR.

## Chạy và thử trên giao diện

Migration `20261126133256_ReportsRealtimeStep9` đã được áp dụng trên database
hiện tại. `schema.sql` trong API đã có migration này và dòng `USE [SportMatchDb]`.
Máy khác có thể dùng `dotnet ef database update` hoặc chạy SQL idempotent đúng
database trước khi mở API.

Khởi động lại API trong Visual Studio. Flutter đã thêm `signalr_netcore 1.4.4`;
có thể chạy `flutter pub get`, sau đó `flutter run`. Máy ảo Android debug vẫn
dùng `http://10.0.2.2:5006`. SignalR tự dùng cùng máy/port của `API_BASE_URL`,
không cần mở thêm một port riêng. Điện thoại thật giữ cách chạy profile
`lan-demo` và `--dart-define=API_BASE_URL=http://IP_MAY_TINH:5006` như trước.

| Vai trò | Tài khoản demo | Cách thử |
|---|---|---|
| Admin | `admin@nvh.demo` | Tổng quan/Báo cáo, đổi kỳ, xuất PDF/CSV, nhận số liệu thay đổi |
| Chủ sân | `owner@nvh.demo` | Báo cáo thu chi, lịch đặt và các cơ sở thuộc quyền |
| Nhân viên đủ quyền | `0909000001` | Báo cáo trong phạm vi được cấp, lịch/điểm danh/thu tại sân |
| Nhân viên xem lịch | `0909000002` | Xác nhận không có quyền xem báo cáo/ghi nhận tiền |
| Khách hàng | `demo@nvh.vn`, `minhphat@nvh.demo` | Chat, yêu thích, lịch đặt và thông báo theo tài khoản |

Mật khẩu ban đầu `Demo1234`; nếu đã đổi, dùng mật khẩu mới.

Thử hai phiên cùng một tài khoản: mở danh sách yêu thích, đổi trạng thái ở
phiên còn lại và quan sát cập nhật. Với hai vai trò: khách đặt sân, chủ sân
đang mở lịch quản lý sẽ nhận tín hiệu để tải đơn mới. Thu tiền tại sân rồi xem
báo cáo chủ sân/admin; duyệt hủy chỉ tăng khoản chờ hoàn, ghi nhận hoàn mới giảm
thu ròng. Thử ngắt mạng, mở lại app, đăng xuất/đăng nhập và khóa tài khoản.

Kiểm thử hai điện thoại vật lý hoặc máy ảo cùng điện thoại vẫn do người dùng
thực hiện sau. Kiểm thử tự động hiện dùng các kết nối độc lập trên cùng máy.

## Mã và kiểm thử

- API: `Controllers/SystemReportsController.cs`, `Controllers/RevenueController.cs`,
  `Data/Realtime.cs`, `Data/RealtimeSqlTests.cs`, phần tích hợp tại `Program.cs`
  và `Data/SportMatchDbContext.cs`.
- Flutter: `lib/online/realtime_api.dart`, `realtime_sync.dart`,
  `system_report_view.dart`, `revenue_view.dart` và các binding của màn hình cũ.
- `scripts/Test-ReportsRealtime.ps1`: 29 kiểm tra HTTP/WebSocket thật, gồm
  ba nguồn tiền, ngày Việt Nam, quyền và việc khóa kết nối.
- `dotnet run --no-build --launch-profile http -- --test-realtime=true
  --Logging:LogLevel:Default=Warning`: 13 kiểm tra SQL, gồm commit/rollback,
  thay đổi cùng giá trị và kiểm tra phiên bảo mật.
- `test/realtime_report_test.dart`: kiểm thử vòng đời, nhận tín hiệu trùng,
  tải đang chạy, đổi phiên, quyền, chữ lớn và PDF có tiếng Việt.
- `test/realtime_live_test.dart`: bật bằng `--dart-define=LIVE_STEP9=true`,
  dùng hai kết nối Flutter thật với API/SQL tại port kiểm thử 5007. Nó đổi rồi
  khôi phục yêu thích của tài khoản demo.

Các fixture SQL chỉ dùng ID riêng và được dọn; tài khoản HTTP kiểm thử tạo mới
được vô hiệu hóa. Không đổi giờ hệ thống hoặc đặt lại mật khẩu demo. Sao lưu
database theo hướng dẫn cũ; không đưa `appsettings.json`, mật khẩu SQL hay
token lên GitHub.

Tham khảo giao thức và thư viện: [xác thực SignalR của Microsoft](https://learn.microsoft.com/en-us/aspnet/core/signalr/authn-and-authz?view=aspnetcore-10.0),
[signalr_netcore](https://pub.dev/packages/signalr_netcore).

Kết quả nghiệm thu mã cuối:

- 29 kiểm tra HTTP/WebSocket báo cáo/SignalR và 13 kiểm tra SQL đã qua.
- 49 kiểm tra nhân viên/thu chi, 45 kiểm tra cộng đồng/hỗ trợ và 24 kiểm tra
  vòng đời giải đấu đã qua: tổng cộng 160 kiểm tra API/SQL.
- 106 ca hồi quy Flutter đã qua. Bộ mới có 12 ca và 1 ca tích hợp dùng hai
  kết nối Flutter thật; 13 ca liên lạc cũ đã được chạy lại sau sửa bộ đếm.
  Tổng số ca Flutter khác nhau đã qua là 119.
- `flutter analyze --no-pub`: không lỗi/cảnh báo; .NET build không lỗi/cảnh báo.
  EF xác nhận mô hình không còn thay đổi thiếu migration.
- Ảnh kiểm tra 320 px/cỡ chữ gấp đôi nằm ở `build/previews/step9-report-*.png`.

APK debug x64 đã build thành công tại `build/app/outputs/flutter-apk/app-debug.apk`.
Bản này dành cho máy ảo x64. APK ARM/kiểm thử hai thiết bị vật lý để bước 11.

