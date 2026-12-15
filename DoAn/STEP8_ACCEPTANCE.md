# Bước 8 — Rà dữ liệu và nghiệm thu

Ngày 28/11/2026. Đây là bước 8 sau đợt hoàn thiện từng vai trò và voucher, không phải bước 8 trong lộ trình API/Firebase cũ.

## Phạm vi và kết luận dữ liệu

- Database chính: SportMatchDb; 82 tài khoản, 101 lịch đặt, 58 cơ sở, 26 migration đến RoleCourtTypesStep7.
- Rà 32 quy tắc về lịch/slot, voucher, hủy/hoàn, chứng từ, quyền nhân viên, cơ sở và ràng buộc SQL. Sau sửa slot lịch sử, không còn phát hiện lỗi nhất quán trong bộ quy tắc này. Điều này không khẳng định mọi dữ liệu nghiệp vụ đã được con người xác minh.
- 148 file đang được SQL tham chiếu đã được kiểm tra tồn tại, kích thước và SHA256: 80 media chưa đánh dấu xóa, 30 ảnh social, 36 ảnh giải đấu, 2 file chat. Tất cả khớp; chưa có chứng từ chuyển khoản đặt sân trong database chính.
- Không thay đổi phân quyền, mật khẩu, hồ sơ người dùng, trạng thái cơ sở, giá, lịch/tiền/voucher hoặc cấu trúc database trong bước 8. Không xóa tài khoản/cơ sở kiểm thử.

## Phân biệt dữ liệu minh họa và hồ sơ thử

- Xác định 8 tài khoản seed từ source: Admin, 2 khách, 2 chủ sân và 3 nhân viên. Đây là tài khoản phục vụ phát triển/demo, không phải bằng chứng danh tính thực.
- 58 tài khoản mang tín hiệu kiểm thử trong tên (23 khách, 34 nhân viên, 1 chủ sân); 9 đang active. Nhóm này có giao với tài khoản seed, không cộng hai nhóm thành tổng riêng biệt.
- 41 cơ sở mang nhãn kiểm thử; không cơ sở nào trong nhóm này đang công khai nhận đặt theo điều kiện API.
- Các số trên là nhận diện theo tên/source; database chưa có trường phân loại chính thức IsTest. Không khẳng định hồ sơ không mang nhãn kiểm thử là hồ sơ thực và không tự đổi tên, khóa hoặc xóa để làm đẹp dữ liệu.
- Admin vẫn có chức năng ẩn tên có nhãn kiểm thử trên trang danh sách đang xem, không phải phân loại toàn bộ database hoặc bộ lọc server theo metadata.

## Bất nhất lịch sử đã xử lý

Phát hiện 16 slot giữ ngày/giờ cũ trong khi lịch đã được fixture kiểm thử dịch sang quá khứ, và 2 lịch minh họa đã hoàn thành thiếu slot. Các script cũ Test-StaffApi.ps1/Test-EngagementIsolation.ps1 có thao tác điều chỉnh thời gian booking trực tiếp, phù hợp mẫu lỗi quan sát; không có đầy đủ nhật ký để quy tuyệt đối từng dòng cho một lần chạy cụ thể.

- 16 slot lệch thuộc cơ sở kiểm thử đã ngừng hoạt động. Hai lịch thiếu slot tại cơ sở minh họa đã hoàn thành. Các lịch demo Công Thương ngày 28–29/11 không thuộc nhóm lỗi.
- Lấy snapshot Booking hiện có làm dữ liệu chuẩn cho slot; không có xung đột với booking hoặc CourtBlocks tại slot đích.
- Đã tạo backup COPY_ONLY/CHECKSUM, VERIFYONLY WITH CHECKSUM đạt trước khi sửa. Đường dẫn chính xác được ghi trong docs/acceptance8/results.json và thư mục làm việc step8_acceptance/slot-repair-backup-path.txt.
- Trong một giao dịch có khóa cơ sở, kiểm tra rowversion và số dòng cố định: thay 16 slot sai, thêm 2 slot thiếu. BookingSlots từ 78 thành 80 dòng; không đổi ngày/giờ/trạng thái/số tiền trên Booking.
- Đối chiếu fingerprint trước/sau: chỉ BookingSlots thay đổi; 55 bảng nghiệp vụ khác khớp số dòng/checksum tổng hợp. Đây là đối chiếu tổng hợp, không phải so sánh từng byte.
- Rà lại 32 quy tắc và DBCC CHECKDB không báo lỗi nhất quán/toàn vẹn.
- SQL review tại scripts/Step8-HistoricalFixtureSlots.review.sql mặc định @Apply=0. Phương án đã áp dụng; không chạy lại bản áp dụng, không dùng để sửa lịch khác.

