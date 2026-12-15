# Hồ sơ cơ sở và quản trị qua API — bước 3

Cập nhật 25/11/2026. Flutter: `D:\PTUDDD\test_do_an`.
API: `D:\PTUDDD\apiSportMatch\SportMatchAPI`. Dùng SQL Server, không cần Firebase.

## Chạy và đăng nhập

Migration `20261125001140_VenueReview` đã được áp dụng trên database hiện tại.
Chạy lại API trong Visual Studio rồi chạy lại Flutter để nạp giao diện mới.
Máy ảo Android debug dùng `http://10.0.2.2:5006` theo cấu hình hiện có.
Điện thoại thật dùng profile `lan-demo` và truyền địa chỉ IP máy tính qua `API_BASE_URL`.

| Vai trò | Tài khoản | Mật khẩu demo ban đầu |
|---|---|---|
| Chủ sân | owner@nvh.demo | Demo1234 |
| Admin | admin@nvh.demo | Demo1234 |
| Khách hàng | demo@nvh.vn | Demo1234 |

Admin được xác thực từ bảng Users, không còn dùng đăng nhập admin cục bộ khi app đã cấu hình API.
Tài khoản admin demo được thêm nếu chưa tồn tại; seed không đặt lại mật khẩu đã đổi.
Đổi mật khẩu admin dùng màn hình bảo mật API. Token chỉ giữ trong bộ nhớ, không khôi phục quyền admin từ snapshot thiết bị.

## Cách thử theo thứ tự

1. Đăng nhập chủ sân, mở **Sân của tôi / Chỉnh sửa sân**, thêm cơ sở rồi thêm ít nhất
   **một sân con đang mở**, **một ảnh sân** và **một giấy tờ pháp lý mẫu** trong **Ảnh sân & giấy tờ**.
   Bật nhận đặt chỉ có tác dụng sau khi hồ sơ được duyệt.
2. Trong chi tiết cơ sở mở **Hồ sơ xét duyệt & lịch sử**. Nhập người đại diện,
   ghi chú nếu cần, đánh dấu xác nhận rồi bấm **Gửi hồ sơ xét duyệt**.
   Mục **Chờ duyệt** cũ cũng dẫn tới danh sách hồ sơ API.
3. Đăng nhập admin, mở **Trung tâm xử lý → Kiểm tra hồ sơ**.
   Mở ảnh/giấy tờ đính kèm; chọn **Phê duyệt**, **Yêu cầu bổ sung** hoặc **Từ chối**.
   Nhập nhận xét ít nhất 5 ký tự và mật khẩu admin hiện tại để xác nhận.
4. Trở lại chủ sân để xem phản hồi. Hồ sơ chờ duyệt được khóa chỉnh sửa;
   muốn sửa phải **Rút hồ sơ để chỉnh sửa**, rồi gửi một hồ sơ mới.
   Với yêu cầu bổ sung/từ chối, có thể thay giấy tờ, sửa thông tin và gửi lại.
5. Sau khi duyệt, đăng nhập khách: cơ sở mở nhận đặt xuất hiện trong danh mục API,
   dùng luồng đặt sân cũ. Sửa tên/địa chỉ/môn/giờ/điện thoại của cơ sở đã công bố
   sẽ tạo bản đề xuất; khách tiếp tục thấy bản đã duyệt cho đến khi admin duyệt bản mới.
6. Admin mở **Quản lý sân / Quản lý chủ sân / Quản lý người dùng** để tạm khóa/mở khóa.
   Cần lý do, mật khẩu và phiên bản hiện hành. Không khóa tài khoản admin trong màn hình này.
   Khóa chủ sân làm ngừng nhận đặt mới ở các cơ sở và chặn quyền truy cập của nhân viên trực thuộc.
   Khóa tài khoản thu hồi token cũ; mở khóa không làm token đã thu hồi sống lại.

Danh sách admin chia 20 mục/trang; hàng đợi và hồ sơ chủ sân cập nhật khoảng 8 giây/lần khi màn hình đang mở.
Có thể kéo tải lại. Chưa thử trực tiếp bằng hai điện thoại thật trong phiên này.

## Quy tắc và dữ liệu

- Cơ sở mới: `draft → pending → approved / supplement / rejected`.
  Rút hồ sơ chuyển lần gửi thành `withdrawn`; chủ sân sửa rồi gửi lần mới.
- `HasPublished` phân biệt bản đã công bố với trạng thái bản sửa đang xét duyệt.
  Cơ sở SQL tồn tại trước migration được giữ trạng thái công bố để không gián đoạn dữ liệu demo;
  đây không phải chứng nhận đã xác minh pháp lý ngoài thực tế.
