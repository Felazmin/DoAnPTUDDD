# Vé social qua API — bước 5

Cập nhật 25/11/2026. Flutter: `D:\PTUDDD\test_do_an`.
API: `D:\PTUDDD\apiSportMatch\SportMatchAPI`. Tiếp tục ASP.NET Core + SQL Server,
lưu ảnh trên máy chạy API; chưa thêm Firebase.

## Cách chạy và dữ liệu demo

Migration `20261125132944_SocialTickets` đã áp dụng vào database hiện tại.
Chạy lại API rồi chạy lại Flutter; không cần tự chạy lại SQL khi dùng database này.
Máy ảo Android debug giữ cấu hình API hiện có. Điện thoại thật dùng địa chỉ IP máy
chạy API và profile lan-demo như các bước trước; phần thử đồng thời hai thiết bị để người dùng làm sau.

Đã thêm sự kiện demo tại cơ sở chính Đại Học Công Thương, chỉ chọn sân/giờ còn trống:

| Sự kiện mô phỏng | Ngày | Giờ | Giá mỗi vé |
|---|---|---|---|
| Social Cầu Lông · Ghép đôi vui | 26/11/2026 | 09:00–10:30 | 89.000đ |
| Friday Smash · Giao lưu buổi tối | 27/11/2026 | 18:00–19:30 | 69.000đ |

Đây là dữ liệu kiểm thử của đồ án, không phải thông báo tổ chức sự kiện thật.
Script `scripts/Seed-SocialDemo.ps1` không tạo trùng ID và không ghi đè lịch đặt đã có.
Sự kiện có ngày cố định; sau các ngày trên, chủ sân tạo sự kiện mới để trình bày.

## Thử theo vai trò

### Chủ sân

1. Đăng nhập `owner@nvh.demo`, mật khẩu demo ban đầu `Demo1234`.
2. Vào **Hoạt động / Social → Tạo sự kiện social**. Chọn cơ sở, tên, mô tả,
   ngày/giờ, thời lượng, sân con, sức chứa và giá vé. Chỉ công bố ở cơ sở đã duyệt,
   đang mở và không bị admin khóa. Giá phải là bội số 1.000đ, từ 10.000–1.000.000đ.
3. Mở **Vé, chứng từ, check-in & hoàn tiền**, chọn đơn để đọc chứng từ đã gửi.
4. Bấm **Xác nhận đã nhận tiền** sau khi đối chiếu thực tế, hoặc **Yêu cầu bổ sung chứng từ**.
   Đây là xác nhận thủ công; app không gọi ngân hàng, không tự chuyển tiền.
5. Xét yêu cầu hủy; nếu đã hoàn tiền ngoài app thì bấm **Ghi nhận tiền đã hoàn**,
   chọn tiền mặt/chuyển khoản và nhập mã đối chiếu. Duyệt hủy và ghi hoàn là hai bước riêng.

**Dừng bán** chỉ ẩn việc bán mới, giữ vé cũ và khung giờ tổ chức.
**Hủy sự kiện** chỉ dùng cho sự kiện tương lai chưa có người check-in; đóng các vé,
trả khung giờ sân và đưa khoản đã xác nhận tiền vào danh sách cần hoàn.
Chứng từ đang chờ vẫn có thể được đối chiếu sau khi sự kiện bị hủy; nếu xác nhận đã
nhận tiền thì tạo khoản cần hoàn, không khôi phục vé đã hủy.

### Khách hàng

1. Dùng `demo@nvh.vn` hoặc `minhphat@nvh.demo`, mật khẩu demo ban đầu `Demo1234`;
   cũng có thể đăng ký một khách hàng API mới.
2. **Đặt sân → Mua vé social**, lối tắt Social hoặc mục giao lưu đều vào dữ liệu social API.
   Chọn ngày có sự kiện; bấm xem chi tiết → mua vé → chọn 1–2 vé → nhập liên hệ → đồng ý điều khoản.
3. Hai vé cùng đơn giảm 10%: 2 × 89.000đ thành **160.200đ**. Server tự tính và kiểm tra lại báo giá.
4. Sau khi tạo đơn, liên hệ ban tổ chức để nhận thông tin thanh toán. Dùng ảnh thử nghiệm
   khi demo. Tải JPG/PNG tối đa **400.000 byte** rồi bấm **Hoàn thành gửi chứng từ**.
   Chỉ tải ảnh chưa phải đã gửi. Tải ảnh xong cũng chưa phải đã thanh toán.
5. Xem trong **Tài khoản → Vé social đã mua**. Có lọc tất cả, chờ xác nhận tiền,
   đã tham gia, hết hạn, đã hủy; danh sách phân trang 20 đơn/trang.
