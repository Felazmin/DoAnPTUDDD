# Firebase Authentication — bước 1 đến bước 8

Cập nhật 27/11/2026. Đã bổ sung đăng nhập/đăng ký Google vào giao diện SportMatch
hiện có, qua API ASP.NET Core và SQL Server. Người dùng chọn để tự thử tài khoản
Google thật sau; không coi kiểm thử giả lập là bằng chứng đăng nhập Google thật.

## Phạm vi đã triển khai

| Bước | Nội dung | Trạng thái |
|---|---|---|
| 1 | Cấu hình và các SDK | Đã kiểm tra JSON có OAuth Android và web, thêm SDK Flutter/API |
| 2 | Firebase UID liên kết tài khoản SQL | Đã tạo và áp dụng migration FirebaseIdentityBridge |
| 3 | API xác minh Firebase và cấp phiên SportMatch | Đã triển khai, kiểm thử SQL/HTTP |
| 4 | Nút Google và hồ sơ khách hàng mới | Đã nối vào màn hình đăng nhập và đăng ký hiện có; kiểm thử Flutter đạt |

Các gói đã thêm: firebase_auth 7.1.0, google_sign_in 7.2.0, FirebaseAdmin 3.7.1.
Firebase core/messaging và các nghiệp vụ API hiện có được tiếp tục sử dụng.

## Luồng hoạt động

1. Người dùng bấm nút Google trên màn hình đăng nhập hoặc đăng ký hiện tại.
2. SDK Google hiển thị giao diện chọn tài khoản. Firebase Auth xác thực Google và
   cung cấp Firebase ID token. Người dùng tự chọn tài khoản/nhập mật khẩu khi Google hỏi.
3. Flutter gửi ID token đến POST /api/auth/firebase. API dùng Admin SDK kiểm tra chữ ký,
   dự án, hạn token và trạng thái thu hồi/khóa tài khoản Firebase; chỉ chấp nhận
   sign_in_provider=google.com và email đã xác minh trong giai đoạn này.
4. API tra FirebaseIdentity theo cặp ProjectId/Uid. Nếu đã liên kết, dùng đúng tài khoản
   SQL và kiểm tra Active; nhân viên phải có chủ sân đang hoạt động. Không ghi đè hồ sơ
   SQL bằng tên/email mới từ Google. Quyền và auth_version của phiên lấy từ SQL.
5. Nếu chưa có liên kết và email đã thuộc tài khoản SQL khác, trả account_link_required.
   Không tự ghép chỉ vì trùng email. Người dùng tiếp tục đăng nhập tài khoản cũ;
   mở Bảo mật tài khoản → Liên kết Google để liên kết sau khi xác thực.
6. Nếu email mới, app mở form họ tên, số điện thoại và đồng ý điều khoản. Chưa đồng ý
   hoặc bấm Hủy thì không tạo khách hàng trong SQL. Google/Firebase có thể đã tạo
   danh tính trên dịch vụ của họ trước form này; lần đăng nhập sau có thể tiếp tục.
7. Sau khi hợp lệ, API tạo khách hàng cùng liên kết trong một giao dịch rồi cấp
   bearer SportMatch như đăng nhập cũ. App gọi /api/auth/me và tải dữ liệu hiện có.

Tài khoản đăng ký công khai luôn là customer. Chủ sân/admin có nút Google tại Đăng nhập quản lý (chọn đúng vai trò);
nhân viên có nút Google tại Đăng nhập nhân viên. Cần liên kết tài khoản có sẵn trước.
Không thể tự đăng ký quyền chủ sân/nhân viên/admin bằng Google.
Số điện thoại người dùng nhập là thông tin liên hệ, chưa xác minh OTP.

## Dữ liệu và cấu hình

- Bảng FirebaseIdentity: ProjectId, Uid, UserId, Provider, LinkedAt.
  Khóa chính ProjectId/Uid dùng so sánh phân biệt hoa thường; UserId/ProjectId duy nhất.
- Migration: 20261126175931_FirebaseIdentityBridge. Không đặt lại mật khẩu hoặc
  chuyển các tài khoản cũ sang Firebase. Tài khoản Google mới không có mật khẩu SQL
  sử dụng được; chưa có luồng tạo mật khẩu email cho những tài khoản này.
- API dùng FirebaseAuth:Enabled, FirebaseAuth:ProjectId và FirebaseAuth:CredentialsPath.
  Đã cấu hình với cùng dự án và file service account đang dùng; không tạo khóa mới.
  appsettings.example.json để Enabled=false, giá trị thật ở appsettings.json bị gitignore.
