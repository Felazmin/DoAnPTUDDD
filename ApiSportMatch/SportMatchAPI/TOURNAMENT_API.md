# Giải đấu qua API — bước 6

Cập nhật 26/11/2026. Flutter: `D:\PTUDDD\test_do_an`.
API: `D:\PTUDDD\apiSportMatch\SportMatchAPI`. Giữ ASP.NET Core, SQL Server
và cơ chế đăng nhập API hiện có. Firebase chưa được thêm trong bước này.

## Phạm vi

Chuyển dữ liệu giải đấu, đăng ký đội, thanh toán bằng chứng từ, lịch trận và
kết quả từ lưu cục bộ sang máy chủ. Trong chế độ API, thao tác sử dụng các lối
vào giải đấu hiện có và không tạo bản đăng ký cục bộ thay cho đơn trên máy chủ.
Dữ liệu demo cũ trên thiết bị không tự trở thành đăng ký đã thanh toán trên SQL.

## Quy tắc nghiệp vụ

- Một đăng ký tương ứng một đội hai người; giá tính theo đội. Mỗi khách chỉ có
  một đăng ký còn hiệu lực trong cùng giải. Máy chủ tính tiền và số suất còn lại.
- Đăng ký mới chỉ được tạo trước giờ bắt đầu. Đơn chưa hoàn tất gửi chứng từ
  giữ suất tối đa 15 phút và không vượt qua giờ bắt đầu giải.
- Tải ảnh và gửi chứng từ là hai bước riêng. Đơn đã gửi chờ đối chiếu, chưa
  được coi là đã nhận tiền và không bị tự hủy theo hạn tải ảnh cũ.
- Mỗi trận dài 30 phút, nằm trong giờ giải, trên sân đã phân cho giải. Hai trận
  không được trùng sân hoặc có cùng đội trong khoảng thời gian giao nhau.
- Điểm trong khoảng 0–99, không hòa. Cả hai đội phải đã điểm danh và trận đã
  kết thúc mới chốt được điểm. Sửa điểm đã chốt thuộc Admin và phải có lý do.
- Yêu cầu hủy chỉ khi còn ít nhất 24 giờ và chưa điểm danh. Xét hủy và ghi nhận
  hoàn tiền là hai thao tác riêng; gửi yêu cầu chưa tự hoàn tiền.
- Những thay đổi dữ liệu dùng phiên bản bản ghi và mã thao tác để phát hiện
  dữ liệu cũ hoặc xử lý lại cùng yêu cầu khi kết nối không rõ kết quả.

Giao diện đang mở kiểm tra lại dữ liệu theo chu kỳ khoảng 8 giây và có kéo để
tải lại. Đây là đồng bộ qua API theo chu kỳ, chưa dùng SignalR. Việc trả suất
hết hạn thuộc máy chủ; đóng ứng dụng khách không làm dừng thời hạn giữ suất.

## Tài khoản thử

| Vai trò | Tài khoản demo | Mục đích |
|---|---|---|
| Khách | `demo@nvh.vn` | Đăng ký đội, gửi chứng từ, xem lịch và kết quả |
| Khách khác | `minhphat@nvh.demo` | Đăng ký đội thứ hai, kiểm tra cách ly dữ liệu |
| Chủ sân | `owner@nvh.demo` | Quản lý giải ở cơ sở của mình |
| Nhân viên | `0909000001` | Đối chiếu chứng từ, điểm danh theo quyền được giao |
| Admin | `admin@nvh.demo` | Sửa kết quả đã chốt, phải nhập lý do |

Mật khẩu demo ban đầu là `Demo1234`; nếu đã đổi thì dùng mật khẩu mới.

## Chạy ứng dụng

Chạy API trong Visual Studio. Máy ảo Android debug dùng `flutter run` với
địa chỉ mặc định `http://10.0.2.2:5006` của dự án. Điện thoại thật dùng profile
`lan-demo` và `flutter run --dart-define=API_BASE_URL=http://IP_MAY_TINH:5006`.
Kiểm thử đồng thời máy ảo và điện thoại thật để người dùng thực hiện sau.

Migration `20261125142528_TournamentRegistrations` đã có trong database hiện tại;
không cần tự chạy lại SQL cho database này. `schema.sql` của API đã được cập nhật
để tạo cấu trúc trên database mới khi cần; dữ liệu minh họa được thêm riêng bằng script.

## Dữ liệu demo đã thêm

Tại cơ sở **SportMatch · Sân giải đấu minh họa**, tách riêng để không ghi đè lịch
của những sân đang có. Cơ sở, chứng từ và xác nhận tiền này là dữ liệu minh họa
đồ án, không phải sự kiện hoặc giao dịch thật.

