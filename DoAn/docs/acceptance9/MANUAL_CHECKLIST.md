# Các ca người dùng cần xác nhận — Firebase Authentication bước 9

Các ca dưới đây chưa được kết luận đạt trong lần nghiệm thu tự động ngày 27/11/2026. Không cần đưa mật khẩu Google, mã khôi phục hoặc service-account key cho người khác.

| Mã | Cách thực hiện | Kết quả cần đạt |
|---|---|---|
| M01 | Tại màn hình đăng nhập, bấm Google, thử Hủy; sau đó chọn tài khoản và đăng nhập thật. Đăng xuất rồi thử lại. | Hủy không tạo phiên; đúng hồ sơ; tài khoản trùng email được hướng dẫn liên kết, không tự gộp. |
| M02 | Dùng email riêng để đăng ký Email Firebase. Thử đăng nhập trước khi xác minh, mở thư/Spam xác minh rồi đăng nhập lại. Thử Quên mật khẩu và thư đặt lại. | Trước xác minh chưa cấp phiên nghiệp vụ; sau xác minh đăng nhập được; mật khẩu mới dùng được. |
| M03 | Dùng một tài khoản SQL có lịch sử: Bảo mật tài khoản → Chuyển sang Email Firebase hoặc Liên kết Google. Đăng nhập lại theo vai trò đó. | SQL ID, đơn, lịch sử và quyền giữ nguyên. Đổi mật khẩu Firebase không đồng nghĩa đổi mật khẩu SQL cũ đang được giữ khi kiểm thử. |
| M04 | Đăng nhập A, đóng/mở app, tắt/bật mạng; đăng xuất khi mất mạng, bật lại; sau đó đăng nhập B. | Khôi phục được kiểm tra server, hàng đợi thu hồi được gửi lại; không lẫn dữ liệu hay thông báo A sang B. |
| M05 | Cho máy ảo và điện thoại dùng cùng API/database. Khách đặt sân, chủ sân mở lịch; thử cùng khung giờ từ hai máy, nhắn tin đúng hội thoại. | Máy kia cập nhật; không có hai đơn chiếm cùng chỗ; chat đúng người. SignalR cần có mạng và quyền phù hợp. |
| M06 | Bật quyền thông báo trên Android và đăng ký thiết bị. Gửi thử FCM khi app mở, chạy nền, rồi đóng hẳn; bấm thông báo. | Nhận đúng tài khoản; mở đúng chi tiết được phép; không dùng Force stop để thay cho tình huống vuốt app khỏi đa nhiệm. |
| M07 | Hai máy đăng nhập cùng tài khoản: đăng xuất một máy, rồi thử đăng xuất tất cả. Với tài khoản Firebase thử nghiệm, thử thu hồi/khóa trên Console. | Logout riêng không làm mất phiên máy kia; logout-all chặn các phiên cũ. Trạng thái Firebase có cache tối đa 60 giây, không hứa cập nhật tức thì tuyệt đối. |
| M08 | Build APK với API_BASE_URL là IP LAN máy chạy API. Cài trên điện thoại và thử quyền thông báo, ảnh hoặc micro tại chức năng sử dụng. | Cài/chạy được và gọi API thật; không dùng 10.0.2.2 trên điện thoại thật. |

Ghi mỗi kết quả: mã ca, thiết bị/Android, URL API, tài khoản thử (không ghi mật khẩu), ngày thử, Đạt/Chưa đạt, ảnh/video và lỗi quan sát. Có thể gửi lỗi cho mình để sửa tiếp.

## Chuẩn bị M05 và M08

1. Visual Studio: chọn profile `lan-demo`, chạy API cổng 5006. Giữ SQL Server và API đang chạy.
2. Máy tính và điện thoại cần truy cập được nhau; Wi-Fi trường có thể chặn thiết bị ngang hàng. Có thể dùng điểm phát Wi-Fi điện thoại cho máy tính.
3. Dùng `ipconfig` tìm IPv4 của kết nối đang dùng. Trên điện thoại mở `http://IP_MAY_TINH:5006/health/database`; phải trả trạng thái sẵn sàng. Nếu chưa được, kiểm tra binding, mạng và quy tắc firewall cổng 5006 trên mạng riêng; không tắt toàn bộ firewall.
4. Thay `IP_MAY_TINH` trong lệnh sau bằng IP thật, không gõ nguyên chỗ giữ chỗ:

```bash
flutter build apk --debug --dart-define=API_BASE_URL=http://IP_MAY_TINH:5006
```

Hoặc chọn thiết bị rồi chạy `flutter run -d ID_THIET_BI --dart-define=API_BASE_URL=http://IP_MAY_TINH:5006`. Máy ảo có thể dùng URL mặc định 10.0.2.2; cả hai vẫn ghi cùng database nếu cùng trỏ API máy tính.

APK bàn giao ở bước này là debug, không phải bản phát hành cửa hàng. HTTP dùng trong mạng demo, không phải cấu hình triển khai công khai.
