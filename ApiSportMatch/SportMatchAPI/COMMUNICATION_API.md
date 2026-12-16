# Chat, yêu thích và thông báo qua API — bước 8

Cập nhật 26/11/2026. Flutter: `D:\PTUDDD\test_do_an`.
API: `D:\PTUDDD\apiSportMatch\SportMatchAPI`. Giữ ASP.NET Core, SQL Server và
thư mục tệp riêng trên máy chạy API; SignalR đã bổ sung ở bước 9; chưa thêm Firebase.

## Phạm vi

Chat giữa hai tài khoản đang dùng database, gồm văn bản, ảnh và bản ghi âm.
Danh sách liên hệ và tin nhắn API không lấy từ hội thoại giả lập cũ trên thiết bị.
Trạng thái đã đọc dùng mốc tin nhắn đã nhận; không đánh dấu nhầm những tin mới
đến sau mốc mà người dùng vừa xem.

Yêu thích được lưu theo tài khoản trên SQL Server, dùng được cho sân đã kết nối
đặt lịch và các địa điểm OpenStreetMap có trong danh mục ứng dụng. Lưu yêu thích
không tự xác thực giá hay làm một địa điểm OSM trở thành sân nhận đặt trên app.

Lịch sử thông báo, trạng thái đã đọc/xóa và tùy chọn nhắc lịch được lưu trên server.
Thông báo nghiệp vụ đi cùng thay đổi dữ liệu; nhắc lịch do tác vụ máy chủ xử lý.
Đây là hộp thư trong ứng dụng, chưa phải thông báo đẩy qua Firebase tới điện thoại
khi ứng dụng đóng. Không quảng cáo các dữ liệu chat cục bộ trước đây đã gửi tới người thật.

## Cách chạy và tài khoản

Chạy lại API trong Visual Studio và chạy Flutter. Máy ảo Android debug dùng
`flutter run`, mặc định `http://10.0.2.2:5006`. Điện thoại thật dùng profile
`lan-demo` và `--dart-define=API_BASE_URL=http://IP_MAY_TINH:5006` như các bước trước.
Phần nghiệm thu máy ảo cùng điện thoại thật do người dùng thực hiện sau.

| Vai trò | Tài khoản demo |
|---|---|
| Khách | `demo@nvh.vn` |
| Khách khác | `minhphat@nvh.demo` |
| Chủ sân | `owner@nvh.demo` |
| Nhân viên | `0909000001` |
| Admin | `admin@nvh.demo` |

Mật khẩu ban đầu `Demo1234`; nếu đã đổi thì dùng mật khẩu mới. Quyền đọc dữ liệu
không dựa vào việc chỉ ẩn nút ở Flutter: server kiểm tra người tham gia hội thoại,
chủ sở hữu yêu thích/thông báo và trạng thái tài khoản trong mỗi yêu cầu.

## Kịch bản thử theo thứ tự

1. Đăng nhập khách `demo@nvh.vn`, mở Tin nhắn, chọn tạo hội thoại và tìm
   `Minh Phát` trong danh sách tài khoản thật của database. Gửi một tin nhắn,
   một ảnh PNG/JPEG nhỏ và một bản ghi âm ngắn trên Android.
2. Đăng xuất rồi đăng nhập `minhphat@nvh.demo`. Mở hội thoại vừa nhận, đọc và
   trả lời. Đăng nhập lại khách đầu để kiểm tra nội dung và trạng thái đã đọc.
   Có thể kiểm thử lần lượt trên một máy trước khi thử đồng thời hai thiết bị.
3. Nhấn trái tim ở một sân, vào danh sách yêu thích, đăng nhập lại cùng tài khoản
   để kiểm tra. Đổi sang tài khoản khác: danh sách phải độc lập. Thử cả sân
   Đại Học Công Thương và một địa điểm OSM. Gỡ yêu thích không làm xóa sân.
