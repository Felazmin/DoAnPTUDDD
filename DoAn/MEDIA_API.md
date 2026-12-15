# Ảnh và tệp qua API — bước 2

Cập nhật ngày 25/11/2026. Flutter: `D:\PTUDDD\test_do_an`.
API: `D:\PTUDDD\apiSportMatch\SportMatchAPI`.
Không dùng Firebase hoặc dịch vụ lưu trữ có tính phí trong bước này.

## Đã làm và cách thử

1. Chạy API bằng profile đang dùng trong Visual Studio; chạy lại Flutter.
   Máy ảo Android debug dùng mặc định `http://10.0.2.2:5006`. Điện thoại thật
   truyền `--dart-define=API_BASE_URL=http://IP_WIFI_CUA_PC:5006` và chạy API
   bằng `lan-demo`, với mạng cho phép hai thiết bị truy cập nhau.
2. Khách/chủ sân: **Tài khoản → Sửa hồ sơ → Thay đổi ảnh đại diện**.
   Hoặc **Cài đặt tài khoản / Bảo mật → Ảnh đại diện**. Chọn ảnh JPG/PNG,
   tối đa 5 MB; ảnh mới thay ảnh cũ. Có thể xem và xóa ảnh đã tải.
3. Chủ sân: **Sân của tôi / Chỉnh sửa sân → chọn cơ sở API → Ảnh sân & giấy tờ**.
   Tải tối đa 10 ảnh, mỗi ảnh JPG/PNG tối đa 5 MB. Ảnh đầu là ảnh bìa;
   bấm **Chọn làm ảnh bìa** ở ảnh khác để thay. Xóa ảnh bìa sẽ chọn ảnh còn lại,
   hoặc về ảnh mặc định khi không còn ảnh. Xóa tệp cần xác nhận.
4. Cùng màn hình đó, mục **Giấy tờ riêng tư → Thêm giấy tờ**: mỗi cơ sở tối đa
   5 tệp JPG/PNG/PDF; ảnh tối đa 5 MB, PDF tối đa 10 MB. App kiểm tra PDF đọc được,
   không khóa mật khẩu, từ 1 đến 50 trang trước khi gửi qua bộ chọn tệp.
   Xem PDF trong app; ảnh có thể phóng to. Dùng giấy tờ mẫu khi trình bày.
5. Khách xem danh sách và chi tiết cơ sở: nhận ảnh bìa từ API. Trong phần ảnh đầu
   trang chi tiết, có thể vuốt xem các ảnh khi cơ sở có nhiều ảnh. Địa chỉ ảnh được
   tạo từ cấu hình API của thiết bị, không ghi cố định localhost/IP máy tính vào SQL.
6. Thử tài khoản khách, nhân viên hoặc chủ sân khác: không được tải, liệt kê hoặc
   xem giấy tờ của cơ sở không thuộc mình. Ảnh sân công khai chỉ được tải khi cơ sở
   đang mở; chủ sở hữu vẫn quản lý được tệp ở cơ sở tạm ngừng. Avatar công khai
   chỉ khi tài khoản chủ ảnh đang hoạt động.
7. Thử tải lại sau khi chưa nhận được phản hồi: app giữ tệp trong bộ nhớ và mã yêu cầu
   để **Thử lại tệp đang tải**, không tự thêm bản sao. Khi có thông báo dữ liệu thay đổi,
   tải lại danh sách trước khi thao tác. Hồ sơ có thay đổi chưa lưu sẽ hỏi xác nhận
   trước khi mở quản lý avatar và tải lại thông tin.

Màn hình nhân viên có thể vào Bảo mật tài khoản để quản lý avatar của chính mình.
Nhân viên không được tải ảnh sân hoặc đọc giấy tờ chỉ vì được phân công ca tại sân đó.

## Phân quyền giấy tờ và admin

Bước 3 đã nối xác thực admin và quy trình gửi/xét hồ sơ vào API. Giấy tờ chưa gửi
chỉ chủ sở hữu được đọc. Sau khi gửi, admin xác thực từ SQL được đọc các tệp gắn với
lần gửi để xét duyệt; khách/nhân viên/chủ sân khác không được đọc. Hồ sơ chờ duyệt
khóa thay đổi tệp; có thể rút hồ sơ để sửa và gửi lại. Tệp đã gửi được giữ làm bằng chứng
kể cả sau khi xóa khỏi thư viện. Xem [VENUE_REVIEW_API.md](VENUE_REVIEW_API.md).

Giấy tờ không nằm trong danh mục công khai, không có URL thư mục tải trực tiếp.
Viewer kiểm tra lại phiên tài khoản; khi đăng xuất/đổi tài khoản sẽ ẩn nội dung.
PDF được định danh bằng ID/phiên bản tệp để tránh dùng chung bản xem theo tên tệp.

## Dữ liệu được đặt ở đâu?

- Nội dung tệp: mặc định `D:\PTUDDD\apiSportMatch\SportMatchAPI\App_Data\uploads`.
  Tên vật lý là GUID `.bin`; tên gốc và loại nội dung nằm trong SQL Server.
  Thư mục này nằm ngoài web root và được bỏ qua trong Git.
- SQL Server: bảng `MediaFiles` lưu chủ sở hữu, cơ sở, loại, tên tệp, MIME, dung lượng,
  SHA-256, thời điểm tạo/xóa và rowversion. `Users.AvatarFileId` và
  `Venues.CoverFileId` trỏ tới tệp tương ứng. Tệp không được nhét dưới dạng base64 vào SQL
  hoặc snapshot Flutter.
