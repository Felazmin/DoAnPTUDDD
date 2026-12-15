# SportMatch: đặt sân và quản lý cơ sở qua API

## Phạm vi đã đồng bộ

- Đăng ký/đăng nhập khách hàng, hồ sơ cá nhân, đổi/khôi phục mật khẩu qua API; xem `ACCOUNT_API.md`.
- Đăng nhập chủ sân/nhân viên và phân quyền cơ sở bằng các form hiện có.
- Chủ sân quản lý tên, địa chỉ, môn thể thao, điện thoại, giờ mở/đóng cửa và trạng thái nhận lịch của cơ sở.
- Thêm/sửa sân con, tên sân, giá mặc định và trạng thái mở đặt mới. Tạm đóng thay cho xóa cứng để bảo toàn lịch cũ.
- Bảng giá theo từng sân con, thứ trong tuần, khoảng giờ và ngày hiệu lực. Các dòng không được chồng thời gian; ngoài các khung giá dùng giá mặc định.
- Khóa/mở khóa giờ; không cho khóa đè lên đơn khách đã đặt. Khóa giờ và đặt sân dùng cùng khóa giao dịch tại SQL Server để không cùng thắng khi gửi đồng thời.
- Khách nhận danh sách cơ sở đang mở, đúng sân con, giờ hoạt động, giá theo từng giờ và giờ trống từ máy chủ. Chọn nhiều giờ có thể có các giá khác nhau.
- Đơn đã tạo giữ nguyên giá khi bảng giá thay đổi. Khi giá báo trên app đã cũ, API từ chối và yêu cầu tải lại trước khi đặt.
- Chủ sân xem lịch, danh sách đơn và ghi nhận thu tại sân; khách thấy trạng thái thu. Tự tải lại khoảng 8 giây khi màn hình hoạt động; chưa dùng SignalR.

Các nút cũ **Sân của tôi**, **Thêm sân**, **Chỉnh sửa sân**, **Bảng giá**, **Lịch sân** được nối sang API khi ứng dụng được cấu hình API. Không có mục thử “Đặt sân trực tuyến”.

## Chạy

1. Mở `D:\PTUDDD\apiSportMatch\SportMatchAPI` trong Visual Studio, chạy **lan-demo**. Giữ SQL Server hoạt động.
2. Tại `D:\PTUDDD\test_do_an`, chạy máy ảo Android chuẩn:

```sh
flutter run -d emulator-5554
```

Debug Android mặc định gọi `http://10.0.2.2:5006`. Khi chỉ có một thiết bị có thể dùng `flutter run`. Nếu ID khác, xem `flutter devices` rồi thay lại.

3. Điện thoại thật: lấy IPv4 Wi-Fi của máy tính bằng `ipconfig`, kiểm tra điện thoại mở được `http://IP_MAY_TINH:5006/health`, rồi:

```sh
flutter run -d ID_DIEN_THOAI --dart-define=API_BASE_URL=http://IP_MAY_TINH:5006
```

Không nhập IP `0.0.0.0` vào Flutter. Đổi dart-define phải dừng và chạy lại ứng dụng. HTTP chỉ dùng bản Android debug; triển khai cần HTTPS. Flutter web còn cần cấu hình CORS, chưa kiểm thử trong bước này.

## Tài khoản demo API

Mật khẩu `Demo1234`:

| Vai trò | Tài khoản |
| --- | --- |
| Khách | `0901234567` / `demo@nvh.vn` |
| Khách khác | `0909000014` / `minhphat@nvh.demo` |
| Chủ sân | `owner@nvh.demo` |

Chủ sân vào màn hình đăng nhập quản lý, chọn vai trò Chủ sân. Nhân viên và admin đã có xác thực API; tài khoản cục bộ cũ không tự chuyển thành tài khoản SQL.

## Thử bước 2 theo thứ tự

