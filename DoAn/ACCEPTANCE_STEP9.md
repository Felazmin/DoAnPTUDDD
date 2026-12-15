# Firebase Authentication — bước 9: nghiệm thu kỹ thuật

Ngày chốt: 27/11/2026. Đây là bước 9 trong lộ trình Authentication, khác “bước 9 báo cáo và SignalR” của lộ trình API cũ.

## Kết quả đã thực hiện

| Kiểm tra | Kết quả |
|---|---|
| Flutter toàn bộ | **1.592 đạt, 0 lỗi, 1 ca live bỏ qua theo cấu hình** |
| HTTP nghiệp vụ | **354 đạt**: nhân viên 49, xét sân 43, social 68, giải đấu 101, giao tiếp 28, báo cáo/SignalR 29, tài khoản 36 |
| HTTP phiên thiết bị và Firebase | **41 đạt**: phiên/SignalR 27, Firebase/đăng nhập cũ 14 |
| SQL | **244 đạt**, 7 bộ kiểm tra dữ liệu, quyền, phiên và Firebase |
| Backup SQL | COPY_ONLY/CHECKSUM, VERIFYONLY đạt; đã khôi phục thử vào database tạm, xác nhận 23 migration và schema/dữ liệu, rồi dọn database tạm |

Không cộng các con số trên thành số kịch bản người dùng độc lập: một bộ có nhiều assertion. HTTP dùng API thật và có kiểm tra WebSocket thật; kiểm thử Firebase SQL dùng verifier giả để kiểm tra logic, chưa thay cho đăng nhập Google/email thật.

Lượt Flutter đầu có 14 lỗi do kịch bản đi theo màn hình/nút/lọc cũ. Đã cập nhật theo UI hiện có và chạy lại toàn bộ. Quá trình đó phát hiện và sửa lỗi chữ tên sân/môn thể thao tràn chiều cao hàng lịch chủ sân. Thêm định danh/tooltip cho nút sự kiện có sẵn giúp người dùng và kiểm thử nhận biết đúng tác vụ; không tạo luồng mới.

Các nhóm được kiểm tra: phân quyền bốn vai trò, cách ly dữ liệu, CRUD/validation, đặt sân, lịch/giá, social và hoàn/hủy, giải đấu, nhân viên/ca, báo cáo, chat/SignalR, tài khoản, liên kết Firebase và vòng đời phiên. Không có chuyển khoản thật, tài khoản Google thật hay email thật được dùng trong lượt tự động.

## Tài liệu và bàn giao

- [Kết quả máy đọc được](docs/acceptance9/results.json).
- [Hướng dẫn chạy và trình bày](docs/acceptance9/DEMO_RUNBOOK.md).
- [M01–M08: phần người dùng cần làm](docs/acceptance9/MANUAL_CHECKLIST.md).
- [Sơ đồ kiến trúc chỉnh sửa bằng draw.io](docs/acceptance9/architecture.drawio): mở diagrams.net → File → Open from → Device; đây là file, không phải link chia sẻ đã đăng tải.
- Word bổ sung: `Tài liệu đồ án/SportMatch_Nghiem_thu_buoc_9.docx`; A4 dọc, Times New Roman. Báo cáo Word/PPT gốc được giữ nguyên.

## Giới hạn nghiệm thu

Google, thư xác minh/đặt lại mật khẩu, chuyển tài khoản Firebase thật, FCM nền/đóng app, cold start, máy ảo cùng điện thoại và APK với URL LAN còn cần M01–M08. Không ghi những ca này là đã đạt.

Mật khẩu SQL cũ vẫn được giữ để chuyển đổi có kiểm soát; chưa loại bỏ lối đăng nhập cũ. Kiểm tra thu hồi Firebase có cache tối đa 60 giây. Xác nhận thanh toán vẫn dựa vào chứng từ/quyền, chưa tự đối soát ngân hàng.

Không cần thêm dịch vụ Firebase trả phí để hoàn tất các ca hiện tại; không bật thêm sản phẩm hay đổi gói trong bước này.

## Bản build và bản sao lưu

`flutter analyze --no-pub`: **No issues found**. APK debug build thành công, kiểm tra ZIP/CRC đạt và có đủ `armeabi-v7a`, `arm64-v8a`, `x86_64`. File: `build/app/outputs/flutter-apk/app-debug.apk`. Chưa cài/chạy APK mới trên điện thoại; cần build lại với URL LAN khi thử máy thật. SHA256 và kích thước trong `docs/acceptance9/results.json`.

Backup cục bộ: `D:\PTUDDD\SportMatch_Backups\acceptance9_20261127_51f6cdde`. Gồm SQL COPY_ONLY đã xác minh/khôi phục thử và 160 tệp uploads (ảnh/chứng từ). Manifest SHA256 ở thư mục đó và `docs/acceptance9/backup-location.json`. Đây là dữ liệu riêng, không đưa backup lên GitHub. Mật khẩu SQL và khóa service account không nằm trong gói mã nguồn; cần cấu hình riêng khi chuyển máy.

Nhật ký gốc nằm tại `build/role_actions_tmp/acceptance9-flutter-final.log` và API `.tmp/acceptance9-*.log` trên máy này. Kết quả tổng hợp đã đưa vào tài liệu; không đưa token hay credentials vào tài liệu bàn giao.

Bộ bàn giao cùng thư mục backup có source.zip (Flutter + API, khoảng 30 MB) và BAN_GIAO.txt. Chữ ký APK v2 đã xác minh hợp lệ. Manifest/SHA256 của source và backup nằm ngoài gói tại docs/acceptance9/handoff.json và thư mục backup. Đã rà trực quan 5 trang Word cùng sơ đồ PNG; file draw.io giữ nhãn và đường nối có thể chỉnh sửa.
