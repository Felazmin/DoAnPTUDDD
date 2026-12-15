# Kiểm tra thiết bị cho bước 8

Ngày 28/11/2026. Các ca sau chưa được đánh dấu đạt bằng kiểm thử tự động. Dùng tài khoản thử đã thống nhất; không gửi mật khẩu hoặc mã xác minh vào báo cáo.

| Mã | Thực hiện | Điều kiện đạt |
| --- | --- | --- |
| D01 | Chạy API profile lan-demo cổng 5006 và mở /health/database từ máy tính, rồi điện thoại qua IP LAN. | Cả hai truy cập được; schema ready; không dùng 10.0.2.2 trên điện thoại thật. |
| D02 | Khách và chủ sân/nhân viên được cấp quyền dùng hai thiết bị; đặt cùng khung giờ. | Chỉ một lịch chiếm slot; máy kia cập nhật; nhân viên chỉ xem không được thu tiền/điểm danh. |
| D03 | Mất mạng lúc xác nhận đặt sân/lưu loại sân/gửi chứng từ; bật mạng và thử lại. | Không tạo trùng hoặc trừ voucher lần hai; kết quả không rõ giữ nguyên request; không lấy dữ liệu cục bộ làm số liệu API. |
| D04 | Hai chủ thể mở cùng loại sân/yêu cầu hủy/chứng từ; thực hiện quyết định trái nhau. | Quyết định cũ bị từ chối, cần tải lại; không thu hoặc hoàn tiền hai lần. |
| D05 | Chủ sân tự cấu hình ngân hàng nhận thanh toán; khách dùng voucher, chuyển khoản thử có đối chiếu, gửi ảnh; người có quyền duyệt. | Số tiền theo giá sau giảm; ảnh chờ duyệt chưa tính là đã trả; người không có quyền không đọc ảnh/ngân hàng. Chỉ thử chuyển tiền khi chủ tài khoản đồng ý. |
| D06 | Gửi yêu cầu hủy lịch có voucher → từ chối; sau đó gửi lại và duyệt hủy. | Từ chối giữ lượt; duyệt hủy trả lượt; tiền hoàn tính theo chính sách trên giá sau giảm; ghi nhận hoàn là thao tác riêng sau khi thực hoàn. |
| D07 | Đổi tài khoản khi trang danh sách/chi tiết đang tải; đăng xuất lúc offline rồi bật mạng. | Không hiển thị dữ liệu/phản hồi hoặc nhận thông báo của tài khoản trước; thu hồi phiên được gửi lại. |
| D08 | Google/email Firebase thật: hủy đăng nhập, thư xác minh, đặt lại mật khẩu và liên kết tài khoản cũ. | Giữ SQL ID/lịch/quyền, không tự gộp tài khoản; chưa xác minh chưa có phiên nghiệp vụ. Chi tiết M01–M03 của docs/acceptance9/MANUAL_CHECKLIST.md. |
| D09 | FCM khi app mở, nền, vuốt khỏi đa nhiệm và bấm thông báo; thử đăng xuất một máy/tất cả máy. | Đúng người và đúng chi tiết được phép; không nhầm force-stop với vuốt app; thiết bị/phiên đã thu hồi không dùng lại được. |
| D10 | Trên điện thoại dùng ảnh, chứng từ và ghi âm tại nơi chức năng yêu cầu; thử cỡ chữ 200%. | Quyền chỉ hỏi khi cần; đọc/phát được; không lẫn tài khoản; nút và nội dung vẫn dùng được. |

Ghi mỗi kết quả: mã ca, ngày/thiết bị/Android, URL API, vai trò/tài khoản thử, bước tái hiện, Đạt/Chưa đạt, ảnh/video và thông báo lỗi. Giữ riêng thông tin ngân hàng/chứng từ; không đưa token hoặc mật khẩu vào báo cáo.

Các chức năng điểm thưởng, Academy và chi trả ngân hàng tự động không được ghi là đã nối API. Danh mục loại sân hiện độc lập, chưa gắn vào hồ sơ/court hiện hữu.
