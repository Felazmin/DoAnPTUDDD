# Bước 6 — Ưu đãi đặt sân

Cập nhật 28/11/2026, tiếp tục từ source đã tích hợp trước khi phiên bị ngắt.

## Chức năng

- Khách xem ví mã từ API, tìm kiếm/phân trang hoặc nhập mã tại màn xác nhận đặt sân. Máy chủ quote và kiểm tra lại điều kiện khi tạo lịch.
- Chủ sân tạo/sửa/tạm ngưng mã trong tab Ưu đãi; admin mở Quản lý ưu đãi từ Dashboard. Mã chủ sân giới hạn theo chủ sở hữu; mã admin có thể áp dụng toàn hệ thống.
- Hỗ trợ giảm phần trăm có trần hoặc giảm số tiền, đơn tối thiểu, khoảng ngày theo giờ Việt Nam, giới hạn tổng và từng khách, phạm vi cơ sở/môn.
- Một lịch dùng một mã. Máy chủ tính tiền và lưu snapshot subtotal/discount/code/title; sửa chiến dịch không sửa hợp đồng lịch cũ.
- Giữ lượt từ khi tạo lịch. Chỉ trả lượt khi yêu cầu hủy được duyệt, không trả ngay khi gửi yêu cầu hoặc bị từ chối. Hoàn tiền tính từ Booking.Total sau giảm giá.
- Khóa giao dịch theo mã ngăn vượt lượt khi đặt đồng thời. Mã yêu cầu và revision bảo vệ gửi lại/điều kiện cũ.
- Chế độ cục bộ vẫn dùng luồng ưu đãi cũ. Chế độ API không lấy mã cục bộ làm dữ liệu thay thế khi tải lỗi.
- Khi kết quả lưu chưa rõ do mất mạng, form giữ nguyên nội dung/mã yêu cầu để thử lại. Checkout nhận voucher_unavailable sẽ bỏ mã, yêu cầu xác nhận điều khoản lại và cho chọn mã khác hoặc đặt không dùng mã.

## Kiểm tra khi tiếp tục phiên

- Backend build lại đạt 0 lỗi, 0 cảnh báo.
- 69 kiểm thử Flutter đạt: 10 ca voucher online mới và hồi quy thanh toán, checkout, hủy/hoàn, ưu đãi cục bộ. Bao gồm gửi đồng thời snapshot voucher/ngân hàng, xử lý mã hết lượt, thử lại cùng yêu cầu khi mất phản hồi, bỏ phản hồi ví cũ sau đăng xuất và bố cục 402px/100%, 320px/200%.
- Log: build/role_actions_tmp/voucher-recovery-tests.log. Kiểm tra render riêng: voucher-recovery-visual.log; ảnh build/previews/voucher-recovery-*.png.
- Kết quả HTTP 51 ca đạt thuộc phiên trước, log build/role_actions_tmp/step6-http2.log. Không ghi nhận đó là lượt HTTP mới; phiên tiếp tục chưa chạy harness SQL/API để tránh tự thay đổi cấu trúc database.
- Đã hoàn thiện lint và nhãn phạm vi cơ sở chữ lớn. Đây là kiểm thử tự động; chưa thay cho thử nghiệm hai thiết bị hoặc giao dịch chuyển khoản thực tế.

## Database — đã áp dụng migration theo xác nhận người dùng

Ngày 28/11/2026, đã áp dụng 20261127211622_BookingVouchers vào SportMatchDb sau khi người dùng cho phép sao lưu và migration.

- Sao lưu COPY_ONLY/CHECKSUM; RESTORE VERIFYONLY WITH CHECKSUM đạt. Bản sao lưu: D:\PTUDDD\SportMatch_Backups\SportMatch_Before_BookingVouchers_20261128_8269ae5ba75e4484ac454871ff2322d3.bak.
- Script API scripts/BookingVouchers.sql tạo BookingVoucherCampaign và BookingVoucherUse, index/check constraint/khóa ngoại và ghi lịch sử EF. Không thay đổi cấu trúc bảng nghiệp vụ cũ, không seed hoặc thêm ngân hàng/mã ưu đãi mẫu.
- 53 bảng nghiệp vụ cũ có số dòng và checksum tổng hợp khớp trước/sau. Tổng vẫn 82 tài khoản, 101 lịch đặt, 58 cơ sở. Hai bảng voucher mới có 0 dòng.
- Sáu khóa ngoại mới đang bật và trusted; DBCC CHECKDB không báo lỗi. EF migrations list nhận BookingVouchers là đã áp dụng.
- Đối chiếu lưu tại thư mục làm việc: voucher_migration_before.txt và voucher_migration_after.txt. Checksum tổng hợp là kiểm tra đối chiếu, không thay cho so sánh từng byte dữ liệu.

Bước database đã hoàn tất. Cần chạy lại API và hot restart Flutter để dùng code mới rồi kiểm tra nghiệp vụ trên thiết bị. Chưa khởi động lại tiến trình API/Flutter, build/cài APK hoặc thực hiện giao dịch thử trên dữ liệu chính trong bước migration này.

Giữ quy tắc trả lượt khi chủ sân duyệt hủy; số tiền hoàn tính trên Booking.Total sau giảm giá. Không chạy lại integrate_backend.py/integrate_flutter.py trên source đã tích hợp vì script không được thiết kế để chạy lặp.
