# Đánh giá, cộng đồng và hỗ trợ qua API — bước 7

Cập nhật 26/11/2026. Flutter: `D:\PTUDDD\test_do_an`.
API: `D:\PTUDDD\apiSportMatch\SportMatchAPI`. Giữ ASP.NET Core và SQL Server;
chưa thêm Firebase hoặc dịch vụ thu phí.

## Luồng sử dụng

Đánh giá sân gắn với lịch đặt thật trên API: khách chỉ đánh giá lịch của mình,
đã thanh toán, đã hoàn thành, đã kết thúc và chưa hủy. Một lịch chỉ có một đánh giá;
điểm từ 1–5 sao, nhận xét 10–1.000 ký tự. Đánh giá bị ẩn không tính vào điểm công khai.

Diễn đàn lưu bài viết và hội nhóm trên máy chủ. Tác giả quản lý bài của mình;
Admin ẩn/khôi phục nội dung có lý do. Hội nhóm có chủ nhóm, trạng thái xét duyệt,
giới hạn thành viên và thao tác tham gia/rời nhóm. Bảng tin nhóm dùng quyền thành viên
trên máy chủ, không dựa vào danh sách nhóm cũ của thiết bị.
Nhóm có thể bật yêu cầu duyệt thành viên: người xin tham gia chờ chủ nhóm/Admin xét;
chỉ thành viên đã duyệt mới được đăng bài. Chủ nhóm có thể loại thành viên, người gửi
có thể rút yêu cầu hoặc rời nhóm; giới hạn số thành viên được kiểm tra lại khi xét duyệt.

Yêu cầu hỗ trợ và trao đổi được lưu riêng tư giữa người gửi với Admin.
Chủ sân hoặc nhân viên không mặc nhiên đọc được yêu cầu của khách khác.
Yêu cầu có thể đính kèm mã lịch đặt/vé social/đăng ký giải đấu thuộc phạm vi được phép.
Trao đổi hỗ trợ, đóng hoặc mở lại yêu cầu không tự thay đổi thanh toán hoặc hoàn tiền.

## Cách chạy

Chạy lại API trong Visual Studio rồi chạy Flutter. Máy ảo Android debug giữ địa chỉ
`http://10.0.2.2:5006`; dùng `flutter run`. Điện thoại thật cần profile `lan-demo`
và địa chỉ IP máy chạy API như các bước trước. Thử đồng thời hai thiết bị do người dùng
thực hiện sau. Các màn hình đang mở tải lại theo chu kỳ và có thao tác tải lại thủ công;
chưa dùng SignalR hoặc thông báo đẩy.

## Tài khoản demo

| Vai trò | Tài khoản | Dùng để thử |
|---|---|---|
| Khách | `demo@nvh.vn` | Đánh giá, bài viết, nhóm và hỗ trợ của mình |
| Khách khác | `minhphat@nvh.demo` | Kiểm tra thành viên và cách ly dữ liệu |
| Chủ sân | `owner@nvh.demo` | Xem nội dung công khai, nhóm/bài viết và hỗ trợ của mình |
| Nhân viên | `0909000001` | Hỗ trợ của mình, mã lịch nằm trong cơ sở được giao |
| Admin | `admin@nvh.demo` | Kiểm duyệt đánh giá/bài viết/nhóm và trả lời hỗ trợ |

Mật khẩu demo ban đầu `Demo1234`; nếu đã đổi thì dùng mật khẩu mới.

## Phân biệt với các phần khác

- Trung tâm hỗ trợ không thay thế thao tác yêu cầu hủy và ghi nhận hoàn tiền của đặt sân/vé.
- Hội nhóm/bảng tin không phải chat. Đồng bộ chat, yêu thích và thông báo thuộc bước 8.
- Tiện ích chia tiền và dữ liệu demo cũ không tự chuyển thành dữ liệu tài chính thật.
- Dữ liệu cục bộ cũ không được tự nhập thành đánh giá xác thực hoặc yêu cầu đã gửi trên server.
- Ảnh nhóm và liên kết nhóm với hoạt động cục bộ là dữ liệu/tiện ích cũ riêng; không
  suy ra chúng đã được đồng bộ chỉ vì bảng tin và thành viên nhóm đã chuyển sang API.

## Dữ liệu minh họa đã thêm