- `Active` do chủ sân quản lý; `AdminSuspended` là khóa độc lập do admin quản lý.
  Chủ sân không tự gỡ khóa admin. Đơn cũ được giữ, không tự hủy hoặc tự hoàn tiền.
  Danh mục OSM là dữ liệu địa điểm tham khảo: địa điểm có thể vẫn hiện dạng xem thông tin,
  nhưng API không cho đặt khi cơ sở bị khóa/chưa được duyệt.
- `VenueSubmissions`: bản chụp thông tin, người đại diện, người gửi, kết quả, nhận xét,
  người duyệt và thời điểm. `SubmissionFiles`: các tệp đúng tại lần gửi.
  `AdminActions`: nhật ký thay đổi khóa tài khoản/cơ sở, không lưu mật khẩu xác nhận.
- Giấy tờ chưa gửi chỉ chủ sở hữu đọc được. Admin chỉ đọc được tệp đã gắn vào hồ sơ.
  Khách/nhân viên/chủ sân khác không đọc giấy tờ pháp lý.
- Tệp đã dùng làm bằng chứng được giữ ngoài web root kể cả khi chủ sân xóa khỏi thư viện
  sau xét duyệt. Chủ sở hữu và admin vẫn mở được trong lịch sử. Sao lưu cả SQL và uploads.
- SQL application lock theo cơ sở + rowversion ngăn quyết định cũ ghi đè kết quả mới.
  Gửi/duyệt/khóa có requestId để gửi lại an toàn; không tự duyệt theo dữ liệu client.
  Khi duyệt lại giờ mở cửa, server kiểm tra cả lịch đặt/khóa giờ/bảng giá hiện hành.

## Điểm vào mã nguồn và API

- Flutter `lib/online/review_api.dart`, `review_views.dart`; bổ sung trạng thái vào
  `online_api.dart`, xác thực admin trong `booking_sync.dart` và `auth/demo_session.dart`.
  Các màn hình Chờ duyệt, Hồ sơ chủ sân, Trung tâm xử lý và quản lý 3 nhóm chính dùng lại điểm vào hiện có.
- API `Controllers/ReviewsController.cs`, `Data/ReviewModels.cs` và migration VenueReview.
  Public venues, availability, booking và media kiểm tra trạng thái công bố/khóa/quyền tệp.
- Owner: GET `api/owner/venues/{id}/submissions`, POST `.../{id}/submission`,
  POST `.../{id}/submission/{submissionId}/withdraw`.
- Admin: GET `api/admin/submissions?state=pending&page=1`, GET `.../submissions/{id}`,
  POST `.../submissions/{id}/decision`; GET `api/admin/venues`, GET `api/admin/users`;
  POST `api/admin/venues/{id}/status` hoặc `api/admin/users/{id}/status`.

## Kiểm chứng

- `scripts/Test-ReviewApi.ps1`: 43 kiểm tra SQL/API về gửi/xét/rút hồ sơ, bằng chứng riêng tư,
  công bố bản sửa, khóa sân và vô hiệu hóa phiên tài khoản.
- Hồi quy SQL: quản lý sân 25, hủy/hoàn tiền 38, nhân viên/điểm danh/thu chi 49 kiểm tra.
  Fixture tạo cơ sở mới phải qua `scripts/Approve-TestVenue.ps1`, không bỏ qua xét duyệt ở mã sản phẩm.
- Flutter: 60 kiểm thử hồi quy của 6 nhóm cũ đạt; thêm 8 kiểm thử bước 3.
  Chạy lại 20 kiểm thử hồ sơ + media sau chỉnh bố cục/read-only đều đạt.
  Đã xem ảnh chụp và kiểm tra màn hình rộng 320px với chữ gấp đôi.
- Bổ sung `scripts/Test-AdminProfileApi.ps1`: 3 kiểm tra hồ sơ cá nhân admin, không đổi role từ client, kiểm tra revision. Tổng cộng 192 kiểm tra SQL/API đạt.
- Flutter analyze: không còn lỗi/cảnh báo; .NET build: 0 lỗi/cảnh báo, model khớp migration. APK debug android-x64 đã build thành công.
- Fixture được đóng/vô hiệu hóa sau kiểm thử, giữ đơn và lịch sử bằng chứng phục vụ đối chiếu.

## Phần còn lại

Chưa tự nhập hồ sơ cục bộ/giấy tờ cũ lên SQL, chưa chuyển quy trình nhận quản lý sân OSM,
chat, cộng đồng, giải đấu, vé social, khiếu nại và tất cả báo cáo/duyệt nội dung admin sang API.
Các mục chưa chuyển vẫn là module cục bộ và còn đường dẫn trong bộ chọn quản lý.
Chưa thêm Firebase, gửi email, tự xác minh giấy phép hoặc tích hợp ngân hàng.
Tài khoản chủ sân mới ngoài demo hiện vẫn cần được cấp ở phía quản trị; đăng ký công khai chỉ tạo khách hàng.
Nên thử luồng này trên máy ảo + điện thoại thật, sau đó chọn nhóm nghiệp vụ tiếp theo trong lộ trình.
