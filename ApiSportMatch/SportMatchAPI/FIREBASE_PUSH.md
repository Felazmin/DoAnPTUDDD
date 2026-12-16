# Bước 10 — Thông báo đẩy Firebase cho SportMatch

Cập nhật 26/11/2026. Đã cấu hình dự án Firebase và kiểm thử nhận FCM thật trên
máy ảo Android có Google Play services. Đã đạt luồng foreground: đăng ký thiết bị,
API/SQL xếp hàng, FCM gửi thật, Android hiển thị, chi tiết riêng tư và trạng thái đã đọc.
Chưa nghiệm thu chạy nền/khởi động từ thông báo trên điện thoại thật hoặc hai thiết bị.

## Phạm vi đã làm

- Dùng Firebase Cloud Messaging (FCM) để chuyển thông báo đến Android khi app ở nền.
  Đăng nhập, phân quyền, dữ liệu đặt sân và dữ liệu các vai trò vẫn dùng API + SQL Server.
- Lịch sử thông báo bước 8 là nguồn dữ liệu chính. Khi thêm một thông báo nghiệp vụ,
  API thêm việc gửi cho các thiết bị đã đồng ý trong cùng giao dịch SQL. Không phát lại
  toàn bộ lịch sử cũ khi bật tính năng.
- Áp dụng cho người nhận thuộc cả bốn vai trò: khách hàng, chủ sân, nhân viên, admin.
  Các sự kiện đã sinh lịch sử ở bước 8 như lịch đặt/thanh toán, social, giải đấu, ca làm,
  chat, hỗ trợ và kiểm duyệt sẽ đi qua cùng hàng đợi.
- Cài đặt bật/tắt theo tài khoản, đăng ký riêng từng thiết bị, tự cập nhật đích gửi khi
  Firebase thay đổi. Mặc định tắt; chỉ hỏi quyền hệ điều hành khi người dùng chủ động bật.
- Đăng xuất thu hồi binding của thiết bị; đổi tài khoản không nhận chi tiết của người
  trước. Thu hồi lỗi mạng được ghi vào secure storage để thử lại. Một yêu cầu đăng xuất
  cũ đến trễ không thể vô hiệu hóa binding mới.
- Ngoài màn hình khóa chỉ có lời nhắc chung. Bấm vào sẽ kiểm tra phiên đăng nhập rồi
  đọc thông báo riêng từ API; API kiểm tra người nhận. URL bất kỳ trong payload không
  được dùng để điều hướng. Thông báo đã xóa/không có quyền không quay về dữ liệu demo.
- Worker SQL có lease, thử lại có giới hạn, TTL 10 phút, bỏ thông báo đã đọc/xóa,
  tài khoản khóa/đổi phiên bảo mật, thiết bị đổi chủ, nhắc lịch đã hủy hoặc đã điểm danh.
  `sent` nghĩa là nhà cung cấp đã nhận yêu cầu, không khẳng định điện thoại đã hiển thị.

## Tạo Firebase miễn phí theo thứ tự