- Hai bài diễn đàn chung của Nguyễn Văn Hùng và Lê Minh Phát, có nhãn minh họa đồ án.
- Hai nhóm nền **Cầu lông kết nối**, **Thể thao buổi sáng** và bảng tin chung.
- Nhóm **Cầu lông SportMatch cuối tuần · Minh họa** do tài khoản chủ sân quản lý,
  đã được duyệt công bố, sức chứa 12 người, có yêu cầu của Minh Phát đang chờ xét.
- Tại **SportMatch · Sân giải đấu minh họa** của bước 6: hai lịch đặt minh họa đã
  hoàn thành; Minh Phát có một đánh giá 5 sao, Nguyễn Văn Hùng có một lịch sẵn để viết đánh giá.
- Một yêu cầu hỗ trợ riêng của khách Nguyễn Văn Hùng gắn với lịch minh họa,
  đã có phản hồi mẫu của Admin và còn mở để tiếp tục thử trao đổi/đóng yêu cầu.

Đây là dữ liệu trình bày, không phải nhận xét hoặc giao dịch thực tế của khách tại sân.
Hai lịch đánh giá dùng mốc thời gian giả lập chỉ cho bản ghi minh họa để kiểm tra
quy tắc trước/sau khi chơi, không thay đổi giờ máy. Không thay mật khẩu tài khoản.

`scripts/Seed-EngagementDemo.ps1` tạo các bảng tin nền bằng cơ chế seed development.
`scripts/Seed-EngagementWalkthrough.ps1 -BaseUrl http://localhost:5006` thêm các ví dụ
ở trên; cần SQL Server cục bộ và `sqlcmd` cho hai lịch minh họa. Script đã được chạy
lại để kiểm tra không tạo trùng. Nếu người dùng đã sửa/đóng/hủy bản ghi demo thì
không tự khôi phục trạng thái đó. Phần lịch đánh giá được bỏ qua nếu cơ sở minh họa
của bước 6 không còn mở/công bố; script không tự mở lại cơ sở bị người dùng đóng.

## Thử theo vai trò

### Khách hàng

1. Đăng nhập `demo@nvh.vn`, mở **Khám phá → Diễn đàn** hoặc mục cộng đồng từ tài khoản.
   Tạo bài, tìm kiếm có dấu/không dấu, xem bài của mình, sửa/xóa bài. Nhóm đã công bố
   có thể đọc công khai; đăng bài trong nhóm cần thành viên đã được chấp thuận.
2. Mở mục đánh giá sân → **Viết đánh giá**, chọn lịch của **SportMatch · Sân giải đấu
   minh họa**. Chọn 1–5 sao, nhập nhận xét và gửi. Lịch đã đánh giá không xuất hiện
   lại trong danh sách đủ điều kiện. Không thể dùng lịch của tài khoản khác.
3. Mở đánh giá của cơ sở minh họa để xem điểm/số nhận xét từ server. Các sân khác
   có lịch sử và điểm riêng; không dùng điểm mẫu cục bộ làm điểm xác thực API.
4. Vào **Tài khoản → Hỗ trợ & thông tin → Trung tâm trợ giúp**, mở yêu cầu mẫu và
   trả lời Admin. Có thể tạo yêu cầu mới, đóng hoặc mở lại kèm ghi chú.
5. Đổi sang `minhphat@nvh.demo`: không được thấy yêu cầu hỗ trợ của Nguyễn Văn Hùng.
   Trong **Nhóm của tôi**, yêu cầu tham gia nhóm cuối tuần đang chờ duyệt; có thể rút yêu cầu.

### Chủ sân / chủ nhóm

1. Đăng nhập `owner@nvh.demo`, mở hội nhóm/quản lý nhóm, chọn nhóm cuối tuần minh họa.
2. Mở **Quản lý thành viên** để xét Minh Phát. Trước khi được duyệt, tài khoản này
   chưa được đăng bài trong nhóm. Phê duyệt kiểm tra lại sức chứa và phiên bản bản ghi.
3. Thử loại thành viên; sau khi bị loại, họ không còn quyền đăng bài. Dòng chủ nhóm
   có nhãn **Chủ nhóm**, không có nút loại; API cũng chặn thao tác loại chủ nhóm.
4. Chỉnh thông tin nhóm gửi lại xét duyệt; nhóm bị tạm ngưng không thể tự bỏ trạng thái
   ngưng chỉ bằng cách sửa nội dung. Không được sửa/xóa bài của thành viên khác.
5. Yêu cầu hỗ trợ do chủ sân tạo thuộc chủ sân và Admin, không tự mở quyền xem
   các yêu cầu riêng của khách. Có thể gửi mã lịch tại cơ sở của mình nếu cần đối chiếu.