1. Chủ sân vào **Sân của tôi → Chỉnh sửa → Chỉnh sửa thông tin**, sửa hồ sơ và lưu. Khách nhận lại tên, địa chỉ và giờ mở cửa sau khi cập nhật danh sách.
2. Bấm **Thêm sân con**, nhập tên riêng trong cơ sở và giá từ 10.000 đến 1.000.000đ, bội số 1.000. Có thể tạm đóng một sân con; lịch đã đặt không bị xóa.
3. Vào **Bảng giá**, chọn cơ sở/sân con, thêm khung giá theo thứ, giờ và thời gian hiệu lực, bấm **Áp dụng bảng giá**. Giá trên bảng là giá cuối cùng của giờ đó. Sửa giá mặc định ở **Chỉnh sửa sân con**.
4. Vào **Lịch sân → Quản lý khóa giờ → Khóa khung giờ**, chọn sân con, ngày, giờ và lý do. Khách không thể đặt giờ đó. Bấm **Mở khóa**, xác nhận rồi khách có thể đặt lại nếu giờ còn ở tương lai.
5. Khách dùng nút **Đặt sân** hiện có; chọn ngày và sân con. Tổng tiền tính đúng từng giờ. Xác nhận đơn, chủ sân thấy trong lịch/danh sách đơn và có thể ghi nhận thu tại sân.
6. Thêm cơ sở mới bằng **Thêm sân**: hồ sơ mới mặc định tạm ngừng. Thêm ít nhất một sân con, sau đó bật **Nhận đặt mới** trong thông tin cơ sở để khách tìm và đặt được.

Không cho rút ngắn giờ hoạt động nếu cắt qua đơn, giờ khóa hoặc bảng giá đã có. Sửa đồng thời ở nhiều thiết bị được kiểm tra phiên bản; thao tác với dữ liệu cũ nhận thông báo tải lại. Lỗi mạng khi tạo cơ sở/khóa giờ giữ mã yêu cầu để thử lại. API luôn kiểm tra quyền sở hữu, không chỉ ẩn nút trên app.

## Database và kiểm tra kỹ thuật

Database `SportMatchDb` đã được nâng cấp bằng EF migrations; không cần chạy lại SQL khi dùng database hiện tại. Với máy khác, cấu hình connection string cục bộ rồi chạy `scripts/Initialize-Database.ps1` ở project API. File `schema.sql` là script idempotent có thể xem/chạy bằng SSMS trong đúng database; script không chứa mật khẩu.

Các bảng mới: `PriceBands`, `CourtBlocks`; mở rộng `Venues`, `Courts`, `Bookings`. Migration dữ liệu cũ bổ sung hồ sơ sân chính và danh sách giá đã chốt của đơn cũ. Giữ các đơn có sẵn.

- Flutter: `test/venue_management_test.dart`, `test/booking_integration_test.dart` và các bài hồi quy owner/booking/tariff.
- API đang chạy: `scripts/Test-VenueManagement.ps1` kiểm tra quyền, giá thay đổi, giá nhiều giờ, khóa/mở giờ và gửi đặt/khóa đồng thời. Script tạo cơ sở có tên “Kiểm thử quản lý API …”, để tạm ngừng sau khi xong nhằm giữ đơn kiểm thử làm bằng chứng.

## Phần còn lại

Không tự nhập cơ sở demo cục bộ hoặc toàn bộ địa điểm OSM vào database. Chủ sân cần tạo cơ sở API rõ ràng để tránh trùng và nhầm quyền sở hữu. OSM vẫn phục vụ khám phá/chỉ đường; địa điểm chưa được đưa lên máy chủ không tự nhận đặt trực tuyến.

Ảnh sân, giấy tờ và quy trình gửi/xét hồ sơ cơ sở đã nối API. Vé social đã nối API trong bước 5, giải đấu trong bước 6; chat và thông báo vẫn còn phần cục bộ. Các hồ sơ cục bộ được giữ. Bảng giá trực tuyến do chủ sân áp dụng trực tiếp, chưa có bước admin duyệt bảng giá API. Nhân viên, phân ca cơ bản, điểm danh khách và báo cáo thu chi đã nối API ở bước 4.