- google-services.json nằm ở android/app; service account chỉ ở API/App_Data.
  Không đặt service account trong assets, Flutter hoặc Git.
- ID token chỉ dùng để trao đổi phiên; mã ứng dụng không ghi nó vào log hoặc snapshot
  demo. Firebase SDK tự quản lý trạng thái xác thực theo cơ chế nền tảng của SDK.
- API tiếp tục dùng phiên opaque hiện có. Kiểm tra Firebase khi trao đổi token không
  đồng nghĩa tự thu hồi ngay mọi phiên SportMatch đang tồn tại khi khóa người dùng
  trên Firebase Console. Cơ chế làm mới/thu hồi phiên đầy đủ thuộc bước 8.

## Tệp chính

Flutter: lib/auth/firebase_google_gateway.dart, google_login_gateway.dart,
firebase_session.dart; lib/online/firebase_auth_api.dart; lib/screens/auth_screen.dart,
google_profile_dialog.dart; lib/main.dart cung cấp gateway cho phiên ứng dụng thật.

API: Data/FirebaseIdentities.cs, FirebaseIdentityVerifier.cs, FirebaseAccountService.cs,
Controllers/FirebaseLoginController.cs. Không có verifier giả trong luồng API thật.
Verifier giả chỉ được dùng trong bộ SQL test khi chạy CLI development.

## Kiểm thử đã chạy

- 38 kiểm tra SQL/SDK: token/dự án/provider, email xác minh, đồng ý điều khoản, hồ sơ hợp lệ,
  không tự liên kết email trùng, số điện thoại trùng, khách hàng mới, giữ nguyên hồ sơ,
  tài khoản khóa, vai trò SQL, nhân viên có chủ bị khóa, hai yêu cầu đồng thời và UID
  phân biệt hoa thường; kiểm tra định dạng claims lồng nhau của Admin SDK. Dữ liệu fixture được dọn sau kiểm thử.
- 14 kiểm tra HTTP với verifier thật: cấu hình không lộ bí mật, thiếu/sai/quá dài token,
  chống đưa role qua request và đăng nhập cũ của cả bốn vai trò vẫn dùng được.
- 20 kiểm thử Flutter mới: luồng Google/hồ sơ, hủy, lỗi mạng, kết quả trả trễ, đổi phiên,
  không đăng nhập demo dự phòng, không đăng nhập admin tại màn hình khách hàng,
  đóng route an toàn, màn hình đăng ký và bố cục 320px/cỡ chữ 200%.
- 49 kiểm thử Flutter hồi quy đăng nhập/hồ sơ cũ, FCM và SignalR đã qua.
  Tổng cộng 69 ca Flutter khác nhau, không tính các lượt chạy lặp lại.
- .NET build Debug/AuthTest không cảnh báo/lỗi; EF không có thay đổi thiếu migration.

Kiểm tra SQL:

```powershell
# Trong thư mục API, môi trường Development
dotnet run --project SportMatchAPI.csproj --no-launch-profile -- --test-firebase-auth=true
.\scripts\Test-FirebaseAuth.ps1 -BaseUrl http://127.0.0.1:5006
# Trong thư mục Flutter
flutter test test/firebase_google_test.dart
```

## Người dùng tự thử Google thật

1. Chạy API profile lan-demo trên cổng 5006; chạy flutter run trên máy ảo.
2. Mở Đăng nhập → Google, hoặc Đăng ký → Tiếp tục với Google.
3. Chọn tài khoản Google. Nếu chưa có tài khoản trong máy ảo, tự thêm/đăng nhập trong
   giao diện Google. Không gửi mật khẩu hoặc ID token vào chat.
4. Với email mới, điền thông tin liên hệ thật và đồng ý điều khoản. Kết quả cần thấy:
   quay về app, đúng tên/hồ sơ, dùng được API đặt sân; đăng nhập lại không tạo bản sao.
5. Thử bấm Hủy ở Google và ở form thông tin; không được đăng nhập thành người khác.
6. Với email trùng tài khoản SQL cũ, app phải yêu cầu dùng tài khoản hiện có, giữ nguyên
   dữ liệu. Không xóa tài khoản cũ để xử lý tình huống này.

