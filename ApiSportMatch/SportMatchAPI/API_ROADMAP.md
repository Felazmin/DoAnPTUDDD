# Lộ trình API SportMatch

Lộ trình tiếp theo đã thống nhất, cập nhật 26/11/2026. API ASP.NET Core + SQL Server là
nguồn dữ liệu nghiệp vụ; phần thử máy ảo cùng điện thoại thật do người dùng thực hiện sau.

| Bước | Nội dung | Trạng thái |
|---|---|---|
| 1 | Đăng ký, hồ sơ, đổi/khôi phục mật khẩu | Đã nối API — ACCOUNT_API.md |
| 2 | Avatar, ảnh sân, giấy tờ riêng tư | Đã nối API — MEDIA_API.md |
| 3 | Hồ sơ cơ sở, chủ sân gửi/admin xét, khóa cơ sở/tài khoản | Đã nối API — VENUE_REVIEW_API.md |
| 4 | Xin/duyệt đổi thời gian ca, chấm công vào/ra | Đã nối API — STAFF_SHIFT_WORK_API.md |
| 5 | Social: sự kiện, số vé, mua vé, hết hạn 15 phút, hủy/hoàn | Đã nối API — SOCIAL_API.md |
| 6 | Giải đấu: đăng ký, giới hạn, lịch và kết quả | Đã nối API — TOURNAMENT_API.md |
| 7 | Đánh giá, cộng đồng, hỗ trợ và kiểm duyệt | Đã nối API — ENGAGEMENT_API.md |
| 8 | Chat, yêu thích, lịch sử thông báo/đã đọc | Đã nối API — COMMUNICATION_API.md |
| 9 | Báo cáo tổng hợp, SignalR cho cập nhật trực tiếp | Đã tích hợp và kiểm thử — REPORTS_REALTIME_API.md |
| 10 | Firebase Cloud Messaging miễn phí cho Android | Đã nhận FCM thật trên máy ảo foreground; còn thử nền/điện thoại — FIREBASE_PUSH.md |
| 11 | Kiểm thử xuyên suốt, APK điện thoại, sao lưu, Word/sơ đồ/kịch bản demo | Chốt sau các nghiệp vụ cần chọn |

Đây là lộ trình mới sau phần đặt sân/nhân viên/phân ca cơ bản, khác cách đánh số bước cũ
trong ONLINE_BOOKING.md. Phiên API và phân quyền SQL được giữ khi bổ sung Firebase Authentication theo yêu cầu riêng.
Mỗi bước phải có database/API, giao diện hiện có, phân quyền/validation và kiểm thử.


## Bổ sung Firebase Authentication

Theo yêu cầu riêng sau FCM, đã thực hiện bước 1–4 của lộ trình Authentication:
SDK/cấu hình, liên kết UID trong SQL, API xác minh Firebase và Google ở giao diện
đăng nhập/đăng ký. Giữ phiên SportMatch và quyền trong SQL; người dùng tự thử Google
thật sau. Xem FIREBASE_AUTH.md. Bước tiếp theo là liên kết tài khoản cũ có xác minh;
Email/Password Firebase và hoàn thiện vòng đời phiên nằm ở các bước sau.
