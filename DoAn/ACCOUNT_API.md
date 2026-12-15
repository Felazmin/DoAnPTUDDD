# Tài khoản qua API — bước 1 tiếp theo

Áp dụng cho Flutter tại `D:\PTUDDD\test_do_an` và ASP.NET Core API tại
`D:\PTUDDD\apiSportMatch\SportMatchAPI`. Giữ SQL Server làm nguồn tài khoản và quyền.
Không dùng Firebase, không gửi SMS/email trong bước này.

## Đã nối vào giao diện hiện có

- **Đăng ký**: tạo tài khoản khách hàng trong SQL Server bằng email hoặc số điện thoại.
  Người dùng đồng ý điều khoản, nhập mật khẩu 8–128 ký tự gồm chữ và số. Không tự cấp
  vai trò chủ sân/admin từ dữ liệu client. Bỏ màn OTP demo trong nhánh có cấu hình API.
- **Lưu mã khôi phục**: sau đăng ký, hiển thị mã riêng; người dùng sao chép/cất giữ và
  xác nhận đã lưu trước khi đăng nhập. Không tự ghi mã hoặc mật khẩu vào snapshot cục bộ.
- **Tài khoản → Sửa hồ sơ**: tải và lưu họ tên, điện thoại, email liên hệ, năm sinh tùy chọn.
  Tên đăng nhập gốc và ID tài khoản không đổi. Thông tin liên hệ mới có thể dùng làm bí danh
  đăng nhập nếu chưa bị tài khoản khác sử dụng. Xóa liên hệ không xóa tên đăng nhập gốc.
- **Cài đặt tài khoản / Bảo mật & mật khẩu**: đổi mật khẩu bằng mật khẩu hiện tại;
  sau khi thành công phải đăng nhập lại trên mọi thiết bị. Lịch đặt và quyền không bị xóa.
- **Không gian nhân viên → Bảo mật tài khoản**: đổi mật khẩu, tạo mã khôi phục cho chính mình.
  Nhân viên không tự đổi hồ sơ liên hệ do chủ sân quản lý.
- **Quên mật khẩu?**: nhập tài khoản, mã khôi phục riêng và mật khẩu mới. Khi thành công,
  mã đã dùng hết hiệu lực, nhận mã mới và đăng nhập lại. Gửi lại đúng yêu cầu sau khi mất
  phản hồi không đổi mật khẩu lần thứ hai hoặc tiêu thụ thêm mã.

Các màn hình cục bộ khi không cấu hình API và phần admin demo vẫn giữ luồng riêng.
Việc cập nhật tài khoản máy chủ không đồng nghĩa toàn bộ nghiệp vụ admin đã được chuyển API.

## Tài khoản đang có phải làm gì?

Các tài khoản demo cũ được giữ nguyên ID, mật khẩu và dữ liệu. Không cấp mã khôi phục
giống nhau cho các tài khoản. Tài khoản cũ cần đăng nhập → **Cài đặt tài khoản / Bảo mật**
→ nhập mật khẩu hiện tại ở phần mã khôi phục → **Tạo mã khôi phục mới** → lưu mã.
Chủ sân có mục **Bảo mật & mật khẩu**; nhân viên có nút **Bảo mật tài khoản**.

Mã gồm 40 ký tự hệ thập lục phân, hiển thị thành các nhóm cho dễ đọc. Nút sao chép lấy
toàn bộ mã; API chấp nhận chữ hoa/thường, dấu gạch nối và khoảng trắng khi dán lại.
Tạo mã mới làm mã cũ hết hiệu lực. Máy chủ chỉ lưu SHA-256 của mã sinh ngẫu nhiên 160 bit.
Không có chức năng xem lại mã cũ từ database hoặc ứng dụng.

Nếu mất cả mật khẩu lẫn mã thì hiện chưa có phương án tự khôi phục qua email/SMS.
Không dùng ngày sinh, số điện thoại công khai hoặc mã `123456` để thay cho mã khôi phục.
Email/số điện thoại chưa được xác minh quyền sở hữu; giao diện ghi rõ điều này.

## Thử theo thứ tự

1. Chạy API trong Visual Studio bằng profile đang dùng. Máy ảo Android debug dùng
   `flutter run` với địa chỉ mặc định `http://10.0.2.2:5006`.
2. Trên app, đăng ký bằng email/số điện thoại chưa dùng; lưu mã được cấp.
3. Vào **Sửa hồ sơ**, sửa tên/điện thoại/năm sinh rồi lưu; đăng nhập cùng tài khoản ở
   phiên khác để kiểm tra dữ liệu. Tên/số liên hệ cập nhật khi tải lại từ máy chủ.
4. Trong **Cài đặt tài khoản**, đổi mật khẩu: phiên cũ bị chặn và giao diện đăng xuất
   sau lần cập nhật nhận HTTP 401. Đăng nhập lại bằng mật khẩu mới.
5. Đăng xuất → **Quên mật khẩu?**, nhập mã đã lưu, đặt mật khẩu khác, lưu mã mới.
   Thử lại mã cũ với yêu cầu mới: phải bị từ chối.
