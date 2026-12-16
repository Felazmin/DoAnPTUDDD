# Vòng đời phiên Firebase/API — bước 8

Cập nhật 27/11/2026. Áp dụng cho khách hàng, chủ sân, nhân viên và admin. SQL/API vẫn
quản lý tài khoản, quyền và nghiệp vụ. Không cần Firestore hay gói mới cho bước này.

## Hành vi hiện tại

- Đăng nhập SQL hoặc Firebase cấp bearer API có hạn 15 phút và refresh grant riêng cho thiết bị.
- Phiên theo thiết bị có hạn tuyệt đối 7 ngày. Làm mới không kéo dài mốc tuyệt đối này.
- App lưu grant trong flutter_secure_storage, tách khỏi snapshot demo. Không lưu bearer
  API, Firebase ID token hoặc mật khẩu vào snapshot. Refresh token Firebase do SDK quản lý.
- Khi mở lại app, grant được kiểm tra tại server trước khi khôi phục người dùng và quyền.
  Firebase còn phải có đúng người dùng SDK, đúng UID/dự án và ID token còn hợp lệ.
  Không đăng nhập chỉ dựa vào tên/vai trò đã lưu cục bộ, không tạo lại tài khoản khi resume.
- Kiểm tra khi app trở lại foreground và mỗi 5 phút. API làm mới trước khi bearer hết hạn,
  hoặc thử làm mới một lần khi gặp 401 chưa có mã thu hồi. Các yêu cầu đồng thời dùng chung
  một lượt làm mới; không lặp mutation khi gặp timeout/503.
- Refresh bị từ chối hoặc UID thay đổi thì xóa phiên, dữ liệu riêng tư và yêu cầu đăng nhập lại.
  Lỗi mạng/503 giữ grant để thử lại. Khi chưa kiểm tra được phiên lúc mở app, chưa hiện tài khoản.
- Luồng đăng nhập/liên kết SDK không bị tác vụ khôi phục/làm mới chạy chen vào.
- Phản hồi đến muộn không được áp vào tài khoản mới. Riêng biên nhận FCM chỉ có binding ID
  được giữ để thu hồi đăng ký đến muộn, không dùng để hiển thị dữ liệu người dùng cũ.

## Đăng xuất và thu hồi

Đăng xuất thông thường xóa phiên cục bộ, đăng xuất SDK và thu hồi đúng phiên API thiết bị.
Phiên của thiết bị khác vẫn hoạt động. Khi mất mạng, yêu cầu thu hồi được giữ trong hàng
đợi secure storage, thử lại lúc mở app/resume/kiểm tra định kỳ. Thu hồi từ xa cần kết nối;
không thể hủy một thông báo đã được hệ điều hành nhận trước đó.

Trong Bảo mật tài khoản có nút Đăng xuất tất cả thiết bị và hộp xác nhận. API tăng
SecurityVersion, thu hồi các phiên API và đăng ký FCM. Nếu có danh tính Firebase trong
dự án, Admin SDK thu hồi refresh token Firebase. Lỗi kết nối Firebase được báo để thử lại,
không ghi nhận thành công giả. Sau đó phải đăng nhập lại.

SQL kiểm tra trạng thái Active, vai trò, SecurityVersion và chủ sân của nhân viên trên
mỗi yêu cầu. Phiên Firebase được kiểm tra disabled/deleted/TokensValidAfterTimestamp
qua Admin SDK với cache tối đa 60 giây. Vì vậy thay đổi ở Firebase Console có độ trễ
kiểm tra tối đa khoảng 60 giây khi có yêu cầu/kết nối hoạt động; không gọi là tức thời tuyệt đối.
Mỗi lần refresh vẫn xác minh Firebase ID token có kiểm tra thu hồi, đúng UID/dự án/
email xác minh/auth_time của phiên, không nhận role hoặc mã người dùng từ client.
Thay đổi auth_time/phương thức SDK có thể yêu cầu đăng nhập đầy đủ lại thay vì nối vào phiên cũ.

Access token thay đổi khi refresh; grant khôi phục được ràng buộc theo thiết bị và giữ
ổn định đến khi thu hồi/hết 7 ngày để thử lại an toàn nếu mất phản hồi. Đây không phải
refresh token Firebase và không được dùng làm bearer. Database chỉ lưu hash của phần bí mật.

## SignalR và FCM

- SignalR kiểm tra session_id và trạng thái SQL/Firebase trước khi phát sự kiện; thu hồi
  phiên đang dùng sẽ đóng kết nối. Bearer mới được dùng khi nối lại, vẫn giữ nguyên tài khoản.
- FCM đăng ký gắn với session_id. Worker kiểm tra phiên trước khi gửi; phiên bị thu hồi
  hoặc đổi SecurityVersion thì không đủ điều kiện gửi. Đăng xuất vô hiệu hóa binding.
- Migration RebindPushDeviceSessions vô hiệu hóa đăng ký cũ chưa gắn phiên. Giữ nguyên
  tùy chọn bật thông báo; thiết bị tự đăng ký lại khi mở app và đăng nhập phiên mới.
- Thông báo/tap từ binding hoặc tài khoản trước không được mở hồ sơ của tài khoản mới.

## API và mã nguồn