1. Mở [Firebase Console](https://console.firebase.google.com/), chọn **Create a project**,
   đặt tên SportMatch và ghi lại **Project ID**. Giữ gói **Spark**, có thể tắt Google
   Analytics cho bản đồ án này. FCM là sản phẩm không tính phí; không cần Cloud Functions,
   Firestore, Firebase Authentication hay nâng cấp Blaze cho phương án hiện tại.
   [Bảng giá chính thức](https://firebase.google.com/pricing).
2. Trong dự án chọn thêm ứng dụng **Android**. Nhập chính xác package:
   `com.example.test_do_an`. Tải **google-services.json**. Đây là cấu hình ứng dụng
   Android, khác với khóa service account ở bước kế tiếp.
3. Vào **Project settings → Service accounts → Firebase Admin SDK → Generate new private key**.
   Tải JSON về máy chạy API. Khóa này chỉ đặt ở server, không đặt vào assets/Flutter,
   không gửi vào chat. Kiểm tra **Project settings → Cloud Messaging**, Firebase Cloud
   Messaging API (V1) phải được bật cho cùng dự án.
4. Mở **PowerShell** trong thư mục API và chạy công cụ đã thêm. Thay Project ID và hai
   đường dẫn tải về bằng giá trị thật; không dán nội dung khóa:

   ```powershell
   .\scripts\Configure-Fcm.ps1 -ProjectId "project-id-cua-ban" -ServiceAccountPath "C:\duong-dan\service-account.json" -AndroidConfigPath "C:\duong-dan\google-services.json"
   ```

   Công cụ kiểm tra cùng project/package, chép khóa server vào
   `D:\PTUDDD\apiSportMatch\SportMatchAPI\App_Data\firebase-service-account.json`,
   chép cấu hình Android vào `D:\PTUDDD\test_do_an\android\app\google-services.json`,
   rồi thêm `Push` vào appsettings.json đang được gitignore của API. Không sửa connection
   string hiện có. Nếu đã có `Push:*` trong User Secrets hoặc biến môi trường, cần cập
   nhật chúng cho cùng dự án vì chúng có thể ghi đè appsettings.
5. Dừng rồi chạy lại API bằng profile **lan-demo**. Build/chạy lại app bằng `flutter run`
   cho máy ảo. Điện thoại thật dùng `--dart-define=API_BASE_URL=http://IP-MAY-TINH:5006`
   theo hướng dẫn mạng LAN trước đó. Firebase cần Internet; API vẫn phải đang chạy và
   điện thoại phải truy cập được API. Không chỉ hot reload sau khi thêm JSON.
6. Đăng nhập trong app → mở chuông **Thông báo** → thẻ **Thông báo đẩy** → bật
   **Nhận trên các thiết bị đã đăng ký** → cho phép quyền thông báo → kiểm tra dòng
   **Thiết bị đã đăng ký nhận thông báo** → bấm **Gửi thông báo thử**.
   Nút chỉ xếp hàng một thông báo của chính tài khoản; chờ nhận thật mới tính là đạt.

Hướng dẫn [Flutter/FCM chính thức](https://firebase.google.com/docs/cloud-messaging/flutter/get-started).
Phiên bản hiện tại dùng `register()`/`onRegistered`, FID và HTTP v1 trường `fid`,
theo [đặc tả gửi tin](https://firebase.google.com/docs/reference/fcm/rest/v1/projects.messages).
Trong bảng SQL, tên cột `TokenHash/TokenCipher` và trường API `token` là tên lưu trữ
nội bộ cho đích gửi FID; đây không phải bearer đăng nhập SportMatch.

## Cách thử sau khi cấu hình

| Tình huống | Kết quả cần quan sát |
|---|---|
| Đang mở app, gửi thông báo thử | Một thông báo chung; bấm vào đọc chi tiết từ API |
| Bấm Home để app ở nền, gửi từ thiết bị thứ hai cùng tài khoản | Android hiện thông báo; mở đúng tài khoản/chi tiết |
| App đóng bình thường, bấm thông báo rồi đăng nhập đúng người | Sau đăng nhập mở được chi tiết có quyền |
| Đăng xuất A, đăng nhập B rồi bấm thông báo cũ của A | Không hiện nội dung của A |
| Tắt nhận trên một thiết bị, phát sinh nghiệp vụ mới | Tắt theo tài khoản, các thiết bị không được xếp hàng mới |
| Chủ sân phân ca/khách đặt hoặc gửi tin nhắn cho tài khoản đang ở nền | Người nhận đã bật push nhận thông báo từ lịch sử nghiệp vụ |
| Tắt API, tạo thông báo thử hoặc phát sinh nghiệp vụ | Không được báo đã nhận thành công; cần API hoạt động |

Máy ảo cần image Google APIs/Google Play. Android 13+ cần quyền thông báo.
Nếu **Force stop/Buộc dừng** app trong cài đặt Android, phải mở lại app trước khi thử
nhận; đây khác việc bấm Home. Máy mất mạng, tiết kiệm pin hoặc hệ điều hành có thể
làm chậm thông báo. Thông báo đang bay đến nhà cung cấp trước lúc tắt/đăng xuất không
thể thu hồi tuyệt đối; nội dung chung và kiểm tra quyền tại API bảo vệ chi tiết.
[Vòng đời nhận tin](https://firebase.google.com/docs/cloud-messaging/flutter/receive-messages).

## Mã nguồn và dữ liệu

- Flutter: `lib/push/`, `lib/online/push_api.dart`, khởi tạo tại `lib/main.dart`.
  Lối vào dùng hộp thư thông báo hiện có trong `lib/online/communication_views.dart`.
- Server: `Controllers/PushController.cs`, `Data/PushModels.cs`, `FcmSender.cs`,
  `PushWorker.cs`; migration `20261126153520_PushNotificationsStep10` đã áp dụng.
- Bảng SQL: PushPreference, PushDevice, PushDelivery, PushAction. Đích gửi được mã hóa
  bằng ASP.NET Data Protection; proof chỉ lưu hash ở server. Secure storage trên app
  chỉ giữ installation ID, proof ngẫu nhiên và binding/thu hồi đang chờ, không lưu FID.
- Khóa Data Protection của máy chạy API phải được giữ lại khi triển khai/sao lưu;
  mất khóa thì phải đăng ký thiết bị lại. Triển khai nhiều server cần key ring dùng chung.
- Cấu hình `Push:Enabled`, `Push:ProjectId`, `Push:CredentialsPath`; thiếu cấu hình thì
  worker không gửi và UI báo chưa cấu hình. Có thể dùng `GOOGLE_APPLICATION_CREDENTIALS`
  nếu không đặt CredentialsPath. Không có mock Firebase trong luồng ứng dụng thật.

## Kiểm thử đã chạy

- 43 kiểm tra SQL với bộ gửi giả, 10 kiểm tra HTTP khi chưa cấu hình Firebase.
- 22 kiểm thử Flutter mới về opt-in, quyền, FID, logout, race đổi tài khoản, request
  chưa rõ kết quả, cold start, khóa phiên, chi tiết riêng tư và UI 320px/cỡ chữ 200%.
- 49 kiểm thử Flutter hồi quy chat/thông báo/SignalR/nhắc lịch; 13 kiểm tra SQL lịch sử
  thông báo và reminder. Thêm 5 kiểm tra công cụ cấu hình bằng tệp giả.
  Các kiểm thử không dùng dự án hay khóa Firebase thật.

Chạy lại khi cần:

```powershell
# Trong API, môi trường Development
dotnet run --no-launch-profile -- --test-push=true
.\scripts\Test-PushApi.ps1 -BaseUrl http://127.0.0.1:5007
# Trong Flutter
flutter test test/push_test.dart
```

Phân tích tĩnh Flutter sạch; .NET build không cảnh báo/lỗi; APK debug Android x64
đã build thành công khi chưa có google-services.json (không phải APK điện thoại ARM).

Test-PushApi.ps1 dành cho API **chưa bật Firebase**; không dùng kết quả đó để thay thế
nghiệm thu gửi thật. Đã nhận FCM thật trên máy ảo ở foreground; còn thử nền, cold start và hai thiết bị.
Chưa thêm Crashlytics hoặc APNs/iOS. Firebase Authentication Google đã được bổ sung
ở lộ trình riêng bước 1–4; xem FIREBASE_AUTH.md. Bước 11 sau đó là kiểm thử
xuyên suốt, APK điện thoại, sao lưu và cập nhật báo cáo/kịch bản demo.


## Kết quả nhận FCM thật ngày 26/11/2026

Đã chạy integration test với dự án thật và emulator-5554 (Android x86_64), dùng
API đang chạy cổng 5006. Các dấu mốc đã quan sát được:

1. Android Firebase SDK khởi tạo đúng dự án, API báo sẵn sàng.
2. Tài khoản demo đăng ký FID thật qua PushSync và API sản xuất của đồ án.
3. API tạo thông báo kiểm tra của chính tài khoản, worker gửi từ hàng đợi SQL.
4. FirebaseMessaging.onMessage nhận đúng notice và binding của thiết bị.
5. Gateway thật hiển thị thông báo Android với đúng tag.
6. ServerPushNoticeScreen đọc nội dung từ API đã xác thực; API lưu ReadAt.

Kịch bản đạt; không dùng bộ gửi giả. Test trả cài đặt bật/tắt về giá trị trước khi thử,
thu hồi đăng ký thiết bị tạm; quyền Android do người dùng cấp vẫn được giữ.
Đây là kiểm tra foreground. Chưa thao tác bấm khay thông báo Android, chuyển nền,
buộc dừng, mở lại từ trạng thái đóng hoặc nghiệm thu đồng thời hai thiết bị thật.

Mã thử ở Flutter: integration_test/firebase_live_device_test.dart và
test_driver/firebase_live_driver.dart. Chỉ gửi thật khi truyền LIVE_STEP10=true:

```powershell
flutter drive --no-pub --driver=test_driver/firebase_live_driver.dart --target=integration_test/firebase_live_device_test.dart --dart-define=LIVE_STEP10=true --dart-define=API_BASE_URL=http://10.0.2.2:5006 -d emulator-5554
```

Không chạy đồng thời lệnh trên với flutter run. Sau khi thử xong chạy flutter run
để trở về giao diện chính. Bài thử dùng tài khoản demo và có thể tạo một mục lịch sử
thông báo kiểm tra đã đọc. Khóa riêng, bearer và FID không được in bởi mã thử.

Lỗi Out of memory đã xuất hiện khi có nhiều lượt build và tiến trình Gradle cũ.
Đã giảm android/gradle.properties từ heap 8G/metaspace 4G xuống heap 1536m,
metaspace 512m, code cache 128m, tối đa 2 worker; đặt Kotlin in-process cho dự án.
Build APK kiểm thử sau thay đổi đã thành công. Không thay đổi pagefile hay cài đặt
bảo mật Windows, không xóa dữ liệu app hoặc database để sửa lỗi.