## Dữ liệu thiếu hoặc điều kiện demo chưa thiết lập

| Mục | Hiện trạng và cách xử lý |
| --- | --- |
| Ngày đăng ký | 59 tài khoản chưa có RegisteredAt; 8 đang active là các tài khoản seed. Không tự suy ra ngày đăng ký. Báo cáo đã phân biệt tài khoản không có ngày. |
| Ảnh bìa | Cơ sở Công Thương chưa có CoverFileId. Không tự gán ảnh hoặc coi ảnh mẫu là ảnh xác minh cơ sở; chủ sân có thể tải ảnh hợp lệ bằng UI. |
| Chuyển khoản đặt sân | Chưa có ngân hàng nhận thanh toán được bật. Chủ sân phải tự nhập thông tin thật nếu muốn thử luồng này; không nạp ngân hàng/chứng từ giả vào database chính. |
| Voucher | Database chính chưa có chiến dịch. Chủ sân/Admin tạo qua UI nếu muốn demo; quota và hoàn tiền được kiểm thử trên database riêng. |
| Loại sân | Danh mục SQL mới đang rỗng. Chủ sân đề xuất và Admin duyệt bằng UI; không tự nhập danh mục cục bộ thành dữ liệu thật. |
| Social và giải đấu | Ngày 28–29/11 chưa có social đang bật; có giải đấu đang bật trong dữ liệu. Trạng thái bật không thay thế việc kiểm tra thời gian/đăng ký/điều kiện công khai trên app. |
| Khách và nhân viên | Mỗi ngày 28–29/11 có 2 lịch chưa hủy tại Công Thương và 3 ca; giữ nguyên dữ liệu chuẩn bị ở STEP5_DATA_20261128.md. |

Các mục tùy chọn/chưa thiết lập không được tự điền dữ liệu giả và không mặc định là lỗi schema.

## Kiểm thử kỹ thuật

- HTTP trên 4 database mới, riêng biệt: thanh toán 43, voucher 51, vai trò 33, đồng thời 11 — tổng 138 kiểm tra đạt. Không chạy các bộ cũ có SQL trỏ trực tiếp SportMatchDb trên dữ liệu chính.
- Kiểm tra đồng thời mới: cùng request tạo loại sân chỉ có một bản ghi; hai quyết định Admin cùng revision chỉ một quyết định được nhận; hai lần tạo lịch cùng request tạo một lịch; hai lần ghi nhận hoàn tiền chỉ một lần thành công.
- Kiểm tra voucher gồm giới hạn tổng/từng khách khi đặt đồng thời, gửi lại không trừ thêm lượt, từ chối hủy không trả lượt, duyệt hủy trả lượt, duyệt lặp không trả thêm và hoàn 95% của 108.000đ = 102.600đ sau giảm.
- Mất mạng/timeout/mất phản hồi và đổi tài khoản được kiểm tra tự động bằng fake/MockClient; không gọi đó là thử tắt Wi-Fi trên hai thiết bị thật.
- Lượt Flutter đầu: 1.648 đạt, 5 lỗi, 1 ca live bỏ qua. Năm lỗi do nhãn cũ, fixture chưa cung cấp endpoint báo cáo tổng hợp và khởi tạo profile bất đồng bộ trong test. Đã sửa bốn file test, giữ nguyên nghiệp vụ app; 43 ca liên quan đã đạt.
- Lượt toàn bộ cuối: 1653 đạt, 0 lỗi, 1 ca live SignalR bỏ qua theo cấu hình; phân tích toàn dự án sạch. Kết quả máy đọc được: docs/acceptance8/results.json. Không cộng các lượt focused/trùng với full suite thành tổng số ca độc lập.
- Phân tích toàn bộ Flutter đạt No issues found; build backend trong các harness đạt. Không viết lại chức năng ứng dụng hoặc đổi schema để làm test đạt.

## Phần cần nghiệm thu trên thiết bị

Xem docs/acceptance8/MANUAL_CHECKLIST.md. Google/email Firebase thật, FCM nền/đóng app, hai thiết bị, quyền camera/ảnh/micro và bản APK LAN chưa được kết luận đạt trong đợt tự động này. Không khởi động API chính hoặc tạo giao dịch thử trên database chính trong lượt rà soát.

Bước 9 đóng gói Word/PPT/sơ đồ/bản APK chưa nằm trong bước 8.