| Giải | Ngày | Giờ | Phí/đội | Trạng thái demo |
|---|---|---|---|---|
| Giải đôi SportMatch · Lịch đấu mẫu | 27/11/2026 | 14:00–18:00 | 150.000đ | Hai đội đã xác nhận bằng chứng từ thử nghiệm; có trận 14:00–14:30 |
| Giải đôi phong trào · Mở đăng ký | 29/11/2026 | 09:00–11:00 | 150.000đ | Còn chỗ để tự thử đăng ký |

Lần chạy trước đã có lịch tương ứng ngày 26/11 và 28/11; những bản ghi này được
giữ nguyên. Tổng hiện có tại cơ sở minh họa là 4 giải, 4 đăng ký mẫu và 2 trận.
Chọn đúng ngày khi thử để không nhầm giữa các lần tổ chức cùng tên.

Đội Smash Xanh do Nguyễn Văn Hùng đăng ký, đồng đội Nguyễn Thảo Vy. Đội Cầu Vàng
do Lê Minh Phát đăng ký, đồng đội Đặng Tấn Đạt. Sức chứa của mỗi giải là 8 đội.
Nhân viên `0909000001` đã được thêm phạm vi cơ sở minh họa; giữ nguyên mật khẩu,
quyền và các cơ sở được giao trước đó. Nếu tài khoản bị ngừng hoạt động thì script
không tự kích hoạt lại.

Khách vào **Khám phá → Giải đấu** hoặc lối tắt giải đấu trong màn hình social,
chọn đúng ngày. Vào **Tài khoản → Sự kiện đã tham gia** để xem đăng ký của mình.
Chủ sân vào **Quản lý giải đấu** hoặc **Hoạt động → Quản lý giải đấu**; nhân viên
mở mục giải đấu trong không gian nhân viên. Admin vào **Quản lý giải đấu** để xem
kết quả và sửa điểm có lý do, không tạo giải hoặc xác nhận thanh toán thay chủ sân.

Đăng ký thử trên giải ngày 29/11 để không vướng hai đăng ký mẫu sẵn có ngày 27/11.
Điểm danh chỉ mở từ 30 phút trước giờ giải; chốt kết quả chỉ mở sau giờ kết thúc
trận và khi hai đội đã điểm danh. Dữ liệu demo không bỏ qua các điều kiện này.

Script `scripts/Seed-TournamentDemo.ps1 -BaseUrl http://localhost:5006` tạo dữ liệu
theo ngày chạy, giữ bản ghi đã có cùng mã; không khôi phục đăng ký đã hủy. Chạy vào
ngày khác sẽ tạo lịch demo mới theo ngày đó. Mật khẩu đã đổi cần được cấu hình
phù hợp trước khi dùng script; script hiện dùng mật khẩu demo ban đầu.

## Kịch bản trình bày

1. Chủ sân tạo giải tại cơ sở đã được duyệt, chọn sân và khung giờ còn trống.
2. Hai khách đăng ký hai đội khác nhau, điền thông tin người đăng ký, đồng đội,
   năm sinh, email, trình độ và đồng ý điều khoản.
3. Khách tải chứng từ rồi xác nhận gửi; chủ sân hoặc nhân viên có quyền đối
   chiếu số tiền thực nhận trước khi xác nhận thanh toán. Ảnh được tải lên
   không có nghĩa là ngân hàng đã xác nhận tiền.
4. Xem mã tham gia sau khi được duyệt; nhân viên điểm danh trong cửa sổ cho phép.
5. Người có quyền quản lý xếp trận giữa hai đội, chọn sân và giờ trong giải.
   Thử trùng sân hoặc trùng đội để thấy máy chủ từ chối.
6. Khi trận đã kết thúc và cả hai đội đã điểm danh, ghi điểm; xem lại kết quả
   các đội. Admin sửa điểm phải nhập lý do để lưu nhật ký.
7. Thử yêu cầu hủy đủ điều kiện và theo dõi xét duyệt/hoàn tiền riêng.

## Giới hạn cần hiểu khi báo cáo

- Thanh toán và hoàn tiền được đối chiếu, ghi nhận thủ công; chưa kết nối ngân hàng.
- Không tự suy ra vô địch từ bảng thống kê kết quả; việc tạo bảng đấu, nhánh đấu
  và luật tính điểm chuyên biệt cần được triển khai riêng nếu muốn mở rộng.
- Chưa thêm Firebase, thông báo đẩy hoặc SignalR trong bước này.
- Ảnh chứng từ và database phải được sao lưu cùng nhau trên máy chạy API.

## Mã nguồn và lưu trữ

