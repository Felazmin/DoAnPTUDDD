# Đồng bộ trải nghiệm cũ với API — bước 1 đến 4

Ngày cập nhật: 28/11/2026.

## Phạm vi đã hoàn thành

| Bước | Vai trò | Thay đổi |
| --- | --- | --- |
| 1 | Admin | Dùng lại bố cục Dashboard quen thuộc: bộ chọn kỳ, thẻ thống kê, biểu đồ, hồ sơ chờ duyệt và lối vào quản lý. Số liệu lấy từ báo cáo API/SQL. |
| 2 | Khách hàng | Lịch đặt có bộ lọc trạng thái/môn/ngày, thẻ sân và trang chi tiết chia thành thông tin lịch, người đặt, thanh toán, chính sách hủy. Hộp thông báo có Tất cả/Chưa đọc. Các thao tác vẫn gọi API. |
| 3 | Nhân viên | Giữ lịch tuần và chọn ngày để đến chi tiết ca; làm rõ quyền được cấp và nhóm công việc. Thẻ lịch sân dùng cách trình bày thống nhất; thu tiền/điểm danh tiếp tục kiểm tra quyền API. |
| 4 | Chủ sân | Hồ sơ lấy số cơ sở và nhân viên hoạt động từ API. Dashboard lấy lịch, thu ròng và số chưa thanh toán từ báo cáo SQL theo cơ sở được chọn. Không dùng số lượng mẫu lưu cục bộ. |

Các bố cục cục bộ vẫn được giữ cho chế độ cục bộ. Trong chế độ API, phần vừa sửa không lấy số liệu cục bộ thay thế khi mạng lỗi: hiển thị trạng thái tải/lỗi và cho thử lại. Nhãn chủ sân không khẳng định đã xác minh danh tính khi API chưa cung cấp thông tin đó.

## Nguồn dữ liệu và giới hạn

- `/api/reports/summary`: thống kê theo kỳ và phạm vi quyền; tổng lịch chủ sân không bị tính từ danh sách chỉ tải tối đa 100 lịch.
- `/api/owner/venues`, `/api/owner/employees`: cơ sở thuộc quyền quản lý, nhân viên và quyền được cấp.
- Lịch đặt khách hàng hiện hiển thị tối đa 100 lịch gần nhất, có ghi rõ trên màn hình.
- Tỷ lệ lấp đầy dùng giờ đặt và sức chứa theo giờ mở cửa/sân hoạt động hiện có.
- Lượt sử dụng trên Dashboard Admin gồm lịch sân, vé social và đăng ký giải; không được hiểu là chỉ số lịch sân.
- Các chỉ số API chưa cung cấp không được gán số giả. Phí nền tảng hiển thị dấu gạch.
- Có cập nhật theo sự kiện trực tiếp, tải lại khi quay lại app và kiểm tra định kỳ dự phòng. Phản hồi của phiên cũ không được hiển thị sau khi đổi tài khoản.

## Kiểm thử

- 52 ca trong nhóm API/giao diện đồng bộ chính đạt, gồm 9 ca mới cho bốn vai trò, quyền chỉ xem, báo cáo tổng không phụ thuộc độ dài danh sách và đổi tài khoản khi yêu cầu đang tải.
- 98 ca mở rộng đạt: giao diện công khai, Dashboard/báo cáo Admin, tài khoản khách, checkout cũ, quản lý chủ sân và lịch tuần nhân viên.
- Đã kiểm tra ảnh render ở chiều rộng 402 với chữ thường và 320 với cỡ chữ 200%; sửa tràn hàng bộ lọc và nút chi tiết.
- Đây là kiểm thử tự động có dữ liệu giả lập và kiểm tra hồi quy; chưa thay thế thử nghiệm hai thiết bị thật của người dùng.

Log: `build/role_actions_tmp/experience-final-regression.log` và `build/role_actions_tmp/experience-broader.log`. Ảnh: `build/previews/experience-*.png`.

## Tự kiểm tra trên app