POST /api/auth/session/refresh: grant, thêm Firebase ID token với phiên Firebase.
POST /api/auth/session/logout: thu hồi theo grant, có thể gọi khi bearer đã bị xóa.
POST /api/auth/session/logout-all: yêu cầu bearer hợp lệ, chỉ tác động tài khoản hiện tại.

Backend: Data/ApiSessions.cs, Data/FirebaseIdentityVerifier.cs, Controllers/SessionController.cs;
Data/Realtime.cs, Data/PushWorker.cs, Controllers/PushController.cs.
Flutter: lib/auth/firebase_lifecycle.dart, lib/online/firebase_auth_api.dart,
lib/online/online_api.dart, lib/online/realtime_api.dart, lib/push/push_sync.dart.

Migration DeviceSessionLifecycleStep8 thêm ApiSession và PushDevice.SessionId;
RebindPushDeviceSessions yêu cầu đăng ký FCM cũ gắn lại phiên. Đã áp dụng vào SQL Server.
Các bearer cũ chưa có session_id được giữ tương thích đến khi hết hạn cũ hoặc SecurityVersion
đổi. Hãy khởi động lại app, đăng nhập lại để sử dụng phiên mới; Đăng xuất tất cả sẽ chặn cả phiên cũ.

## Kiểm thử đã thực hiện

- 31 kiểm tra SQL vòng đời phiên, gồm thu hồi FCM theo thiết bị/tất cả, hết hạn 7 ngày,
  actor/role/security version, UID/dự án, Firebase bị thu hồi và lỗi dịch vụ tạm thời.
- Hồi quy SQL: 43 FCM/provider isolation, 13 SignalR và 44 xác thực Firebase đạt.
- 27 kiểm tra HTTP/SignalR thật trên API cổng 5006. Tài khoản fixture riêng được dọn:
  bearer thật được middleware chấp nhận, refresh giữ quyền, logout một thiết bị giữ thiết
  bị khác, logout-all/đổi mật khẩu chặn grant cũ; WebSocket đang mở bị ngắt sau thu hồi.
- Flutter kiểm tra secure vault, gộp refresh đồng thời, phản hồi đến muộn, khôi phục bốn
  vai trò, lỗi mạng, thu hồi, hàng đợi logout mất mạng, FCM và các luồng tài khoản trước.
- Verifier/token source/provider giả chỉ nằm trong kiểm thử, không thay verifier thật trong app/API.

Lệnh kiểm thử API (Development):
 dotnet run --project SportMatchAPI.csproj --no-launch-profile -- --test-session-lifecycle=true
 ./scripts/Test-SessionLifecycle.ps1 -BaseUrl http://127.0.0.1:5006
Flutter: flutter test test/session_lifecycle_test.dart test/push_test.dart test/realtime_report_test.dart

## Người dùng tự thử trên thiết bị

1. Chạy API profile lan-demo, chạy app mới; đăng nhập bằng Google/Email Firebase đã xác minh.
2. Đóng hẳn app, mở lại: khi có mạng phải khôi phục đúng hồ sơ, lịch sử và vai trò.
3. Tắt mạng rồi mở app: không giả nhận một tài khoản là đã xác thực; bật mạng lại và
   đưa app về foreground để thử lại. Đăng xuất lúc mất mạng rồi mở lại khi có mạng để thu hồi.
4. Dùng hai thiết bị: đăng xuất một máy, máy kia còn dùng được. Chọn Đăng xuất tất cả:
   cả hai phải yêu cầu đăng nhập lại, SignalR dừng và không gửi FCM mới cho phiên cũ.
5. Trên tài khoản thử của bạn, đổi/reset mật khẩu Firebase hoặc disable/revoke trong Console;
   app phải yêu cầu đăng nhập lại sau lần kiểm tra tương ứng. Không thử trên tài khoản quan trọng.
6. Đổi từ tài khoản A sang B, kiểm tra tin nhắn/thông báo/lịch đặt không lẫn nhau.

Chưa thao tác Google thật, nhận thư thật, thu hồi Firebase thật hoặc thử hai thiết bị ở lượt
này, theo lựa chọn để người dùng tự thử sau. Kiểm thử SQL giả lập không thay cho các ca này.

Tham khảo chính thức: https://firebase.google.com/docs/auth/admin/manage-sessions .

## Kết quả chốt

139 ca Flutter khác nhau được chọn đều đạt, gồm 15 ca lifecycle mới, ca FCM trả lỗi muộn
và hồi quy đăng nhập/liên kết/chuyển tài khoản, quyền, API, SignalR, FCM. Không tính lặp
các lượt chạy kiểm thử. Flutter analyze không lỗi/cảnh báo. API Debug/AuthTest build
không lỗi/cảnh báo; database ready, không có thay đổi mô hình thiếu migration.

Lưu ý phạm vi tài khoản: mật khẩu SQL cũ vẫn được giữ theo bước 7 trong giai đoạn kiểm
thử. Đổi/reset mật khẩu Firebase không đổi mật khẩu SQL hoặc thu hồi phiên đăng nhập
thuần SQL. Muốn chặn đồng thời các phiên API của tài khoản, dùng Đăng xuất tất cả thiết bị.
Việc ngừng cách đăng nhập SQL cũ sẽ được chốt sau khi nghiệm thu đăng nhập Firebase thật.