| Phần | File/thư mục |
|---|---|
| Gọi API từ Flutter | `lib/online/tournament_api.dart` |
| Danh sách, đăng ký, chứng từ, mã tham gia, lịch sử | `lib/online/tournament_customer_views.dart` |
| Quản lý giải và biểu mẫu chủ sân | `lib/online/tournament_management_views.dart` |
| Lịch trận, đổi lịch, ghi/sửa điểm, thống kê đội | `lib/online/tournament_match_views.dart` |
| API giải đấu | `Controllers/TournamentController.cs`, `TournamentEvents.cs`, `TournamentOrders.cs`, `TournamentProofs.cs`, `TournamentMatches.cs` |
| Model và tác vụ hết hạn | `Data/TournamentModels.cs`, `Data/TournamentMatches.cs` |
| Migration | `Data/Migrations/20261125142528_TournamentRegistrations.cs` |

Bảy bảng SQL mới: `TournamentEvents`, `TournamentCourts`, `TournamentOrders`,
`TournamentProofs`, `TournamentActions`, `TournamentMatches`, `TournamentMatchActions`.
Khung giờ dùng chung `CourtBlocks` với đặt sân/social. Khung giờ nửa giờ được
khóa theo những giờ sân mà nó chiếm, phù hợp bảng lịch đặt sân hiện tại.

Ảnh chứng từ nằm trong `App_Data/uploads` trên máy chạy API; SQL lưu định danh,
quyền truy cập và thông tin kiểm chứng tệp. GET ảnh cần đăng nhập và quyền phù hợp.
Danh sách lịch/trạng thái chỉ đưa ra thông tin đội cần thiết, không phát tán email,
điện thoại hoặc ảnh chứng từ của khách khác. Nhật ký sửa điểm giữ cả giá trị trước/sau.

Dừng bán giữ lịch sân và đăng ký cũ. Hủy toàn bộ giải chỉ dùng khi còn tương lai,
chưa có đội điểm danh hoặc trận đã bắt đầu/kết quả; các trận chưa bắt đầu được hủy
kèm nhật ký, giải phóng khung giờ sân và đưa tiền đã nhận vào danh sách cần hoàn.
Sửa giờ, sân hoặc giá khi đã có lịch sử đăng ký bị chặn để giữ nguyên thông tin đã báo khách.

## Kiểm chứng

- `scripts/Test-TournamentRegression.ps1 -BaseUrl http://localhost:5006 -TimeFixture`:
  101 kiểm tra API/SQL đạt: phân quyền, dữ liệu riêng tư, validation, suất đội cuối,
  đăng ký trùng, xung đột đặt sân/social/giải đấu, lịch, kết quả và Admin sửa điểm.
- `scripts/Test-TournamentLifecycle.ps1 -BaseUrl http://localhost:5006 -TimeFixture`:
  24 kiểm tra đạt: chứng từ riêng tư, gửi/duyệt/từ chối, QR đúng cửa sổ, chống điểm danh
  và hoàn tiền trùng, hủy đội có trận, báo cáo và tác vụ trả suất độc lập ứng dụng khách.
- Hồi quy API social: 68 kiểm tra đạt; nhân viên/quyền/báo cáo: 49 đạt.
  Tổng cộng **242 kiểm tra API/SQL đạt** trong lượt chốt bước 6.
- Flutter: **113 kiểm thử mới/hồi quy đạt** trên 9 file liên quan giải đấu, social,
  nhân viên và quản lý sân. Bộ giải đấu riêng gồm 20 kiểm thử; chạy lại với font thật,
  chụp và xem màn hình 320px/cỡ chữ gấp đôi, kiểm tra đăng xuất và phiên đăng nhập đổi.
- `flutter analyze` không có vấn đề; .NET build không lỗi/cảnh báo, model khớp migration.
- Đã build APK debug `android-x64` cho máy ảo tại
  `build/app/outputs/flutter-apk/app-debug.apk`. Chưa build/nghiệm thu APK ARM cho điện thoại thật trong bước này.

`-TimeFixture` chỉ chỉnh thời điểm của dữ liệu kiểm thử riêng để kiểm tra điều kiện
trước/sau sự kiện, không đổi giờ máy hoặc nới quy tắc API thật. Cơ sở/nhân viên của
kiểm thử được ngừng hoạt động sau lượt chạy; giữ bằng chứng và lịch sử để đối chiếu.
Các script cần PowerShell 7 và `sqlcmd`; dữ liệu thời gian dùng Windows Authentication
cục bộ cùng `QUOTED_IDENTIFIER` để phù hợp filtered index.

Chưa nghiệm thu đồng bộ trên điện thoại thật cùng máy ảo, picker ảnh trên điện thoại
hoặc camera đọc QR. Giao diện hiện tạo/hiện QR và cho đối chiếu mã bằng cách sao chép,
dán vào biểu mẫu điểm danh theo quyền. Tác vụ hết hạn chạy khi API hoạt động, tiếp tục
xử lý các thời hạn đã lưu khi khởi động lại API.

Bước tiếp theo là **bước 7: đánh giá, cộng đồng, hỗ trợ và kiểm duyệt qua API**.