Bước 3 đã bổ sung API chính sách hủy, khách gửi yêu cầu, chủ sân duyệt/từ chối và ghi nhận hoàn tiền thủ công. Xem `CANCELLATION_API.md` để thử theo từng vai trò. Đơn mới chốt chính sách; duyệt hủy mới trả chỗ, còn hoàn tiền được xác nhận riêng sau khi đã trả cho khách.

Bước tiếp theo: thử máy ảo cùng điện thoại thật trước khi chốt bản demo cuối; chỉ tiếp tục chuyển các module còn lại sau khi xác nhận luồng chính.

## Bước 4 — Nhân viên, phân quyền và báo cáo thu chi (24/11/2026)

Đã nối vào các đường dẫn hiện có: **Chủ sân → Nhân viên**, **Chủ sân → Doanh thu**,
**Tài khoản → Không gian nhân viên**. Không dùng nhân viên trong snapshot demo để
xác nhận giao dịch API. Chủ sân vẫn quản lý hồ sơ nhân viên, quyền và ca trong cùng mục.

### Tài khoản API đã được thêm trên database hiện tại

Mật khẩu khởi tạo `Demo1234`; seed chỉ thêm tài khoản thiếu, không đặt lại mật khẩu đã đổi.

| Đăng nhập | Họ tên | Quyền ở cơ sở Công Thương API |
| --- | --- | --- |
| `owner@nvh.demo` | Nguyễn Văn Hùng | Quản lý cơ sở, nhân viên, phân ca, duyệt hủy, thu/hoàn và báo cáo |
| `0909000001` | Trần Minh Hoàng | Xem lịch, điểm danh khách, thu tại sân, ghi nhận hoàn đã duyệt, báo cáo |
| `0909000002` | Lê Thanh Tùng | Chỉ xem lịch và ca được giao |
| `0909000003` | Nguyễn Thảo Vy | Xem lịch và điểm danh khách |
| `demo@nvh.vn` / `0901234567` | Nguyễn Văn Hùng | Khách hàng đặt sân |
| `minhphat@nvh.demo` / `0909000014` | Lê Minh Phát | Khách hàng khác để thử tách dữ liệu |

Database mới chạy `scripts/Initialize-Database.ps1` trong project API. Database hiện
tại đã áp dụng migration `StaffPermissionsAndRevenue` và seed nhân viên.
Ca demo được tạo cho ba ngày sau thời điểm seed đầu tiên, không tự tạo lại mỗi ngày.
Nếu lịch tuần trống, chủ sân phân ca mới cho ngày muốn trình bày.

### Thử theo thứ tự

1. Chạy API bằng profile `lan-demo` khi thử điện thoại; máy ảo Android dùng mặc định
   `http://10.0.2.2:5006` trên bản debug. Điện thoại thật cần
   `flutter run --dart-define=API_BASE_URL=http://IP_WIFI_CUA_PC:5006`.
   Hai thiết bị cùng truy cập một API/database; IP chỉ là ví dụ, thay bằng IP thực của PC.
2. Đăng nhập chủ sân → **Nhân viên → Thêm nhân viên**. Nhập tên, số điện thoại Việt Nam
   chưa được dùng, chức vụ, mật khẩu 8–128 ký tự, chọn quyền và cơ sở thuộc chủ sân.
   Các quyền thao tác phụ thuộc quyền xem lịch. Ngừng hoạt động thay cho xóa tài khoản
   để giữ lịch sử người đã thu/hoàn tiền. Đổi mật khẩu hoặc ngừng hoạt động vô hiệu hóa
   phiên cũ; bật lại không khôi phục token cũ.
