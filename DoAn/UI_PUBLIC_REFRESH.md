# Giao diện công khai và đối chiếu luồng API/Firebase

## Đã thay đổi trong lượt này

- Trang chủ, dashboard chủ sân, Tổng quan Admin và không gian nhân viên: cụm tin nhắn và thông báo đặt trong thanh đầu trang, phía phải; có badge và không nhân đôi chuông. Thông báo ngoài cùng bên phải, chat nằm cạnh. Sau góp ý tiếp theo, các trang Tài khoản khách/chủ sân/Admin bỏ cụm này ở thanh đầu trang.
- Hồ sơ chủ sân bỏ status-bar inset bị cộng hai lần; hồ sơ khách thu gọn khoảng đệm. Giữ bố cục phản hồi ở 320px/chữ 200%.
- Đăng nhập/đăng ký khách bỏ AppBar phụ phía trên vùng xanh. Chuyển đường vào email xác minh xuống trong form, giữ một nút quay lại.
- Admin chỉ hiện form tài khoản quản lý. Không hiện Google hoặc email xác minh ở tab Admin. Không xóa tích hợp Firebase hay thay đổi quyền của API.
- Chủ sân giữ lựa chọn Google/email đã liên kết; đổi nhãn từ “Email Firebase” sang “Đăng nhập email đã xác minh”. Chỉ tài khoản đã được máy chủ cấp quyền chủ sân mới đăng nhập được với vai trò này.
- Bản chạy có API ẩn Face ID, Apple và Facebook chưa triển khai. Google vẫn dùng tích hợp hiện có. Không giả lập đăng nhập thành công cho phương thức chưa hỗ trợ.
- Danh sách chat có avatar chữ cái, nội dung gần nhất khi API cung cấp, badge chưa đọc và tìm kiếm. Hội thoại dùng bong bóng xanh/trắng, trạng thái đọc/gửi, ô soạn và nút ảnh/ghi âm/gửi cùng hàng.
- Thông báo dùng thẻ bo góc, nền phân biệt chưa đọc; cài đặt nhắc lịch và push được thu vào mục Cài đặt thông báo. Giữ tải lại, đánh dấu đọc, xóa có xác nhận và phân trang.
- Thay ảnh tennis mặc định sai môn trên các luồng cầu lông bằng ảnh sân cầu lông có sẵn trong assets; ảnh sự kiện chưa có cover dùng hình tương ứng môn thể thao. Không thay ảnh do người dùng tải lên. Ảnh đại diện chữ cái vẫn là avatar của tài khoản.
- Rà câu chữ “mẫu/demo/thử nghiệm/mô phỏng” trong các màn hình, FAQ và mô tả mặc định. Chuyển sang lời hướng dẫn sử dụng; vẫn nói rõ phần ngoại tuyến/chưa xác thực ngân hàng/chưa đối soát tự động. Ảnh thay thế vẫn là ảnh minh họa, không biến thành ảnh đã xác minh của địa điểm thật.

Không đổi schema, không xóa tài khoản/lịch đặt, không thay ID hoặc mật khẩu. Các lớp mang tên Demo và fixture kiểm thử được giữ trong source; tên lớp không phải chữ hiển thị cho người dùng. Các mô tả mặc định cũ được chuẩn hóa khi hiển thị, không ghi đè nội dung riêng người dùng đã lưu.

## Có phải toàn bộ giao diện trước API/Firebase được dùng lại nguyên vẹn?

**Không.** Nhiều màn hình và thành phần vẫn được dùng lại, nhưng đã thêm nhánh API hoặc chuyển sang màn hình dành cho dữ liệu máy chủ. File cũ còn tồn tại không có nghĩa mọi luồng đang mở file đó khi chạy có API.

| Phần | Hiện trạng trong source |
|---|---|
| Trang chủ, bản đồ, nổi bật | Giữ cấu trúc và nhiều thành phần cũ; bổ sung danh mục, quyền và dữ liệu API. Lượt này đổi thanh công cụ và ảnh mặc định. |
| Đăng nhập/đăng ký | Giữ form SportMatch cũ; thêm Google/email xác minh, liên kết danh tính và vòng đời phiên. Lượt này bỏ thanh dư, ẩn phương thức Admin và phương thức chưa hỗ trợ trên bản API. |
| Lịch chọn sân và xác nhận | Dùng lại giao diện chọn lịch/xác nhận nhưng có nhánh dùng API để kiểm tra giá, chính sách và tạo đơn SQL. |
| Thanh toán đặt sân | Khác đáng kể: đơn API hiện thanh toán trực tiếp tại sân; đơn cục bộ đi qua luồng chuyển khoản/chứng từ cũ. |
| Chat/thông báo | Khi có API, route cũ mở ServerChatListScreen/ServerNoticeInboxScreen; dữ liệu và chức năng thuộc luồng máy chủ. Lượt này thiết kế lại lớp hiển thị đó. |
| Chủ sân/nhân viên/Admin | Dùng chung một phần layout cũ, thêm màn hình API cho nghiệp vụ; không khẳng định tất cả màn hình còn giống trước API. |
| Social/giải đấu | Có luồng API riêng cho đơn, chứng từ, trạng thái và kiểm tra quyền. Không suy ra cách thanh toán đặt sân từ hai luồng này. |

## Vì sao đặt sân hiện chỉ thấy thanh toán tại sân?

Trong `lib/screens/customer_checkout_screen.dart`, `_online` kiểm tra sân có thuộc API không. Khi đúng, `_continue()` gọi `sync.create(...)` rồi mở `SyncedBookingDetail`. Nhánh này không mở màn chuyển khoản và gửi ảnh chứng từ cũ. Ghi chú cho chủ sân và lựa chọn voucher của form cũ cũng đang bị ẩn ở nhánh API.

