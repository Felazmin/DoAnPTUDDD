# Chạy demo SportMatch — nghiệm thu bước 9

## Khởi động

- API: `D:\PTUDDD\apiSportMatch\SportMatchAPI`; mở bằng Visual Studio, chọn `lan-demo`. Kiểm tra `http://localhost:5006/health/database` trả ready.
- Flutter: `D:\PTUDDD\test_do_an`; dùng `flutter run` cho máy ảo Android. Debug Android mặc định gọi `http://10.0.2.2:5006`; máy thật cần URL LAN theo MANUAL_CHECKLIST.md.
- Cần giữ SQL Server và API chạy trong lúc demo; Firebase/Google/FCM cần Internet. Lỗi mạng không nên được trình bày thành dữ liệu đồng bộ thành công.

## Tài khoản

Mật khẩu khởi tạo `Demo1234`; tài khoản đã đổi phải dùng mật khẩu đã đổi.

| Vai trò | Định danh |
|---|---|
| Khách hàng | demo@nvh.vn |
| Chủ sân | owner@nvh.demo |
| Admin | admin@nvh.demo |
| Nhân viên | 0909000001 / 0909000002 / 0909000003 |

Quyền nhân viên khác nhau: dùng chức năng được chủ sân cấp, không mặc định mọi nhân viên đều được thu/hoàn. Dùng sân đã có trong API và đúng phạm vi tài khoản; một địa điểm OSM có nút xem chi tiết chưa chắc nhận đặt sân.

## Thứ tự trình bày

1. Người 1: bài toán, tìm sân, xem giá/khung giờ, đặt sân, lịch sử. Giải thích địa điểm OSM khác sân đã được duyệt và cho đặt trực tuyến.
2. Người 2: chủ sân xem đơn, cấu hình giá/lịch, cấp quyền và phân ca; nhân viên điểm danh/thu trong đúng phạm vi. Dùng một ca đang hợp lệ; không đổi giờ hệ thống để giả lập.
3. Người 3: Admin duyệt sửa hồ sơ; báo cáo; API kiểm tra quyền và SQL lưu dữ liệu. Giải thích Firebase xác thực, phiên SportMatch, SignalR và FCM. Mở kết quả kiểm thử và nói rõ các ca thật chưa nghiệm thu.

Có thể minh họa thêm social tự hủy sau 15 phút chưa gửi chứng từ và trả chỗ; dùng bằng chứng kiểm thử thời gian đã có, không cần để hội đồng chờ 15 phút.

## Thư mục code để giải thích

| Nội dung | Vị trí |
|---|---|
| Màn hình khách hàng | lib/screens/home_screen.dart, customer_venue_detail_screen.dart, customer_checkout_screen.dart |
| Màn hình và dịch vụ API | lib/online/; các màn hình chủ sân, nhân viên, Admin trong lib/screens/ |
| Firebase và lưu phiên | lib/auth/firebase_*; lib/auth/session_store.dart; lib/push/ |
| ASP.NET Core và SQL | API/Controllers/, Contracts/, Data/, Data/Migrations/, schema.sql |
| Kiểm thử | Flutter/test/, integration_test/ và API/scripts/ |

## Kiểm thử lại

Flutter: `flutter analyze --no-pub`, rồi `flutter test --no-pub --concurrency=4`.
API: dùng PowerShell 7 chạy `scripts/Test-AcceptanceStep9.ps1` khi API Development và SQL cục bộ đã sẵn sàng. Các script tạo fixture và một số fixture được giữ bất hoạt để bảo toàn nhật ký. Chạy trên database demo, không tự chạy trên hệ thống sản xuất.

Các bộ SQL riêng được chạy bằng công tắc `--test-*` sẵn có; xem tài liệu API/FIREBASE_AUTH/SESSION_LIFECYCLE. Chúng chứng minh logic dữ liệu, không chứng minh Google hay thư thật đã hoạt động.