4. Mở chuông thông báo: thử lọc chưa đọc, đánh dấu đã đọc/chưa đọc, đánh dấu tất
   cả và xóa. Đăng nhập lại để kiểm tra trạng thái vẫn được lưu. Một tin nhắn
   nhận mới hoặc phản hồi hỗ trợ từ admin là nguồn thông báo dễ thử.
5. Trong hộp thư, bật nhắc lịch và chọn mốc 1/15/30/60 phút. Cần có lịch đã xác
   nhận thanh toán hoặc ca chưa vào ca bắt đầu trong khoảng nhắc. Mặc định tắt
   nhắc lịch; bật nhắc không tạo một lịch đặt mới. Tác vụ server kiểm tra mỗi
   20 giây, không tạo trùng cùng một lần nhắc.
6. Đăng nhập chủ sân, nhân viên và admin để thử các lối vào Tin nhắn/Thông báo
   trên giao diện của từng vai trò. Tài khoản khác không được mở đường dẫn
   hội thoại, ảnh riêng hoặc thông báo của người khác bằng cách đổi ID.

Khi app đang mở, SignalR báo thay đổi để tải lại dữ liệu. Cơ chế đọc dự phòng
vẫn hỗ trợ khi mất kết nối. Xem REPORTS_REALTIME_API.md.
Khi API mất kết nối, giao diện báo lỗi và cho thử lại; không tạo tin nhắn giả
hoặc tự chuyển dữ liệu riêng tư sang bản demo cục bộ để coi như đã đồng bộ.

## Dữ liệu và bảo trì

Các bảng `DirectConversation`, `DirectMessage`, `ChatFile`, `VenueFavorite`,
`UserNotice`, `CommunicationPreference`, `CommunicationAction` nằm trong SQL
Server. `CommunicationAction` lưu kết quả theo UUID để thử lại an toàn. Hàng
thông báo đã xóa được giữ dấu xóa để tác vụ nhắc không tạo lại cùng sự kiện.

Tệp ảnh/âm thanh nằm tại `App_Data/uploads` của API; SQL chỉ lưu metadata và
quyền truy cập. Sao lưu database cùng thư mục này. Không đưa tệp riêng, mật khẩu
SQL, token hoặc cấu hình thật lên GitHub. Cache Flutter của phần API chỉ ở bộ
nhớ và được xóa khi đổi phiên; dữ liệu demo ngoại tuyến cũ giữ nguyên cơ chế cũ.

Giới hạn chat hiện tại: văn bản tối đa 2.000 ký tự; ảnh JPEG/PNG tối đa 400.000
byte; âm thanh WAV PCM16 mono tối đa 700.000 byte, khoảng 0,5–21 giây; tối đa
20 tệp mỗi loại cho một tài khoản. Chưa có dọn tệp nháp tự động hoặc quản trị
dung lượng dành cho vận hành thật. Danh sách hội thoại/thông báo phân trang 20,
tin nhắn dùng con trỏ tối đa 50 mỗi lần, yêu thích tối đa 2.000 sân/tài khoản.

`Data/FavoriteVenueIds.json` của API khớp 129 ID OSM trong danh mục ứng dụng
hiện tại. Khi thay danh mục `assets/data/hcm_venues.json`, cập nhật danh sách
ID này cùng bản phát hành để sân mới được chấp nhận; không nới validation thành
chấp nhận mọi chuỗi bắt đầu bằng `osm-`.

## Các tệp chính

Flutter: `lib/online/communication_api.dart` gọi HTTP và tải tệp riêng;
`communication_sync.dart` giữ cache theo phiên và UUID thử lại;
`communication_views.dart` hiển thị chat, yêu thích và hộp thư. Các màn hình
chat/tài khoản và nút yêu thích cũ chọn nhánh API khi có kết nối cấu hình.
`lib/notifications/notification_center.dart` ngừng lập nhắc cục bộ cũ trong
chế độ API để tránh nhắc trùng hoặc dùng lịch demo sai.