Khi không phải sân API, code vẫn tạo lịch cục bộ, gọi `startTransfer(...)` và mở luồng thanh toán trước đây. Các màn chuyển khoản, đếm hạn, ảnh chứng từ và thông tin dài hơn còn trong file. Không phải Firebase tự làm mất chúng.

API đặt sân trong `BookingsController.cs` có endpoint ghi nhận thu tại sân và trạng thái `unpaid_at_venue`/`paid_at_venue`; chưa có vòng đời chuyển khoản/chứng từ tương đương luồng đặt sân cũ. Social và giải đấu có endpoint chứng từ riêng, không tự áp dụng cho booking.

**Lượt này chỉ giải thích phần chênh lệch đó theo yêu cầu, không tự bổ sung hay đổi phương thức thanh toán.** Muốn khớp trải nghiệm cũ và vẫn đồng bộ hai máy thì cần đưa thông tin ngân hàng, upload/gửi chứng từ, xác nhận/từ chối, hạn thanh toán và thông báo vào API booking, sau đó nối các thành phần giao diện cũ vào. Chỉ cho quay về dữ liệu cục bộ sẽ làm mất mục tiêu đồng bộ.

## Vì sao chủ sân còn hai lối email?

Form Email quản lý + mật khẩu hiện xác thực tài khoản SportMatch/API cũ. Nút email đã xác minh dùng Firebase Authentication cho danh tính đã liên kết với tài khoản SQL. Đây là hai cơ chế xác thực đang cùng tồn tại trong giai đoạn chuyển đổi, không phải hai vai trò và không tự cấp quyền chủ sân. Google cũng phải liên kết đúng tài khoản và vượt kiểm tra vai trò trên API.

Giữ lối đã liên kết giúp chủ sân tiếp tục dùng tài khoản đã chuyển đổi. Về lâu dài có thể hợp nhất thành một trải nghiệm email khi đã chốt cách chuyển toàn bộ tài khoản cũ. Chưa tự xóa mật khẩu cũ hay thay cơ chế đăng nhập ở lượt chỉnh giao diện này.

## Kiểm tra và cách xem

- Nhóm hồi quy 1: **97 ca đạt** — đăng nhập, Firebase, chủ sân, đặt sân, trang chủ và khả năng dùng chữ lớn.
- Nhóm hồi quy 2: **79 ca đạt** — bố cục cuối, ảnh sân, tài khoản, social/giải đấu và chat/thông báo. Có ca chạy lại giữa hai nhóm, không cộng thành số kịch bản độc lập.
- Preview được tạo từ widget Flutter cho 402px/chữ 100% và 320px/chữ 200%, dùng API giả có kiểm soát; đã xem ảnh chat, thông báo, hồ sơ, trang chủ và form đăng nhập. Không dùng ảnh preview làm bằng chứng Google/email thật đã nghiệm thu.
- Log: `build/role_actions_tmp/ui-refresh-*.log`; preview: `build/previews/public-*.png`.
- Không build APK mới trong lượt này vì ổ C chỉ còn khoảng 124–200 MB. APK nghiệm thu trước đó chưa chứa giao diện mới. App đã cài trên điện thoại cần chạy/cài lại sau khi đủ dung lượng; nếu còn phiên Flutter gắn thiết bị, có thể hot restart để xem thay đổi Dart.
- Khi chạy lại điện thoại, giữ `--dart-define=API_BASE_URL=http://IP_MAY_TINH:5006`; máy ảo dùng `http://10.0.2.2:5006`. Không đổi địa chỉ API chỉ vì sửa giao diện.

Chốt kiểm tra cuối: nhóm ảnh/catalog/API booking **30 ca đạt**, sau khi sửa đúng ảnh mặc định của sân Công Thương trong nhánh API. lutter analyze --no-pub: **No issues found**. Không có thay đổi C# hoặc schema trong lượt này.

## Góp ý tiếp theo về trang chủ, Khám phá và Tài khoản

Đã bỏ tên/nút tài khoản khách trên đầu trang chủ, đồng thời bỏ hàng trống khi đã đăng nhập. Khám phá dùng chuông màu trắng trên nền xanh. Tài khoản khách/chủ sân/Admin bỏ cụm chat và chuông ở đầu trang; giữ các mục chức năng trong danh sách.

Admin có khác bản cục bộ: AdminDashboardScreen khi có bookingSync trả ServerSystemReportScreen(dashboard: true), tức bố cục Tổng quan hệ thống của API. ApprovalCenterScreen dùng ServerAdminReviewScreen; AdminManagementScreen dùng ServerAdminDirectory hoặc ServerEngagementScreen tùy nhóm. Bố cục cũ còn trong source nhưng không được mở ở những nhánh API đó. Lượt góp ý này chỉ giải thích, chưa khôi phục dashboard Admin về bố cục cũ.

Kiểm tra lượt góp ý: **23 ca UI chạy tuần tự đạt**, gồm vị trí cụm nút trang chủ, không hiện tên khách, chuông trắng Khám phá, không có cụm nút trên hồ sơ và chuyển tab Tài khoản. Lượt chạy song song trước đó bị Out of memory; đã chuyển sang chạy tuần tự không chụp ảnh. Không build APK. Các preview của lượt trước không phản ánh ba chi tiết vừa đổi.

Chốt lượt góp ý: lutter analyze --no-pub không có lỗi/cảnh báo. Chưa build APK mới do hạn chế dung lượng và bộ nhớ trên máy.
