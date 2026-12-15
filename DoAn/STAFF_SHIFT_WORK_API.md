# Nhân sự nâng cao qua API — bước 4

Cập nhật 25/11/2026. Dựa trên phần nhân viên/phân quyền/phân ca hiện có của SportMatch.
Flutter: `D:\PTUDDD\test_do_an`; API: `D:\PTUDDD\apiSportMatch\SportMatchAPI`.

## Những phần đã nối

- Nhân viên xin đổi thời gian ca của chính mình tại cùng cơ sở; nhập lý do và đề xuất
  ngày, giờ bắt đầu, số giờ. Ca gốc không thay đổi khi đang chờ.
- Chủ sân xem yêu cầu, duyệt hoặc từ chối với nhận xét. Nhân viên có thể rút yêu cầu đang chờ.
- Duyệt thành công cập nhật ca gốc, giữ lịch sử giờ cũ/giờ đề xuất và người/thời điểm xử lý.
- Nhân viên vào/ra ca bằng giờ máy chủ. Chủ sân xem kết quả; không giả danh nhân viên để chấm công.
- Lịch tuần cũ hiển thị trạng thái ca thực tế. Màn hình tác nghiệp có chuyển tuần,
  dữ liệu vào/ra, số phút vào muộn, lịch sử yêu cầu và lọc trạng thái.
- Khi màn hình tác nghiệp đang mở, tải lại khoảng 8 giây/lần; có kéo tải lại.
  Yêu cầu đổi ca phân trang 20 mục/trang; danh sách ca lấy theo tuần.

## Cách thử trong giao diện hiện có

1. Chạy lại API và Flutter sau khi cập nhật mã. Migration `20261125011851_StaffShiftWork`
   đã áp dụng trên database hiện tại, không cần tự chạy lại SQL.
2. Chủ sân `owner@nvh.demo` / mật khẩu demo ban đầu `Demo1234`:
   mở **Nhân viên → Phân ca**, chọn nhân viên, cơ sở đã phân công và ca tương lai.
   Sau đó mở **Yêu cầu đổi ca & chấm công** để xem ca và xét yêu cầu.
3. Nhân viên `0909000001`, `0909000002` hoặc `0909000003`, mật khẩu demo ban đầu
   `Demo1234`: đăng nhập ở lối vào nhân viên, mở **Đổi ca & chấm công**.
   Chuyển tới tuần có ca, bấm **Xin đổi ca**, nhập đề xuất và lý do ít nhất 5 ký tự.
   Quyền xem lịch `schedule` là điều kiện để thao tác ca của mình; không cần quyền điểm danh khách.
4. Trở lại chủ sân, trong **Yêu cầu đổi ca & chấm công**, chọn **Duyệt đổi ca** hoặc
   **Từ chối**, nhập nhận xét. Nhân viên tải lại hoặc đợi chu kỳ cập nhật để thấy kết quả.
   Lọc **Tất cả/Đã duyệt/Từ chối/Đã rút** để xem lịch sử.
5. Chấm công thử với ca hôm nay: **Vào ca** chỉ mở từ 15 phút trước giờ bắt đầu
   đến trước giờ kết thúc. Cần xác nhận trước khi ghi nhận. **Ra ca** chỉ mở sau
   giờ kết thúc và khi đã vào ca. Chủ sân xem cùng thời điểm trong màn hình nhân sự.

Ví dụ ca 08:00–10:00: vào ca được từ 07:45 đến trước 10:00; ra ca từ 10:00.
Nếu chỉ có ca tương lai, nút vào ca chưa mở là đúng. Bộ test dùng fixture riêng để
kiểm tra ranh giới thời gian; không có nút đổi giờ máy chủ trong app.
Phần thử máy ảo cùng điện thoại thật được để người dùng kiểm tra sau theo yêu cầu.

## Quy tắc máy chủ

- Nhân viên chỉ thao tác ca của mình ở cơ sở còn được giao quyền `schedule`.
  Chủ sân chỉ xét nhân viên trực thuộc. Khách/admin/chủ sân khác không có quyền qua luồng này.
- Chỉ xin đổi ca chưa hủy, chưa vào ca, còn ở tương lai. Đề xuất 1–12 giờ nguyên,
  bắt đầu vào giờ tròn, trong 90 ngày tới và trong giờ mở cửa của cơ sở.
  Khung giờ đề xuất phải khác ca gốc; mỗi ca chỉ có một yêu cầu chờ duyệt.