Đã chuẩn bị integration_test/google_login_live_test.dart để kiểm thử có người thao tác.
Nó mặc định bỏ qua, chỉ mở Google khi truyền LIVE_GOOGLE_LOGIN=true. Người dùng đã
chọn để thử Google thật sau, nên kịch bản này chưa được nghiệm thu.

```powershell
flutter drive --no-pub --driver=test_driver/firebase_live_driver.dart --target=integration_test/google_login_live_test.dart --dart-define=LIVE_GOOGLE_LOGIN=true --dart-define=API_BASE_URL=http://10.0.2.2:5006 -d emulator-5554
```

Kịch bản trên có thể tạo tài khoản khách hàng thật của người đã đồng ý; không tự xóa
tài khoản sau khi thử. Sau khi chạy integration test, chạy lại flutter run để về app chính.
Không chạy đồng thời nhiều lượt build trên máy đang dùng cả máy ảo, Visual Studio và SQL.

## Phần tiếp theo

5. Đã triển khai liên kết Google có xác minh tài khoản cũ; người dùng thử Google thật sau.
6. Đăng ký/đăng nhập Email/Password Firebase, xác minh email và email đặt lại mật khẩu.
7. Chuyển tài khoản/mật khẩu cũ có kiểm soát và điều chỉnh các màn hình bảo mật tương ứng.
8. Hoàn thiện vòng đời phiên Firebase/API, làm mới, thu hồi, đổi thiết bị và kiểm tra SignalR/FCM.
9. Kiểm thử xuyên suốt hai thiết bị, APK và tài liệu báo cáo.

Email/Password đã bật trên Console chưa đồng nghĩa form email hiện tại đã dùng Firebase.
Trong phạm vi bước 1–4, email/số điện thoại + mật khẩu hiện tại vẫn dùng API/SQL như cũ.

