# Bước 5 — Thanh toán chuyển khoản cho lịch đặt sân

Ngày hoàn thành: 28/11/2026.

## Cách sử dụng

1. Dừng và chạy lại API bằng profile `lan-demo` trong Visual Studio để dùng mã backend mới. Migration `BookingTransferPayments` đã được áp dụng vào SportMatchDb trên máy này.
2. Chạy lại/hot restart Flutter với API_BASE_URL phù hợp từng thiết bị như trước. Không có gói native hoặc dịch vụ Firebase trả phí mới.
3. Chủ sân → Tài khoản → Tài khoản nhận thanh toán: nhập ngân hàng, tên chủ tài khoản, số tài khoản và bật cho phép chuyển khoản. Không có ngân hàng mẫu được nạp vào database đang dùng.
4. Khách → Đặt sân → màn xác nhận hiện có: chọn Thanh toán tại sân hoặc Chuyển khoản. Nếu chưa có ngân hàng được bật, lựa chọn chuyển khoản bị vô hiệu hóa.
5. Chọn chuyển khoản: sau khi tạo lịch, mở chi tiết lịch để lấy đúng số tiền, tài khoản và nội dung riêng theo mã lịch; sau khi chuyển tiền, gửi một ảnh JPG/PNG tối đa 5 MB. Ảnh được gửi trực tiếp khi chọn tệp từ nút Gửi minh chứng.
6. Chủ sân hoặc nhân viên có quyền `onsite` mở lịch tương ứng, xem ảnh, kiểm tra giao dịch thực nhận, rồi xác nhận đã nhận đủ tiền hoặc ghi lý do yêu cầu bổ sung. Khách có thể gửi lại sau khi bị từ chối.

Chọn thanh toán tại sân không có bước gửi minh chứng; người có quyền ghi nhận đã thu sau khi thực nhận tiền. Lịch cũ không có bản ghi chuyển khoản tiếp tục được hiểu là thanh toán tại sân.

## Quy tắc đã triển khai

- Gửi ảnh chỉ chuyển sang chờ kiểm tra, không tự ghi nhận đã trả tiền hoặc tăng doanh thu.
- Xác nhận chuyển khoản cập nhật PaidAt/PaidBy giống nguồn doanh thu và hoàn tiền đang dùng; API thu tiền mặt không xử lý lịch chuyển khoản.
- Ngân hàng được chụp lại theo từng lịch lúc đặt. Đổi ngân hàng sau đó không âm thầm thay thông tin của lịch cũ. Giá và phiên bản ngân hàng được kiểm tra lại khi tạo lịch.
- Mỗi lịch tối đa 10 lần gửi minh chứng; chỉ nhận ảnh có nội dung JPG/PNG hợp lệ. Không có đường dẫn tải công khai.
- Chủ lịch, chủ sân tương ứng và nhân viên được cấp quyền thu tiền tại cơ sở đó mới được đọc ảnh. Nhân viên chỉ xem lịch không được xem ảnh/ngân hàng hoặc duyệt chuyển khoản.
- Rowversion, khóa giao dịch và mã yêu cầu bảo vệ thao tác gửi/duyệt. Khi chưa biết kết quả do mất mạng, UI giữ nguyên mã và nội dung để thử lại, tránh gửi hoặc xác nhận trùng.
- Có SignalR trên thay đổi lịch và thông báo cho khách/chủ sân; chính sách đọc dữ liệu theo phiên vẫn được giữ.
- Thời điểm nhận minh chứng và duyệt: trước khi kết thúc giờ đặt, khi chưa thanh toán/hủy và không có yêu cầu hủy đang chờ. Chưa thêm chính sách tự hủy sau 15 phút cho lịch sân; quy tắc tự hủy vé social hiện có được giữ riêng.
- Khi ảnh đang chờ kiểm tra, khách cần chờ kết quả thanh toán hoặc liên hệ chủ sân trước khi yêu cầu hủy, tránh xác nhận hủy/hoàn 0 đồng trong lúc tiền chuyển khoản chưa đối chiếu.
- Phương thức được chọn lúc tạo lịch, chưa có chức năng tự đổi phương thức sau khi tạo. Chưa tích hợp QR ngân hàng hay đối soát ngân hàng tự động.

## Lưu trữ và vận hành

Bốn bảng mới: OwnerBankAccount, BookingTransfer, BookingProof, BookingPaymentAction. Các bảng và lịch cũ không bị sửa cấu trúc trong migration này. File ảnh lưu riêng trong `App_Data/booking-proofs`, hoặc đường dẫn cấu hình `BookingPayments:ProofRoot`; phải sao lưu thư mục này cùng SQL. Thư mục `App_Data/` đã nằm trong gitignore.