6. QR chỉ hiện sau khi được xác nhận đã nhận tiền, không dùng cho vé hủy/chờ hủy/hết thời gian.
   Có thể sao chép mã vé đầy đủ để ban tổ chức đối chiếu. QR theo đơn; đơn hai vé check-in cùng lần.
7. Yêu cầu hủy chỉ khi còn ít nhất 24 giờ và chưa check-in. Gửi yêu cầu không tự trả chỗ
   hay báo đã hoàn tiền. Chờ chủ sân xét rồi theo dõi trạng thái hoàn riêng.

### Nhân viên

Nhân viên đăng nhập từ lối vào hiện có, mở **Vé social & check-in**; trang quản lý
lịch đặt của người quản lý cũng có nút **Vé social, chứng từ & check-in**.

| Quyền API | Được làm |
|---|---|
| schedule | Xem vé tại cơ sở được giao |
| onsite | Đọc chứng từ đã gửi, xác nhận/từ chối chứng từ |
| attendance | Đối chiếu mã QR và check-in |
| refund | Ghi nhận khoản hoàn đã được duyệt và thực trả |
| reports | Xem báo cáo thu/hoàn gồm vé social trong phạm vi cơ sở được giao |

Chủ sân có các quyền tương ứng ở cơ sở của mình. Nhân viên không tạo/sửa sự kiện,
không tự duyệt hủy. Nhân viên của chủ sân khác/cơ sở khác không truy cập được vé.
Tài khoản demo 0909000001 có quyền đầy đủ; 0909000002 chỉ xem lịch; 0909000003 có
quyền điểm danh, theo cấu hình demo hiện có tại sân chính. Mật khẩu ban đầu Demo1234.

Check-in từ 15 phút trước giờ bắt đầu đến trước giờ kết thúc. Màn hình hiện đối chiếu
chuỗi mã QR bằng cách dán mã được sao chép từ vé; chưa thêm camera quét QR.
Nhập mã sai hoặc check-in lại bằng yêu cầu mới đều bị server chặn.

## Các quy tắc máy chủ

- Giữ tối đa 15 phút từ lúc tạo đơn, không vượt giờ kết thúc. Deadline lưu SQL,
  không bắt đầu lại khi mở màn thanh toán hoặc đổi thiết bị.
- Đúng hạn mà chưa hoàn tất gửi chứng từ: không nhận gửi nữa và không giữ chỗ.
  Worker API đối chiếu khoảng 30 giây/lần; đọc đơn/mua mới cũng kiểm tra hạn dưới khóa.
  Không cần mở app khách. Nếu API tắt, khi khởi động lại sẽ đối chiếu deadline đã lưu.
- Chứng từ đã gửi ở trạng thái pending không tự hết hạn theo đồng hồ gửi chứng từ.
  Bị từ chối thì mở một hạn bổ sung mới tối đa 15 phút, vẫn giới hạn bởi giờ kết thúc.
  Hết hạn không khôi phục đơn cũ; có thể tạo đơn mới nếu còn vé.
- Mỗi sự kiện có khóa giao dịch dùng chung cho mua, xét chứng từ, hết hạn, hủy và hoàn.
  Hai người tranh vé cuối không thể cùng bán vượt sức chứa. Giảm sức chứa phải kiểm tra
  số vé đang giữ/đã bán. Mỗi đơn tối đa hai vé, mọi phép tính dùng VND nguyên.
- Khóa sân theo cơ sở dùng chung với đặt sân. Event giữ CourtBlocks ở các ô giờ bao phủ:
  ví dụ 09:00–10:30 giữ ô 09:00 và 10:00. Không xóa trực tiếp các ô thuộc sự kiện;
  phải sửa/hủy sự kiện. Sân con tạm đóng sẽ ngừng bán vé mới.
- Sau khi có lịch sử đơn, giữ giờ, giá và sân con đã thỏa thuận. Tạo sự kiện mới nếu cần đổi.
  Đơn lưu bản chụp tên, địa điểm, giờ, giá và số tiền, không sửa số tiền cũ theo bảng giá mới.
- Duyệt hủy hợp lệ hoàn đủ tổng tiền đã xác nhận, kể cả đơn có ưu đãi; chỉ ghi nhận đã hoàn
  sau thao tác riêng. Không hoàn khoản chưa xác nhận nhận tiền. Mỗi thao tác có requestId
  và rowversion; gửi lại cùng yêu cầu không thu/hoàn/check-in thêm lần nữa.

## Chứng từ, báo cáo và mã nguồn