Tham khảo: [Google với Flutter](https://firebase.google.com/docs/auth/flutter/federated-auth),
[xác minh ID token ở server](https://firebase.google.com/docs/auth/admin/verify-id-tokens),
[liên kết các phương thức](https://firebase.google.com/docs/auth/flutter/account-linking).


## Ghi nhận sau lần tiếp tục

Đã sửa import JsonDocument còn thiếu và xử lý claims lồng nhau theo đúng kiểu
Newtonsoft JObject của Firebase Admin. Đã bổ sung trả lỗi 409 khi định danh vừa bị
ghi trùng bởi tác vụ đồng thời. Không lấy role hoặc email xác minh từ request của app.

APK app chính đã build thành công và được cài trong lượt trước. Lệnh flutter run
sau đó mất kết nối debug khi log reader dừng; ở lần tiếp tục, adb không còn thấy
thiết bị/máy ảo kết nối. Vì vậy không ghi nhận app đang mở trên máy ảo ở thời điểm
bàn giao. Khi tự thử, mở máy ảo hoặc kết nối điện thoại rồi chạy flutter run.

## Xác minh cuối cùng

Flutter analyze không có lỗi hoặc cảnh báo. API Debug/AuthTest build không lỗi/cảnh báo.
38 kiểm tra SQL/SDK và 14 kiểm tra HTTP trên API chính cổng 5006 đã đạt.
Các tài khoản demo của bốn vai trò vẫn đăng nhập bằng cách cũ.

Máy ảo dùng API mặc định http://10.0.2.2:5006. Điện thoại thật phải dùng địa chỉ
máy tính mà điện thoại truy cập được, ví dụ:

```powershell
flutter run --dart-define=API_BASE_URL=http://IP-MAY-TINH:5006
```

API phải chạy profile lan-demo và hai thiết bị phải kết nối được với nhau qua mạng.
Địa chỉ API được đưa vào lúc build; APK đang dùng địa chỉ máy ảo cần build lại URL
phù hợp trước khi thử trực tiếp trên điện thoại thật.

## Bước 5 — liên kết Google với tài khoản hiện có

Đã triển khai cho khách hàng, chủ sân, nhân viên và admin. Mở Bảo mật tài khoản →
Liên kết Google → nhập mật khẩu SportMatch hiện tại → Tiếp tục với Google → chọn tài khoản →
kiểm tra email Google và tài khoản SportMatch trong hộp xác nhận → Đồng ý liên kết.
Sau đó đăng xuất, dùng Google tại màn hình đăng nhập đúng vai trò để kiểm tra.
Giữ nguyên mã SQL, hồ sơ, mật khẩu cũ, quyền và toàn bộ lịch sử. Email Google lưu riêng,
có thể khác email hồ sơ sau khi chứng minh quyền sở hữu cả hai tài khoản.

API mới yêu cầu phiên SportMatch:
- GET /api/auth/firebase/link: trạng thái liên kết của chính tài khoản.
- POST /api/auth/firebase/link/authorize: mật khẩu hiện tại, cấp proof được bảo vệ trong 5 phút.
- POST /api/auth/firebase/link: UUID yêu cầu, proof và Firebase ID token.

Server kiểm tra project, provider Google, email đã xác minh và auth_time trong 5 phút.
Proof gắn với tài khoản, vai trò và phiên bản bảo mật. Kiểm tra lại trạng thái SQL trong
transaction sau khi lấy khóa. Google đã thuộc tài khoản khác hoặc email trùng tài khoản
khác sẽ bị từ chối. Không tự gộp, thay thế hoặc gỡ liên kết. Một UID chỉ có một chủ và
mỗi tài khoản có một Google trong dự án. Đây là liên kết UID với SQL; không thay mật khẩu SQL bằng linkWithCredential.

Nếu mất phản hồi, app kiểm tra trạng thái trước khi gửi lại cùng UUID và nội dung.
Tải lại trạng thái cũng xử lý được trường hợp server đã lưu. Proof/ID token chỉ nằm
trong bộ nhớ màn hình, không lưu snapshot; journal SQL chỉ lưu hash. Email Google được
giữ chỗ khi tài khoản khác đăng ký hoặc sửa hồ sơ.

Mã chính: lib/online/google_link_views.dart, lib/auth/firebase_session.dart;
API Data/FirebaseLinkService.cs và Controllers/FirebaseLinkController.cs.
Migration 20261126231002_FirebaseAccountLinkStep5 đã áp dụng; schema.sql đã cập nhật.

Đã qua 48 kiểm tra SQL cho bước 5, 36 kiểm tra HTTP với Admin SDK thật từ chối token giả,
và 38 kiểm tra SQL cũ vẫn đạt. Có 25 ca Flutter mới về liên kết, hủy, đổi phiên, kết quả
không chắc chắn, thử lại cùng UUID, bốn vai trò và bố cục 320px/cỡ chữ 200%.
Không mở Google thật; người dùng đã chọn tự thử sau. Hai thiết bị chưa được nghiệm thu.

Kiểm thử: flutter test test/firebase_link_test.dart (thư mục Flutter).
API Development: dotnet run --project SportMatchAPI.csproj --no-launch-profile -- --test-firebase-link=true
HTTP: ./scripts/Test-FirebaseLink.ps1 -BaseUrl http://127.0.0.1:5006

Bước kế tiếp là bước 6: Email/Password Firebase, xác minh email và email đặt lại mật khẩu.
Hiện mật khẩu cũ và mã khôi phục riêng vẫn dùng API/SQL.

Kết quả chốt bước 5: 109 ca Flutter được chọn đều đạt (25 ca mới và hồi quy Google,
tài khoản, nhân viên, FCM, SignalR). Flutter analyze không có lỗi/cảnh báo. API build
Debug/AuthTest không lỗi/cảnh báo; 14 kiểm tra HTTP đăng nhập trước đó cũng đạt.
EF không còn thay đổi thiếu migration, /health/database trả ready.

APK debug android-x64 build thành công sau bước 5. File:
build/app/outputs/flutter-apk/app-debug.apk. Bản này phục vụ máy ảo x64 với API
mặc định 10.0.2.2:5006; điện thoại thật cần build đúng kiến trúc và URL LAN.
Chưa cài/chạy APK này trên thiết bị trong lượt bước 5. Kiểm tra riêng staff_views.dart
sau bổ sung guard mounted cũng không có lỗi/cảnh báo.

## Bước 6 — Email/Password Firebase

Đã thêm nút Email Firebase tại màn hình đăng nhập/đăng ký hiện có. Mở nút này:
- Đăng ký email mới: bật Đăng ký email mới, nhập mật khẩu và xác nhận, đồng ý điều khoản.
- Firebase tạo danh tính và gửi thư xác minh. Mở email/Spam, bấm liên kết; quay lại đăng nhập.
- Chỉ token có email_verified=true và provider password/google.com mới được API trao đổi lấy phiên SQL.
- Khách hàng mới bổ sung tên, số điện thoại, điều khoản trước khi tạo hồ sơ SQL.
- Quên mật khẩu Firebase gửi email đặt lại, thông báo chung không tiết lộ email có tồn tại.

Tài khoản SQL cũ tiếp tục dùng form cũ và mã khôi phục riêng. Chưa tự chuyển mật khẩu cũ
sang Firebase (bước 7). Không tự ghép email trùng: API yêu cầu đăng nhập tài khoản hiện có.
Google và phân quyền SQL giữ nguyên. Bước này mở Email Firebase cho khách hàng mới;
không cấp quyền chủ sân/nhân viên/admin từ thông tin gửi lên.
Mật khẩu Firebase không gửi đến API, không lưu vào snapshot/SQL. Firebase ID token chỉ
đổi lấy bearer SportMatch qua endpoint hiện có. Không cần migration mới.

Mã: lib/auth/firebase_email_gateway.dart, lib/screens/firebase_email_screen.dart;
FirebaseAccountService chấp nhận provider password nhưng vẫn bắt buộc email xác minh.
Đã qua 44 kiểm tra SQL (gồm password provider chưa xác minh, tạo mới, dùng lại UID,
email trùng), 60 ca Flutter hồi quy và 3 ca mới cho adapter/validation/bố cục 320px 200%.

Chưa thử thư thật, thao tác liên kết email hoặc đổi mật khẩu qua thư trên Firebase thật.
Tự thử với email mới của bạn: đăng ký → nhận thư xác minh → đăng nhập → hoàn thiện hồ sơ
→ đăng xuất → đăng nhập lại → Quên mật khẩu Firebase → mở thư → đổi mật khẩu → đăng nhập.
Mật khẩu SQL cũ không đổi khi đặt lại mật khẩu Firebase. Không gửi mật khẩu/token vào chat.
Tài liệu SDK: https://firebase.google.com/docs/auth/flutter/password-auth và
https://firebase.google.com/docs/auth/flutter/manage-users .

Kết quả chốt bước 6: API Debug/AuthTest build không lỗi/cảnh báo; 14 kiểm tra HTTP
hồi quy đạt. APK debug android-x64 đã build thành công. Chưa cài/chạy bản APK mới
trên thiết bị và chưa gửi/nhận thư thật. Ứng dụng máy ảo dùng API 10.0.2.2:5006;
điện thoại cần build đúng URL LAN và kiến trúc thiết bị.

## Bước 7 — chuyển tài khoản cũ sang Email Firebase có kiểm soát

Đã triển khai cho khách hàng, chủ sân, nhân viên và admin. Đăng nhập bằng tài khoản cũ,
mở Bảo mật tài khoản → Chuyển sang Email Firebase.
1. Nhập mật khẩu SportMatch hiện tại để xác nhận tài khoản SQL.
2. Nhập email và mật khẩu Firebase. Nếu email mới, bật tạo mới để gửi thư xác minh;
   mở thư rồi quay lại, tắt tạo mới và nhập lại mật khẩu SportMatch để hoàn tất.
3. Nếu tài khoản đã liên kết Google, bật xác thực Google đã liên kết, chọn đúng Google
   và nhập email tương ứng. SDK dùng linkWithCredential và xác thực lại bằng mật khẩu,
   giữ nguyên Firebase UID. Không thay thế một UID bằng UID khác.
4. Kiểm tra email và tài khoản SQL trong hộp xác nhận, bấm Đồng ý liên kết.
5. Đăng xuất rồi dùng Email Firebase tại lối đăng nhập đúng vai trò để kiểm tra.

Mã SQL, vai trò, quyền, hồ sơ, mật khẩu SQL cũ, mã khôi phục và lịch sử đều giữ nguyên.
Đây là chuyển sang sử dụng thêm thông tin xác thực Firebase do người dùng chọn;
không nhập hàng loạt hash/mật khẩu SQL vào Firebase, không tự chuyển tài khoản demo.
Mật khẩu Firebase có thể khác mật khẩu SQL. Đăng nhập cũ vẫn dùng được trong giai đoạn
kiểm thử; không tự xóa mật khẩu cũ. Bước 8 sẽ hoàn thiện vòng đời phiên và thu hồi phiên.

Màn hình bảo mật phân biệt đổi mật khẩu/mã khôi phục SportMatch cũ và đặt lại mật khẩu
Firebase bằng email. Tài khoản chỉ có Firebase không được dùng nút đổi mật khẩu SQL
hoặc tạo mã SQL. API kiểm tra tương ứng, trả lỗi hợp lệ thay vì xử lý hash rỗng.
Chủ sân/admin có Email Firebase trong Đăng nhập quản lý; nhân viên có tại Đăng nhập nhân viên.
Không có đăng ký công khai quyền chủ sân/nhân viên/admin.

Server yêu cầu provider của token khớp provider trong proof, email xác minh và auth_time
mới trong 5 phút. Proof gắn tài khoản, vai trò, security version và provider. UID đã có chủ,
email thuộc tài khoản khác, thay thế UID hoặc UUID đổi nội dung đều bị từ chối.
App giữ nguyên UUID/nội dung khi kết quả không chắc chắn, kiểm tra trạng thái trước
khi gửi lại; bỏ thông tin riêng tư khi tài khoản đổi hoặc màn hình đóng.

Thao tác trên Firebase và SQL không phải giao dịch phân tán: danh tính/phương thức
trên Firebase có thể đã được tạo trước khi người dùng hủy xác nhận SQL hoặc mất mạng.
Không tự xóa danh tính đó. Lần sau đăng nhập lại đúng danh tính để tiếp tục; trạng thái
SQL chỉ hoàn tất sau khi API kiểm tra và lưu liên kết.

Migration FirebasePasswordMigrationStep7 thêm PasswordEnabled; BackfillFirebasePasswordProviders
cập nhật các danh tính password từ bước 6. Google và password có thể cùng bật trên một UID.
Database đã áp dụng cả hai, schema.sql đã cập nhật. API chính chạy profile lan-demo cổng 5006.

Mã chính: lib/online/email_migration_views.dart; lib/auth/firebase_email_gateway.dart;
lib/online/account_views.dart; Data/FirebaseLinkService.cs.
52 kiểm tra SQL chuyển Email Firebase đạt; 48 kiểm tra SQL Google và 44 kiểm tra xác thực
Firebase trước đó tiếp tục đạt. 36 kiểm tra HTTP chuyển email và 36 HTTP Google đạt,
không dùng token thật. Flutter analyze sạch. Google thật, thư thật và hai thiết bị chưa nghiệm thu.

Lệnh kiểm thử (API Development):
 dotnet run --project SportMatchAPI.csproj --no-launch-profile -- --test-firebase-password-link=true
 ./scripts/Test-FirebasePasswordMigration.ps1 -BaseUrl http://127.0.0.1:5006
Flutter: flutter test test/email_migration_test.dart

Người dùng tự thử tài khoản có dữ liệu cũ, xác minh thư thật, đăng nhập lại và kiểm tra
lịch sử/quyền không đổi. Thử thêm Hủy, email của tài khoản khác và mất kết nối rồi tải lại.
Theo yêu cầu trước, chưa tự mở Google hoặc gửi thư bằng tài khoản thật trong lượt này.
Tham khảo SDK: https://firebase.google.com/docs/auth/flutter/account-linking .

Chốt bước 7: 82 ca Flutter được chọn đều đạt, gồm 4 ca mới chuyển tài khoản và hồi quy
Email/Google/tài khoản/nhân viên. Flutter analyze không có lỗi/cảnh báo. API build Debug
và AuthTest không lỗi/cảnh báo; EF không thiếu migration. APK debug android-x64 build
thành công; chưa cài/chạy APK mới trên thiết bị. Điện thoại thật cần build với URL LAN
và kiến trúc phù hợp. Không có tài khoản thật nào được tự động chuyển trong lượt kiểm thử.


## Bước 8 — vòng đời phiên
Đã triển khai phiên API 15 phút/thiết bị, grant khôi phục tối đa 7 ngày trong secure storage, kiểm tra thu hồi Firebase, đăng xuất một/tất cả thiết bị và gắn SignalR/FCM với phiên. Xem SESSION_LIFECYCLE.md để đọc thiết kế, kiểm thử và các ca người dùng tự thử. Các ghi nhận token chỉ nằm trong bộ nhớ ở các bước trước là trạng thái trước bước 8; grant mới được lưu riêng an toàn, không vào snapshot demo.


## Firebase Authentication — nghiệm thu bước 9

Đã kiểm tra toàn bộ Flutter (1.592 đạt, 1 ca live bỏ qua), 395 kiểm tra HTTP và 244 kiểm tra SQL. Đã kiểm tra backup và khôi phục riêng; các ca Google/email/FCM nền và hai thiết bị vẫn cần người dùng xác nhận. Xem [ACCEPTANCE_STEP9.md](ACCEPTANCE_STEP9.md) và checklist M01–M08 trong docs/acceptance9/.