Backend có migration EF và script SSMS tương ứng trong `scripts/BookingTransferPayments.sql`. Trên máy hiện tại migration đã áp dụng; không cần tạo lại database hay chạy seeding.

## Kiểm thử

- 43 kiểm tra HTTP đạt trên database riêng: khai báo ngân hàng, snapshot, quote cũ, sở hữu lịch, quyền nhân viên, ảnh riêng tư, từ chối/gửi lại, idempotency, chống thu tiền hai lần, thông báo và doanh thu.
- 42 kiểm thử Flutter đạt, gồm 8 ca mới và hồi quy checkout cũ, hủy/hoàn, nhân viên. Đã kiểm tra chữ thường và cỡ chữ 200% ở màn xác nhận/duyệt.
- 27 ca hồi quy bổ sung đạt sau khi sửa nhãn thống kê và quyền nhân viên (có trùng một số ca nhân viên với nhóm 42; không coi là 69 ca khác nhau).
- C# build đạt 0 lỗi, 0 cảnh báo. Kết quả phân tích Dart được ghi trong `build/role_actions_tmp/step5-final-analyze.log`.
- Chưa build/cài APK mới do tài nguyên ổ C thấp. Chưa thay thế thử nghiệm hai thiết bị thật của người dùng.

Chạy kiểm tra HTTP bằng `scripts/Run-IsolatedBookingPaymentTests.ps1` của API. Script chỉ nhận tên database có tiền tố riêng, truyền kết nối rõ ràng và kiểm tra tên database lúc API khởi động. Script không xóa database; database thử được giữ lại để xem xét. Không chạy script HTTP trực tiếp trên dữ liệu nghiệp vụ. Cần quyền tạo database Windows/SQL trên máy phát triển và ảnh fixture tại đường dẫn dự án Flutter hiện tại.

## Sự cố dữ liệu và phục hồi trong phiên này

Một phiên bản đầu của harness kiểm thử đã trỏ nhầm kết nối và chạy lệnh xóa SportMatchDb. Nguyên nhân: PowerShell xem DbConnectionStringBuilder như IDictionary; gán `.ConnectionString` đã tạo khóa dictionary mang tên ConnectionString, nên chuỗi đọc lại vẫn là database gốc, trong khi biến tên database thử không phản ánh kết nối thật. Kiểm tra dựa trên biến tên không ngăn được lỗi đó.

Đã báo người dùng và nhận đồng ý phục hồi. SportMatchDb được khôi phục từ bản sao lưu hợp lệ lúc **13:14 ngày 27/11/2026**, file `D:\PTUDDD\SportMatch_Backups\acceptance9_20261127_51f6cdde\SportMatchDb.bak`. DBCC CHECKDB sau phục hồi không báo lỗi; có 82 tài khoản, 97 lịch đặt và 58 cơ sở. Dữ liệu thay đổi sau thời điểm sao lưu có thể đã mất; không khẳng định phục hồi đầy đủ tới trước sự cố. Mã nguồn Flutter/API và cấu hình Firebase không được phục hồi lùi theo database.

Đã bỏ hoàn toàn lệnh xóa database khỏi harness, dùng chuỗi kết nối thử rõ ràng với Windows Authentication, thêm chặn sai database lúc khởi động API và chặn cổng thử đang được dùng. Lượt 43 kiểm tra thành công chạy trên `SportMatchPaymentChecks_fd03fcb162fe421b9f56d97c739302a0`; đối chiếu SportMatchDb sau thử vẫn 82/97/58. Database thử này được giữ nguyên, không tự dọn.

Trước khi áp dụng migration vào database được phục hồi, đã tạo và xác minh thêm bản sao lưu: `D:\PTUDDD\SportMatch_Backups\SportMatch_Before_BookingTransfer_20261128_032bde966959450f9ce42dee43cc40bb.bak`. Sau migration, số lượng vẫn 82/97/58; ngân hàng thực tế chưa được cấu hình. Cần người dùng xem lại các lịch, tài khoản hoặc liên kết được tạo sau thời điểm sao lưu cũ trước khi tiếp tục kiểm thử nghiệp vụ.

Kiểm tra mã cuối: phân tích 13 tệp Flutter thay đổi đạt No issues found; git diff --check đạt. Hai script PowerShell đã kiểm tra cú pháp không có lỗi và harness không chứa lệnh database drop.