### Nhân viên

Đăng nhập `0909000001`. Có thể dùng cộng đồng theo quyền thành viên và tạo hỗ trợ
riêng của mình. Mã lịch/vé đính kèm phải ở cơ sở được giao và có quyền xem lịch.
Nhân viên không tạo nhóm, không được dùng chức năng kiểm duyệt Admin và không đọc
được yêu cầu hỗ trợ của khách chỉ vì đang làm tại cùng sân.

### Admin

1. Vào các mục kiểm duyệt bài viết, đánh giá, hội nhóm và hỗ trợ trên giao diện Admin.
2. Ẩn đánh giá kèm lý do; ở phía khách, điểm trung bình/số đánh giá và danh sách
   công khai đều thay đổi. Người viết vẫn thấy phản hồi kiểm duyệt của mình.
3. Ẩn/hiện bài viết có lý do. Tác giả sửa bài ẩn không làm nó tự hiện lại.
   Bài do tác giả xóa không trở lại công khai chỉ vì bỏ cờ ẩn.
4. Xét nhóm đang chờ, từ chối hoặc tạm ngưng kèm lý do. Chủ nhóm đọc được phản hồi;
   khi ngưng, nhóm không nhận bài/thành viên mới theo trạng thái máy chủ.
5. Mở yêu cầu hỗ trợ, trả lời người gửi, đóng/mở lại có ghi chú. Tin nhắn cũ có phân trang,
   không chỉ âm thầm bỏ các tin vượt quá 20. Ghi chú trạng thái được hiển thị trong chi tiết.

## Validation, phân trang và dữ liệu riêng tư

| Dữ liệu | Giới hạn |
|---|---|
| Đánh giá / bài viết / nội dung tạo hỗ trợ | 10–1.000 ký tự |
| Sao đánh giá | 1–5; một đánh giá trên mỗi lịch |
| Tên nhóm / tiêu đề hỗ trợ | 1–80 ký tự |
| Mô tả nhóm | 10–1.000 ký tự |
| Sức chứa nhóm | 2–500 thành viên được duyệt |
| Phản hồi hỗ trợ | 1–2.000 ký tự |
| Lý do kiểm duyệt / đóng mở / xử lý thành viên | 5–300 ký tự |
| Tìm kiếm | Tối đa 100 ký tự; không phân biệt dấu/hoa thường theo SQL |
| Danh sách / tin nhắn | 20 mục/trang; thứ tự có khóa phụ ổn định |

Các trường được kiểm tra cả ở Flutter và API; biểu mẫu cuộn kiểm tra dữ liệu controller
để không bỏ lọt ô đã cuộn ra khỏi màn hình. Yêu cầu ghi có UUID, phiên bản bản ghi,
khóa giao dịch và nhật ký xử lý. Sau lỗi chưa biết đã ghi hay chưa, thử lại giữ nguyên
nội dung/mã yêu cầu; sau xung đột phiên bản cần tải lại trước khi thao tác tiếp.

Danh sách công khai không phát tán số điện thoại, email, mã đăng nhập hoặc mã lịch
riêng của người khác. Người viết/Admin có thể thấy mã lịch và lý do kiểm duyệt cần
thiết trong phạm vi của mình. Yêu cầu hỗ trợ, phản hồi và các trang tin nhắn kiểm tra
người gửi/Admin ở server; không chỉ ẩn nút trên giao diện. Đổi tài khoản, đăng nhập lại
cùng tài khoản hoặc hết phiên đều chặn dùng lại dữ liệu riêng tư của phiên cũ.

Điểm công khai không tính đánh giá bị ẩn hoặc tác giả bị ngừng hoạt động; cơ sở chưa
công bố/đang ngừng/đang bị khóa cũng không được hiển thị như cơ sở đang nhận đặt.
Phần bình quân của danh sách đánh giá và dữ liệu sân dùng cùng điều kiện lọc.

## Mã nguồn và database

| Phần | File |
|---|---|
| Gọi API Flutter | `lib/online/engagement_api.dart` |
| Danh sách/biểu mẫu/chi tiết/phân quyền giao diện | `lib/online/engagement_views.dart` |
| Đánh giá và hàm ghi có kiểm tra UUID/phiên bản | `Controllers/EngagementController.cs` |
| Bài viết, nhóm, tham gia/rời nhóm | `Controllers/EngagementCommunity.cs` |
| Danh sách/xét/loại thành viên | `Controllers/EngagementMembers.cs` |
| Hỗ trợ, trao đổi riêng, trạng thái | `Controllers/EngagementSupport.cs` |
| Model/ràng buộc và nhóm nền | `Data/EngagementModels.cs`, `Data/EngagementSeeder.cs` |