6. Thử nhập sai mã hợp lệ về định dạng 5 lần: luồng khôi phục bị khóa 15 phút;
   tài khoản vẫn có thể đăng nhập bằng mật khẩu đúng. Tạo mã mới sau khi đăng nhập
   sẽ xóa khóa khôi phục. API còn giới hạn yêu cầu theo tài khoản/IP và endpoint.
7. Hai phiên cùng sửa hồ sơ cũ: lần lưu sau bị báo dữ liệu đã thay đổi; tải lại trước khi sửa.
8. Đóng/mở app sau khi tài khoản API mới lưu dữ liệu ở một mục còn cục bộ: app vẫn tải
   được dữ liệu, nhưng không tự đăng nhập API bằng tham chiếu cục bộ.

## API và database

| Endpoint | Quyền và mục đích |
| --- | --- |
| POST `/api/auth/register` | Công khai, chỉ tạo customer; requestId hỗ trợ gửi lại |
| GET `/api/auth/me` | Đọc hồ sơ, phiên bản, trạng thái có mã và quyền hiện tại |
| PUT `/api/auth/profile` | Customer/owner sửa hồ sơ của chính mình bằng revision |
| POST `/api/auth/change-password` | Tài khoản API đã đăng nhập, yêu cầu mật khẩu hiện tại |
| POST `/api/auth/recovery-code` | Tạo/đổi mã của chính mình, cần mật khẩu và revision |
| POST `/api/auth/reset-password` | Công khai, cần mã riêng, requestId, mật khẩu và mã thay thế |

Migration `AccountLifecycle` mở rộng Users: Email, BirthYear, RegisteredAt, Revision,
RecoveryHash, RecoveryFailures, RecoveryLockedUntil, LastResetRequestId, LastResetCodeHash.
Email từ tên đăng nhập cũ được bổ sung khi migration chạy. RegisteredAt của tài khoản cũ
có thể trống; không gán ngày tạo giả. Không đổi khóa chính Users hoặc khóa ngoại của lịch đặt.

Database trên máy hiện tại đã áp dụng migration. Với máy mới dùng
`scripts/Initialize-Database.ps1` trong project API; `schema.sql` đã xuất lại cho SSMS.
Không cần chạy lại SQL trên database đã nâng cấp.

Đổi/khôi phục mật khẩu tăng SecurityVersion; API kiểm tra lại từ database. Các thao tác
tài khoản có khóa giao dịch và kiểm tra phiên bản; một mã chỉ được tiêu thụ thành công
bởi một yêu cầu mới. Token/mật khẩu/bản băm/mã riêng không được trả trong hồ sơ công khai.

Snapshot Flutter chỉ bổ sung `apiPrincipals` gồm ID, vai trò và khóa tham chiếu để các
module còn cục bộ nhận diện chủ dữ liệu. Đây không phải danh sách đăng nhập và không
thay thế phân quyền SQL Server. Mật khẩu và mã khôi phục API không được thêm vào users demo.

## Kiểm tra đã thực hiện

- 36 kiểm tra SQL/API vòng đời tài khoản; 8 kiểm tra đồng thời/chuẩn hóa mã: đạt.
- 49 kiểm tra hồi quy SQL/API nhân viên, quyền, ca làm, điểm danh, thu/hoàn và báo cáo: đạt.
- 90 kiểm thử Flutter tổng hợp mới/hồi quy: đạt; gồm giữ dữ liệu sau khởi động lại,
  không lưu thông tin bí mật API, phiên hết hạn, gửi lại yêu cầu và màn hình 320px chữ gấp đôi.
- Build .NET: 0 lỗi, 0 cảnh báo; model khớp migration.
- Ảnh kiểm tra: `build/previews/account-api-*-large.png`.

Script API: `scripts/Test-AccountApi.ps1 -SqlFixture`, `scripts/Test-AccountRaces.ps1`.
Chạy bằng PowerShell 7; script có thể chờ cửa sổ rate limit. Tùy chọn SQL fixture cần
Windows Authentication vào database local; chỉ tác động các tài khoản kiểm thử riêng,
giữ chúng inactive sau chạy. Không dùng script này để đổi mật khẩu tài khoản người dùng.

## Firebase về sau

ID tài khoản GUID là liên kết chính với dữ liệu nghiệp vụ. Nếu bổ sung Firebase Auth,
liên kết UID của nhà cung cấp với GUID hiện tại và thay lớp xác minh token; không chuyển
đơn đặt sân sang UID mới. Bước này chưa cài Firebase hay yêu cầu bật thanh toán.
Gửi mã khôi phục qua email và xác minh liên hệ thật được để lại theo lựa chọn của người dùng.

Kiểm tra cuối: 15 kiểm thử tài khoản được chạy lại sau chỉnh bố cục và đều đạt;
phân tích tĩnh phần mã/kiểm thử liên quan không còn vấn đề. APK debug android-x64
đã build thành công tại build/app/outputs/flutter-apk/app-debug.apk. Chưa nghiệm thu
đồng thời trên máy ảo và điện thoại thật hoặc build bản ARM trong lượt này.