- Kiểm tra trùng ca ở tất cả cơ sở của cùng nhân viên, cả khi gửi lẫn khi duyệt.
  Đề xuất đang chờ chưa chiếm ca mới. Nếu phát sinh ca trùng sau khi gửi, không duyệt được;
  chủ sân có thể từ chối và nhân viên gửi đề xuất khác.
- Khóa ghi theo nhân viên dùng chung với phân ca/phân quyền; xét giờ cơ sở sử dụng
  thêm khóa cơ sở. Rowversion chặn ghi đè phiên bản cũ. Các thao tác có requestId để gửi lại an toàn.
- Hủy ca gốc đóng yêu cầu chờ liên quan. Vào ca cũng đóng yêu cầu chờ vì ca đã bắt đầu thực hiện.
  Không hủy hoặc đổi thời gian ca đã chấm công vào.
- Thời điểm chấm công lấy UTC từ API, hiển thị múi giờ Việt Nam. Client không cung cấp timestamp.
  Không vào/ra lặp để thay thời điểm đã ghi nhận. Gỡ phân công cơ sở bị chặn khi còn ca tương lai,
  ca đang diễn ra hoặc ca đã vào nhưng chưa ra; dữ liệu lịch sử được giữ khi khóa nhân viên.

## Database và mã nguồn

- `StaffShifts`: thêm CheckedInAt, CheckedOutAt, CheckInRequestId, CheckOutRequestId;
  giữ Revision và ràng buộc SQL về trình tự vào/ra ca.
- `ShiftChanges`: ca/nhân viên, bản chụp thời gian cũ, phiên bản ca gốc, đề xuất,
  lý do, pending/approved/rejected/withdrawn, người/thời điểm xét, nhận xét, requestId và rowversion.
- API: `Controllers/ShiftWorkController.cs`, `Data/ShiftWork.cs`; bổ sung vào StaffController/DbContext.
- Flutter: `lib/online/shift_work_api.dart`, `shift_work_views.dart`, tích hợp `staff_views.dart`.
  Màn hình và dữ liệu nhân sự cục bộ cũ không bị tự chuyển lên SQL.
- GET `/api/staff/shift-changes?state=pending&page=1`.
  POST `/api/staff/shifts/{id}/change`, `/api/staff/shift-changes/{id}/decision`,
  `/api/staff/shift-changes/{id}/withdraw`, `/api/staff/shifts/{id}/clock/in|out`.
  GET lịch ca hiện có hỗ trợ `from`/`to`, trả thêm trạng thái và cờ cho phép vào/ra.

## Kiểm chứng và giới hạn

- `scripts/Test-ShiftWorkApi.ps1 -ClockFixture`: 45 kiểm tra SQL/API đạt,
  gồm hai yêu cầu đồng thời, chống vượt quyền, kiểm tra trùng lại khi duyệt,
  giữ ca cũ/lịch sử, chấm công theo giờ server và gửi lại cùng yêu cầu.
- Hồi quy `scripts/Test-StaffApi.ps1 -AttendanceFixture`: 49 kiểm tra quyền,
  phân ca, điểm danh khách, thu/hoàn và báo cáo đạt.
- `test/shift_work_test.dart`, `staff_api_test.dart`, `employee_shift_calendar_test.dart`
  có 22 kiểm thử đạt, kiểm tra điều hướng cũ, validation, gửi lại, xung đột, đăng xuất, lịch tuần và bố cục chữ lớn.
- Chạy lại 9 kiểm thử mới sau sửa cuối: đều đạt; đã xem ảnh đầu/cuối trang 320px với chữ gấp đôi.
- Flutter analyze không còn lỗi/cảnh báo; .NET build 0 lỗi/cảnh báo, model khớp migration; APK debug android-x64 build thành công.
- Fixture nhân viên và cơ sở được vô hiệu hóa sau khi kiểm tra, lịch sử giữ để đối chiếu.
- Đây là xin điều chỉnh giờ của ca mình; chưa phải hoán đổi hai ca giữa hai nhân viên.
  Chưa có định vị/GPS, xác minh người chấm công, tính lương, duyệt công bù hoặc tự kết luận vắng mặt.
  Chấm công nhân viên không thay đổi quyền điểm danh khách nhận sân.

Bước tiếp theo trong lộ trình là **bước 5: chuyển vé social sang API**. Chưa thêm Firebase.