Bảy bảng mới: `EngagementReview`, `CommunityGroup`, `CommunityMember`, `CommunityPost`,
`SupportTicket`, `SupportMessage`, `EngagementAction`. Một số bảng dùng tên số ít
vì model được cấu hình bằng `db.Set<T>()`. Đánh giá liên kết lịch đặt và cơ sở;
bảng thành viên có định danh bản ghi riêng để quản lý mà không phát tán mã tài khoản.
`EngagementAction` giữ nhật ký thành công, nội dung yêu cầu và kết quả để đối chiếu UUID;
nhật ký này chứa dữ liệu riêng tư và không được mở công khai.

Đã áp dụng ba migration:

- `20261126071117_CommunityEngagement`
- `20261126071327_CommunityMembershipApproval`
- `20261126071419_SupportStateNote`

Database hiện tại đã được cập nhật; chỉ cần chạy lại API/app. `schema.sql` đã có
cấu trúc mới nếu cần khởi tạo database khác. Sao lưu SQL cùng thư mục ảnh server
như các bước trước; không đưa cấu hình mật khẩu hoặc chứng từ riêng lên GitHub.

Các endpoint bắt đầu bằng `/api/engagement`: `reviews`, `reviewable`, `own-reviews`,
`posts`, `groups`, `groups/{id}/membership`, `groups/{id}/members`, `tickets`,
`tickets/{id}/messages`, `tickets/{id}/state`; nhóm quản trị nằm dưới `admin/reviews`,
`admin/posts`, `admin/groups`. Chỉ Admin gọi được endpoint kiểm duyệt; hỗ trợ của chủ
sân/nhân viên vẫn là yêu cầu của chính tài khoản đó.

## Kết quả kiểm chứng

- `scripts/Test-EngagementApi.ps1 -BaseUrl http://localhost:5006`: **107 kiểm tra SQL/API đạt**,
  gồm quyền, validation, UUID/xung đột, đánh giá, nhóm, thành viên, hỗ trợ, phạm vi mã tham chiếu,
  tìm kiếm/phân trang. Suite xóa đúng các fixture UUID do nó tạo sau khi chạy.
- `scripts/Test-EngagementIsolation.ps1 -BaseUrl http://localhost:5006`: **45 kiểm tra độc lập đạt**,
  gồm cách ly tài khoản, không vượt sức chứa, không vượt kiểm duyệt, điểm sân, xét/loại thành viên,
  hỗ trợ riêng tư và giữ nguyên trạng thái tài chính. Fixture của suite này được giữ cho đối chiếu;
  cơ sở/nhóm kiểm thử đã được ngừng, đánh giá ẩn và yêu cầu hỗ trợ đã đóng.
- Hồi quy SQL/API: **49 kiểm tra nhân viên/quyền/báo cáo**, **24 kiểm tra vòng đời giải đấu** đạt.
  Tổng các lượt chính: **225 kiểm tra API/SQL đạt**. Đã kiểm tra bổ sung nhãn/quyền chủ nhóm
  và API chặn loại chủ nhóm độc lập với nút bấm.
- Flutter: **32 kiểm thử engagement**, **57 hồi quy offline** và **113 hồi quy social/giải đấu/
  nhân viên/quản lý sân**, tổng **202 kiểm thử đạt**. Đã chụp/xem bố cục 320px với chữ gấp đôi,
  sửa tiêu đề xuống dòng, thử đổi phiên, đăng xuất, mất kết nối và các nút theo quyền.
- Flutter analyze sạch; .NET build không lỗi/cảnh báo, model khớp migration.
- APK debug `android-x64` đã build thành công tại
  `build/app/outputs/flutter-apk/app-debug.apk`. Đây là bản cho máy ảo x64;
  chưa nghiệm thu APK ARM trên điện thoại thật trong bước này.

Chưa nghiệm thu hai thiết bị thật/máy ảo chạy đồng thời, picker trên điện thoại thật
hoặc thông báo đẩy. Các bài/sân/biên nhận ghi minh họa không chứng minh có hoạt động
ngân hàng hoặc liên hệ hỗ trợ ngoài ứng dụng.

Bước tiếp theo là **bước 8: chat, yêu thích và lịch sử thông báo/đã đọc qua API**.
Firebase tiếp tục để gần cuối theo lộ trình.