1. Khởi động API, mở app với API_BASE_URL đúng cho thiết bị; dùng lại cấu hình Firebase hiện có.
2. Admin: mở Dashboard, đổi kỳ thống kê; vào cơ sở, người dùng, hồ sơ chờ duyệt và hỗ trợ. Đối chiếu số liệu cùng kỳ với báo cáo.
3. Khách: mở lịch đặt, lọc trạng thái/môn/ngày, mở chi tiết; vào thông báo, chuyển Tất cả/Chưa đọc và đánh dấu đã đọc.
4. Nhân viên: thử lần lượt tài khoản chỉ xem, có điểm danh và có thu tiền. Xem lịch tuần, chọn ngày có ca; xác nhận nút nghiệp vụ chỉ xuất hiện khi được cấp quyền.
5. Chủ sân: mở hồ sơ, đối chiếu số cơ sở/nhân viên với danh sách quản lý; đổi cơ sở tại Dashboard và xem số lịch, tiền, lịch chưa thanh toán tương ứng.
6. Hai thiết bị: khách đặt lịch tại cơ sở của chủ sân; kiểm tra lịch/thống kê phía chủ sân và nhân viên có quyền. Thử mất mạng và đổi tài khoản để chắc chắn không hiện số liệu của tài khoản trước.

## Chưa nằm trong bốn bước này

Chưa chuyển luồng chuyển khoản, tải chứng từ, ưu đãi, ví hay đối soát sang API. Thanh toán của luồng đặt sân API hiện vẫn là thanh toán tại sân. Việc khôi phục cách trình bày không tự làm các chức năng thanh toán cục bộ đó hoạt động trên SQL. Không sửa schema hoặc backend trong đợt này. Cần chạy lại app từ mã mới để thấy thay đổi; APK cài trước đợt sửa không tự cập nhật.

Kiểm tra mã cuối: flutter analyze --no-pub đạt, No issues found. git diff --check không có lỗi khoảng trắng.


## Làm rõ danh sách quản lý Admin — 28/11/2026

- Không phải cả năm tab đã khôi phục nguyên bố cục cũ: Tổng quan dùng bố cục Dashboard đã khôi phục; Quản lý, Duyệt và Báo cáo sử dụng các màn hình API; Tài khoản giữ phần lớn bố cục cũ (đổi mật khẩu nối API).
- Quản lý sân/chủ sân/người dùng có thẻ thông tin rõ nhãn, vai trò tiếng Việt, trạng thái khóa và mã hồ sơ trong Thông tin đối chiếu. Trạng thái duyệt và khả năng nhận đặt của cơ sở được trình bày riêng.
- Tìm kiếm, bộ lọc trạng thái/vai trò và tùy chọn ẩn tên có nhãn kiểm thử chỉ áp dụng trong trang hiện tại (20 hồ sơ/trang); tổng hồ sơ máy chủ vẫn hiển thị riêng.
- Nhãn kiểm thử được nhận diện từ tên đã lưu, không phải trường xác minh do máy chủ cung cấp. Không suy đoán từ email hoặc tự đổi tên hồ sơ. Nhãn không tự đổi trạng thái duyệt/khóa. Dữ liệu SQL không bị sửa/xóa trong lần chỉnh giao diện này.
- Khóa/mở khóa tiếp tục dùng API có revision, quyền admin, lý do và mật khẩu xác nhận. Lỗi tải có nút thử lại và không giữ danh sách lỗi từ lần tải trước.
- Đã đạt 9 ca mới (admin_directory_test.dart) và 41 ca hồi quy quản lý/duyệt. Đã xem ảnh render ở 402px chữ thường và 320px chữ 200%. Nhật ký: build/role_actions_tmp/admin-directory-final2.log và admin-directory-tests2.log.
- Tự kiểm tra: vào Admin → Quản lý → đổi nhóm hồ sơ → thử từ khóa/bộ lọc → mở Thông tin đối chiếu → thử hủy hộp thoại khóa. Chuyển trang để tra các hồ sơ ngoài trang đang xem.

Kiểm tra mã phần quản lý Admin: phân tích ba tệp thay đổi đạt No issues found; git diff --check đạt. Phân tích toàn dự án đã dừng do chạy kéo dài trong điều kiện thiếu tài nguyên.