- Migration `20261124164432_MediaFiles` đã áp dụng vào database hiện tại, giữ tài khoản
  và lịch đặt. `schema.sql` được xuất lại cho SSMS; không cần chạy lại trên DB đã nâng cấp.
- Có thể cấu hình `Media:Root` bằng đường dẫn tuyệt đối tới thư mục lưu bền vững khác.
  Tài khoản chạy API cần quyền đọc/ghi tại đó. Không đặt thư mục giấy tờ dưới wwwroot.

Máy tính tắt/API ngừng chạy thì thiết bị không tải ảnh từ máy chủ đó được. Ảnh, icon,
font và ảnh minh họa mặc định trong assets vẫn dùng như trước. Thiếu/tải lỗi ảnh công khai
sẽ có hình thay thế, không hiển thị giấy tờ riêng tư làm ảnh bìa.

## Sao lưu và chuyển máy

Sao lưu **cả database SportMatchDb và thư mục uploads** trong cùng đợt, tốt nhất khi API
đã dừng ghi. Chỉ sao lưu SQL thì không có nội dung ảnh/PDF. Khôi phục database và tệp lên
máy mới, giữ tên GUID, cấu hình lại root/connection string và địa chỉ API trên thiết bị.
Không commit tệp tải lên hoặc mật khẩu cấu hình lên GitHub.

Phần ghi/đọc tệp tách qua `IMediaStore`; hiện dùng `LocalMediaStore`. Sau này có thể thêm
bộ lưu trữ khác và chuyển tệp mà vẫn giữ ID và phân quyền API hiện tại.

## API

| Endpoint | Mục đích |
| --- | --- |
| GET `/api/media/avatar` | Metadata avatar của tài khoản đang đăng nhập |
| POST `/api/media/avatar` | Multipart file + requestId + revision hồ sơ |
| GET `/api/owner/venues/{venueId}/media` | Chủ sân đọc metadata ảnh và giấy tờ của cơ sở mình |
| POST `/api/owner/venues/{venueId}/media/photo` | Tải ảnh sân |
| POST `/api/owner/venues/{venueId}/media/document` | Tải giấy tờ riêng tư |
| POST `/api/owner/venues/{venueId}/media/{id}/cover` | Chọn ảnh bìa, gửi revision cơ sở |
| GET `/api/media/{id}` | Tải nội dung; kiểm tra công khai/quyền sở hữu tại máy chủ |
| DELETE `/api/media/{id}?revision=...&targetRevision=...` | Xóa tệp có kiểm tra phiên bản |

Kiểm tra kích thước, phần mở rộng và nội dung nhận diện định dạng; PNG còn kiểm tra CRC,
dữ liệu nén và kích thước ảnh, JPEG kiểm tra cấu trúc và kích thước. Ảnh tối đa 8.000 pixel
mỗi chiều và 24 triệu pixel. PNG đan xen và một số định dạng JPEG ít phổ biến chưa được hỗ trợ.
PDF phía API kiểm tra dấu hiệu định dạng/điểm kết thúc và dung lượng; kiểm tra đọc và số trang
được thực hiện thêm ở Flutter. Chưa có quét virus hoặc xác minh giá trị pháp lý của giấy tờ.

Upload dùng tệp tạm rồi đổi tên; khi lưu DB thất bại sẽ dọn tệp vừa ghi. Xóa/thay avatar
đánh dấu metadata đã xóa và dọn nội dung cũ. Không có giao dịch phân tán giữa ổ đĩa và SQL:
nếu máy sập giữa hai bước có thể còn tệp không được tham chiếu; chúng không được API công khai.
Giới hạn 20 lượt upload/phút/tài khoản. Các thao tác gửi lại, xóa và chọn ảnh bìa được kiểm tra
theo chủ sở hữu, mã yêu cầu, bản băm hoặc revision để tránh xử lý nhầm dữ liệu đã thay đổi.

## Kiểm tra

- `scripts/Test-MediaApi.ps1` trong API: 34 kiểm tra SQL/API đạt, gồm JPG/PNG, tên tiếng Việt,
  giả mạo tệp, quá dung lượng, thay avatar, ảnh bìa, giới hạn số lượng, quyền riêng tư và xóa.
  Script dùng cơ sở/tài khoản mẫu riêng, dọn tệp fixture và ngừng hoạt động tài khoản/cơ sở sau chạy.
- Flutter: `test/media_api_test.dart` có 12 kiểm thử upload multipart, retry cùng yêu cầu,
  đổi ảnh bìa, xác nhận xóa, lỗi phiên bản, ẩn viewer sau đăng xuất và bố cục 320px chữ gấp đôi.
- 68 kiểm thử Flutter mới và hồi quy tài khoản, quản lý sân, đặt sân, hủy/hoàn, nhân viên,
  ảnh minh họa đã đạt. Ảnh kiểm tra nằm ở `build/previews/server-media-*-large.png`.
- Bộ chọn tệp hệ điều hành và đọc PDF trên điện thoại thật cần nghiệm thu trực tiếp;
  widget test không thay thế thao tác native trên hai thiết bị.

Kết quả chốt: build .NET 0 lỗi/0 cảnh báo, model khớp migration; phân tích tĩnh phần
ảnh/tệp không còn vấn đề. APK debug android-x64 đã build thành công tại
build/app/outputs/flutter-apk/app-debug.apk. Chưa nghiệm thu bộ chọn tệp/PDF native
trên điện thoại thật hoặc chạy đồng thời hai thiết bị trong lượt này.
Ảnh/tệp cục bộ cũ không tự nhập vào máy chủ; chọn tải lên lại nếu cần dùng chung.