- Chứng từ không nằm trong thư mục web công khai. Khách chỉ đọc đơn mình; chủ sân/nhân viên
  có onsite chỉ đọc ảnh đã hoàn tất gửi. Người khác không lấy được bằng ID hay URL.
  Ảnh cũ giữ làm lịch sử, tối đa 10 lần tải/đơn; không xóa bằng chứng sau khi hoàn tiền.
- Dùng IMediaStore của bước 2, mặc định `App_Data/uploads/{guid}.bin`. SQL giữ metadata,
  dấu thời gian, hash và các lần xử lý. Sao lưu cả database và thư mục upload.
  Khi SQL commit chưa rõ kết quả, không xóa ảnh có thể đã được liên kết; thử lại cùng mã
  và cùng nội dung có thể khôi phục tệp chưa có bản ghi. Không ghi đè nội dung khác.
- Báo cáo API có thêm dòng nguồn social: thu ghi nhận lúc xác nhận tiền, hoàn lúc ghi nhận hoàn;
  tiền đang chờ xác nhận không tính là doanh thu. Không tự coi thời điểm xác nhận là ngày ngân hàng ghi có.
- Các bảng mới: SocialEvents, SocialCourts, SocialOrders, SocialProofs, SocialActions.
  `CourtBlocks` dùng chung để tránh trùng lịch thuê; journal xử lý tách khỏi bảng đặt sân.
- API: Controllers/SocialController.cs, SocialEvents.cs, SocialOrders.cs, SocialProofs.cs;
  Data/SocialModels.cs, worker và migration SocialTickets; cập nhật RevenueController.
- Flutter: lib/online/social_api.dart và hai part social_customer_views.dart,
  social_management_views.dart thuộc customer_social_screen.dart. Dùng lại các điểm vào
  Social, vé đã mua, hoạt động chủ sân, nhân viên và lịch đặt quản lý.

Các endpoint chính: GET/POST `/api/social/events`, GET/PUT `/api/social/events/{id}`, GET `/api/social/manage/events`,
POST `/api/social/events/{id}/cancel`; GET/POST `/api/social/orders`, GET `/orders/{id}`;
POST `/orders/{id}/proof`, `/submit-proof`, `/payment-review`, `/cancellation`,
`/cancellation-review`, `/refund`, `/check-in`; GET `/api/social/proofs/{id}`.

## Giới hạn còn lại

Không tự nhập vé/sự kiện cục bộ cũ vào SQL hoặc gán sân OSM cho chủ sân bất kỳ.
Giải đấu còn cục bộ và có lối vào riêng; bước 6 sẽ chuyển tiếp. Chưa có quy trình admin
duyệt sự kiện API, camera quét QR, đối soát/webhook ngân hàng hoặc thông báo đẩy Firebase.
Chưa nghiệm thu đồng thời máy ảo cùng điện thoại thật theo yêu cầu để người dùng test sau.

## Kết quả kiểm chứng

- `scripts/Test-SocialApi.ps1 -TimeFixture`: 68 kiểm tra API/SQL đạt, gồm tranh vé,
  thời hạn độc lập app, chứng từ chưa gửi/đã gửi, chống truy cập chéo, QR, hủy/hoàn,
  báo cáo, sân con tạm đóng và khôi phục ảnh sau lỗi lưu chưa rõ kết quả.
- `scripts/Test-SocialValidation.ps1`: 3 kiểm tra ngày cực trị/giá không hợp lệ, không tạo dữ liệu.
- Hồi quy SQL: quản lý sân 25, hủy/hoàn 38, nhân viên/báo cáo 49 kiểm tra đạt.
  Tổng cộng 183 kiểm tra API/SQL; kiểm tra nhân viên/báo cáo chạy lại sau chỉnh truy vấn cũng đạt.
- Flutter: 53 kiểm thử mới/hồi quy trong social_api_test.dart, social_checkout_test.dart,
  social_checkout_widget_test.dart, staff_api_test.dart, venue_management_test.dart đều đạt.
  Đã xem ảnh đầu/cuối trang 320px với cỡ chữ gấp đôi và sửa hiển thị phút lẻ.
- Flutter analyze sạch; .NET build 0 lỗi/cảnh báo, model khớp migration; APK debug android-x64
  đã build thành công. Chưa nghiệm thu picker và toàn bộ quy trình trên điện thoại thật.
- Fixture nghiệp vụ được gắn nhãn kiểm thử, cơ sở/nhân viên thử được ngừng hoạt động,
  giữ bằng chứng và giao dịch để đối chiếu. Các tài khoản demo chính không bị đặt lại mật khẩu.

Bước tiếp theo là **bước 6: chuyển giải đấu sang API**; Firebase vẫn để gần cuối theo lộ trình.