3. Trong thẻ nhân viên chọn **Phân ca**: giờ tròn, 1–12 giờ, trong giờ mở cửa, tương lai
   tối đa 90 ngày. API chặn trùng ca của cùng người kể cả khác cơ sở. Có thể hủy ca tương lai,
   giữ lịch sử. Muốn gỡ cơ sở khỏi nhân viên, hủy các ca tương lai ở cơ sở đó trước.
4. Khách đặt một lịch tại cơ sở API. Đăng xuất, vào **Không gian nhân viên** với
   `0909000001`: mở đơn → **Ghi nhận thu tại sân** → xác nhận thực sự đã nhận tiền.
   Nhân viên `0909000002` thấy lịch nhưng không có nút thu/điểm danh/báo cáo.
5. Điểm danh khách: đơn đã thu tiền, từ 30 phút trước giờ bắt đầu đến trước giờ kết thúc
   sẽ có **Xác nhận nhận sân**. Sau giờ kết thúc: đơn đã nhận sân có **Hoàn tất buổi chơi**;
   đơn chưa nhận sân có **Ghi nhận vắng mặt**. Đơn đang chờ hủy hoặc đã hủy không được điểm danh.
   Sau khi đã nhận sân, khách không được gửi yêu cầu hủy.
6. Khách gửi yêu cầu hủy một đơn khác đã trả tiền; chỉ chủ sân được duyệt/từ chối.
   Nhân viên có quyền hoàn tiền chỉ được **ghi nhận đã hoàn** sau khi chủ sân duyệt và
   thực tế đã trả tiền. Không có đối soát hay chuyển tiền tự động với ngân hàng.
7. Chủ sân → **Doanh thu** hoặc nhân viên có quyền → **Báo cáo thu chi**. Chọn ngày
   (tối đa 93 ngày) và cơ sở: đã thu, đã hoàn, thu ròng, tiền chờ hoàn; xem người ghi nhận
   và sao chép CSV. Ngày báo cáo dựa trên thời điểm thu/hoàn theo giờ Việt Nam, không phải
   ngày chơi. Tiền chờ hoàn là số hiện tại ở mọi thời điểm trong phạm vi cơ sở, chưa trừ
   khỏi thu ròng. Thẻ trang chủ hiển thị thu ròng hôm nay của toàn bộ cơ sở.
8. Khi nhân viên đang đăng nhập trên máy 2, chủ sân trên máy 1 bỏ quyền thu/báo cáo.
   Giao diện nhận lại quyền ở lần cập nhật kế tiếp (khoảng 8 giây khi màn hình đang mở);
   API chặn ngay yêu cầu mới bằng quyền đã thu hồi. Cơ sở ngoài phân công không được truy cập.

### Phạm vi và kiểm tra

- Thêm các bảng `StaffProfiles`, `StaffVenues`, `StaffShifts`; thêm phiên bảo mật cho Users,
  điểm danh cho Bookings. Không tạo bảng doanh thu trùng: báo cáo đọc các lần thu/hoàn đã ghi nhận.
- Nút hủy/thu/hoàn dùng phiên bản dữ liệu để chặn thiết bị cũ ghi đè; tạo nhân viên, phân ca
  và ghi hoàn hỗ trợ gửi lại cùng mã yêu cầu. Quyền được kiểm tra lại từ SQL Server.
- API: `scripts/Test-StaffApi.ps1` chạy với PowerShell 7; tùy chọn `-AttendanceFixture`
  cần Windows Authentication truy cập database local để đưa đơn kiểm thử riêng vào giờ hiện tại.
  Script chỉ tạo cơ sở/nhân viên có nhãn kiểm thử, rồi ngừng hoạt động sau chạy; giữ lịch sử giao dịch.
- Flutter: `test/staff_api_test.dart`; hồi quy booking, venue management, cancellation,
  employee shift calendar, staff login, employee access và owner views. Ảnh kiểm tra trong `build/previews/`.
