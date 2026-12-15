# Hủy lịch và hoàn tiền qua API — bước 3

Luồng này áp dụng cho các đơn đặt sân SQL Server. Đơn demo cục bộ vẫn theo luồng cũ. Mở API profile `lan-demo`, chạy Flutter như hướng dẫn trong `ONLINE_BOOKING.md`.

## Chính sách và số tiền

Chủ sân vào **Sân của tôi → Chỉnh sửa → Chỉnh chính sách hủy**. Có bốn giá trị: mốc hủy sớm (1–168 giờ), thời hạn tối thiểu trước giờ chơi (0 đến mốc sớm), tỷ lệ hoàn sớm (0–100%), tỷ lệ hoàn muộn (0 đến tỷ lệ hoàn sớm).

Mặc định giống lớp CancellationPolicy hiện có: trước ít nhất 2 giờ hoàn 95%, muộn hơn hoàn 50%, chỉ nhận trước giờ chơi. Ví dụ đơn đã thu 120.000đ: hoàn sớm 114.000đ, muộn 60.000đ. Các tỷ lệ và thời hạn có thể được chủ sân cấu hình cho đơn mới.

Mỗi đơn chốt chính sách khi được tạo. Đổi chính sách cơ sở không sửa các đơn cũ. App gửi chính sách đã hiển thị khi đặt; nếu máy chủ đã đổi chính sách, phải tải lại và xác nhận trước khi tạo đơn.

Máy chủ chốt số tiền hoàn tại thời điểm nhận yêu cầu hủy hợp lệ. Số tiền được làm tròn xuống đến đồng. Nếu số dự kiến trên app khác máy chủ (ví dụ vừa qua mốc 2 giờ), yêu cầu bị từ chối để khách xác nhận lại. Đơn chưa thu luôn có tiền hoàn bằng 0; chính sách hoàn 0% được lưu đúng, không bị thay bằng mặc định.

## Cách thử

1. Khách đăng nhập `0901234567`, mật khẩu `Demo1234`, đặt lịch còn ở tương lai. Vào **Tài khoản → Lịch đặt sân → Xem chi tiết**.
2. Bấm **Yêu cầu hủy lịch**, nhập lý do từ 5–300 ký tự, xem chính sách/số tiền dự kiến và đánh dấu đồng ý. Sân vẫn bị giữ trong khi chờ duyệt.
3. Chủ sân đăng nhập quản lý bằng `owner@nvh.demo`, mật khẩu `Demo1234`. Mở đơn trong **Chi tiết đặt sân** hoặc **Lịch sân**.
4. Chọn **Duyệt hủy và trả chỗ** hoặc **Từ chối yêu cầu hủy**, nhập ghi chú xử lý. Duyệt hủy trả ô giờ trong cùng giao dịch SQL; khách khác có thể đặt lại nếu giờ còn khả dụng. Từ chối giữ nguyên lịch và tiền đã thu. Khách có thể gửi yêu cầu mới nếu vẫn còn hạn.
5. Với đơn đã thu và có tiền cần hoàn: sau khi thực sự trả tiền cho khách, chủ sân bấm **Ghi nhận đã hoàn …**, chọn tiền mặt/chuyển khoản thủ công, nhập mã giao dịch hoặc ghi chú từ 5–100 ký tự, xác nhận đã hoàn rồi lưu.
6. Khách thấy **Đã hủy · Chờ hoàn tiền**, sau đó **Đã hủy · Đã hoàn tiền** cùng hình thức và thông tin xác nhận. Đơn chưa thu hoặc chính sách hoàn 0% không có tác vụ hoàn tiền.

Hệ thống ghi nhận việc chủ sân khai báo đã hoàn; không tự chuyển tiền, không gọi ngân hàng hay xác minh giao dịch ngân hàng. Khách và chủ sân cần thống nhất cách nhận tiền trước khi chủ sân ghi nhận. Chưa hỗ trợ hoàn một phần nhiều đợt hoặc tải ảnh chứng từ hoàn tiền.

## Trạng thái và bảo vệ dữ liệu

| Thao tác | Trạng thái / ảnh hưởng |
| --- | --- |
| Khách gửi yêu cầu | `requested`, giữ chỗ, tạm chặn ghi nhận thu |
| Chủ sân từ chối | `rejected`, giữ lịch, lưu lý do |
| Chủ sân duyệt | `approved`, đơn `cancelled`, trả chỗ |
| Cần hoàn nhưng chưa ghi nhận | `refundStatus=pending` |
| Đã ghi nhận hoàn | `refundStatus=completed`, lưu thời gian, người xử lý, phương thức và tham chiếu |

Mỗi thao tác có UUID để thử lại an toàn, rowversion để chặn dữ liệu cũ và kiểm tra quyền sở hữu trên API. Hủy/duyệt/hoàn sử dụng cùng khóa giao dịch theo cơ sở với đặt sân/khóa giờ. Hai yêu cầu hoàn tiền đồng thời không được ghi nhận hai lần. Không ghi nhận thu trên đơn đã hủy hay đang chờ duyệt hủy.

Các màn hình tự cập nhật khoảng 8 giây khi đang mở. Khi lỗi mạng chưa rõ kết quả, thử lại giữ cùng mã; khi gặp dữ liệu cũ, quay lại cập nhật lịch trước khi thao tác mới.

## API và database

- `PUT /api/owner/venues/{id}/cancellation-policy`: revision, thresholdHours, minimumHours, earlyPercent, latePercent.
- `POST /api/bookings/{id}/cancellation`: requestId, revision, reason, expectedRefundAmount (app hiện tại có gửi).
- `POST /api/bookings/{id}/cancellation/review`: requestId, revision, approve, note.
- `POST /api/bookings/{id}/refund`: requestId, revision, method (`cash`/`transfer`), reference.

Các trường snapshot chính sách, yêu cầu/quyết định hủy và hoàn tiền được bổ sung vào Venues/Bookings bằng migration BookingCancellation. Database hiện tại đã được cập nhật, không cần xóa hoặc tạo lại. `schema.sql` ở project API đã được sinh lại.

`scripts/Test-CancellationApi.ps1` kiểm thử SQL thật bằng một cơ sở riêng, sau đó tạm ngừng cơ sở đó và giữ các đơn làm bằng chứng. Bao gồm quyền sở hữu, giữ/trả chỗ, thử lại, hoàn sớm/muộn, thời hạn, 0%, thay đổi số dự kiến và hoàn đồng thời. Flutter có `test/cancellation_api_test.dart` cùng các bài hồi quy đặt sân/quản lý.

Bước tiếp theo là đưa nhân viên, quyền thu/hoàn được phân công và báo cáo doanh thu/đối soát sang cùng API. Báo cáo tài chính demo hiện chưa dùng làm đối soát các đơn SQL Server.