API: `Controllers/CommunicationController.cs` kiểm tra tài khoản và quyền;
`Data/CommunicationModels.cs` định nghĩa bảng/validation tệp;
`Data/CommunicationNotices.cs` tạo thông báo theo thay đổi nghiệp vụ và chạy
nhắc lịch. Migration `20261126124216_CommunicationStep8` đã bổ sung schema;
`schema.sql` là bản SQL lặp lại an toàn cho SSMS, bao gồm các migration trước.

| API, dưới tiền tố `/api/communication` | Công dụng |
|---|---|
| `GET users` | Tìm liên hệ theo tên/vai trò, không trả email/số điện thoại |
| `GET/POST conversations` | Danh sách/mở hội thoại hai người |
| `GET/POST conversations/{id}/messages` | Phân trang tin nhắn/gửi tin |
| `POST conversations/{id}/files`, `GET files/{id}` | Tải lên/đọc tệp riêng |
| `POST conversations/{id}/read`, `POST conversations/read-all` | Lưu mốc đã đọc |
| `GET/POST favorites` | Đọc/đặt trạng thái yêu thích rõ ràng |
| `GET notices`, `POST notices/{id}/read`, `POST notices/{id}/delete` | Hộp thư, đọc/xóa |
| `POST notices/read-all` | Đánh dấu đọc đến mốc đã tải |
| `GET/PUT preferences` | Tùy chọn nhắc lịch, có kiểm tra phiên bản |

## Kiểm chứng

- Backend: build không lỗi/cảnh báo; 37 kiểm tra HTTP, 13 kiểm tra SQL và
  tác vụ nhắc chạy thực tế không cần thao tác mở hộp thư đã qua.
- Kiểm thử độc lập `scripts/Test-CommunicationIsolation.ps1`: 28 kiểm tra đã
  qua, gồm tài khoản/tệp riêng, gửi lại an toàn, mốc đã đọc, yêu thích OSM,
  tùy chọn riêng và thông báo hỗ trợ. Tài khoản kiểm thử mới được vô hiệu hóa
  sau khi chạy; dữ liệu riêng của chúng giữ lại để truy vết.
- Hồi quy API: 49 kiểm tra nhân viên/điểm danh/thu-hoàn tiền, 45 kiểm tra cộng
  đồng/hỗ trợ và 24 kiểm tra vòng đời giải đấu đã qua. EF xác nhận không còn
  thay đổi mô hình chưa được migration.
- Flutter: 13 kiểm tra phần liên lạc mới và 20 kiểm tra chat/âm thanh ngoại
  tuyến đã qua. Ảnh kiểm tra giao diện ở `build/previews/communication-*.png`
  dùng màn hình 320 px với cỡ chữ gấp đôi.
- Thông báo ngoại tuyến: 24 kiểm tra đã qua; `flutter analyze --no-pub` không
  báo lỗi/cảnh báo. Các kiểm thử dùng mock server được cập nhật để phân biệt
  truy vấn đọc bộ đếm với lệnh ghi dữ liệu, giữ nguyên kiểm tra validation.
- Hồi quy Flutter đặt sân/quản lý sân, nhân viên, social và giải đấu: 113 ca
  đã qua sau khi cập nhật fixture; riêng tệp quản lý sân được chạy lại đủ 8 ca.

Các script kiểm thử ở thư mục `scripts/` của API:
`Test-CommunicationApi.ps1`, `Test-CommunicationIsolation.ps1`,
`Test-CommunicationWorker.ps1`. Bộ SQL nội bộ chạy bằng
`dotnet run --no-build --launch-profile http -- --test-communication=true`.
Script seed hội thoại là `Seed-CommunicationDemo.ps1`; chỉ dùng cho database
demo và có thể chạy lại không tạo trùng. Nó dùng các tài khoản demo hiện có,
không đổi mật khẩu hoặc tự tạo tài khoản đại diện cho người ngoài.



Bản APK debug x64 đã build thành công ngày 26/11/2026 tại
`build/app/outputs/flutter-apk/app-debug.apk` (dành cho máy ảo x64).
Chưa kiểm thử APK ARM trên điện thoại hoặc chạy đồng thời hai thiết bị.