- Lịch sân nhân viên hiện lấy tối đa 100 lịch theo ngày giảm dần. Ca làm mặc định tải từ
  31 ngày trước đến 90 ngày sau. Xin/duyệt đổi thời gian ca và chấm công vào/ra đã nối API trong lộ trình mới
  (STAFF_SHIFT_WORK_API.md). Thông báo và các phần admin nội dung còn tách biệt.
- Đã thử nhiều phiên bằng kiểm thử API, chưa thay thế buổi nghiệm thu trên hai thiết bị thật.

Kết quả xác nhận bước 4: build .NET không lỗi/cảnh báo; 49 kiểm tra nhân viên/báo cáo,
38 kiểm tra hủy/hoàn và 25 kiểm tra quản lý sân trên SQL/API đều đạt; 63 kiểm thử Flutter
mới và hồi quy đạt. Chưa nghiệm thu đồng thời trên hai thiết bị thật.

Đã tạo APK debug android-x64 thành công tại build/app/outputs/flutter-apk/app-debug.apk;
đây là bản cho máy ảo x64, chưa nghiệm thu bản ARM trên điện thoại. Phân tích tĩnh phần
mã và kiểm thử bước 4 không còn vấn đề. Ba kiểm tra ngày ngoài phạm vi cũng trả đúng HTTP 400.


## Cập nhật bước tài khoản

Đã nối đăng ký khách hàng, sửa hồ sơ, đổi mật khẩu và khôi phục bằng mã riêng vào API.
Hướng dẫn đầy đủ: [ACCOUNT_API.md](ACCOUNT_API.md). Tài khoản cũ cần tự tạo mã trong
Bảo mật tài khoản khi còn đăng nhập được. Không dùng mã OTP demo trong nhánh API.
Gửi mã qua email và lựa chọn Firebase được để sau theo yêu cầu người dùng.

## Bước 2 — Ảnh và giấy tờ qua API (25/11/2026)

Avatar, thư viện ảnh sân/ảnh bìa và giấy tờ riêng tư đã nối API. Xem hướng dẫn trong MEDIA_API.md.
Nội dung tệp lưu ngoài web root, SQL lưu metadata/quan hệ. Admin duyệt giấy tờ đã nối trong bước 3; xem VENUE_REVIEW_API.md.


## Hồ sơ cơ sở và quản trị — bước 3 của lộ trình sau tài khoản/media

Xem [VENUE_REVIEW_API.md](VENUE_REVIEW_API.md) để gửi/rút/xét hồ sơ, công bố bản sửa,
khóa tài khoản/cơ sở và kiểm tra quyền giấy tờ. Admin API: admin@nvh.demo / Demo1234 ban đầu.

## Bước 4 mới — Nhân sự nâng cao (25/11/2026)

Nhân viên xin đổi thời gian ca của mình, chủ sân duyệt/từ chối, giữ lịch sử;
chấm công vào/ra ca dùng giờ máy chủ. Kiểm tra lại trùng ca và quyền khi duyệt.
Xem [STAFF_SHIFT_WORK_API.md](STAFF_SHIFT_WORK_API.md) để thao tác trên các màn hình hiện có.
Lộ trình đầy đủ trong [API_ROADMAP.md](API_ROADMAP.md); bước tiếp theo là vé social.
Phần thử máy ảo cùng điện thoại thật được để người dùng test sau.

## Bước 5 mới — Vé social (25/11/2026)

Sự kiện, sức chứa, đơn vé, chứng từ, QR, hủy/hoàn và dòng thu/hoàn social đã dùng API/SQL.
Sự kiện giữ khung giờ CourtBlocks, không ghi đè lịch thuê. Hạn gửi chứng từ tối đa 15 phút
do worker và kiểm tra giao dịch trên máy chủ xử lý, không phụ thuộc mở app khách.
Xem [SOCIAL_API.md](SOCIAL_API.md), lộ trình [API_ROADMAP.md](API_ROADMAP.md).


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
