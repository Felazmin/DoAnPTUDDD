# Bước 7 — Hoàn thiện từng vai trò

Ngày 28/11/2026. Đây là bước 7 của đợt đồng bộ trải nghiệm cũ với API, tiếp sau voucher; không phải bước 7 của lộ trình API/Firebase trước đó.

## Những phần đã chuyển sang dữ liệu API

| Vai trò / màn hình | Kết quả |
| --- | --- |
| Admin → Quản lý → Loại sân | Danh mục SQL mới, tìm kiếm/phân trang/trạng thái; duyệt, yêu cầu bổ sung, từ chối, tạm ngưng/mở lại với revision và lý do. Không còn dùng managedCourtTypes cục bộ ở màn này. |
| Chủ sân → Loại sân | Lưu/sửa nháp của chính mình, gửi duyệt/rút về nháp; retry dùng cùng request khi mất phản hồi. Mã nguồn và migration đã triển khai trên database chính. |
| Admin → Quản lý → Hoạt động | Danh sách social và giải đấu tổng hợp trên SQL, tìm kiếm theo tên/cơ sở, lọc loại/trạng thái và phân trang. Đây là danh sách giám sát, không tự thêm quyền sửa/hủy hoạt động cho Admin. |
| Admin → Duyệt | Chọn hồ sơ cơ sở, loại sân, hội nhóm, bài viết, hỗ trợ. Dùng lại các API hiện có; hội nhóm mở ở pending, hỗ trợ ở open. Bài viết là kiểm duyệt hiển thị/ẩn, không phải một hàng chờ phê duyệt mới. |
| Chủ sân → Quản lý hoạt động | Truy cập cả quản lý social lẫn giải đấu, giữ nguyên form/lịch/vé/thu tiền/hủy hoàn hiện có. |
| Chủ sân → Khách hàng | Tổng hợp toàn bộ lịch ở cơ sở thuộc chủ sân, không giới hạn theo danh sách 100 lịch đã tải vào app. Liên hệ theo lịch gần nhất, lọc khách quay lại/một lần đặt, tìm kiếm và phân trang. Không lấy liên hệ hồ sơ người dùng toàn hệ thống. |
| Chủ sân → Đối soát / Dòng tiền | Dùng báo cáo API thu/hoàn hiện có, gồm đặt sân, social, giải đấu; không dùng phần trăm phí mô phỏng cục bộ. |
| Khách → Điểm thưởng / Khóa học | Không hiện điểm mẫu, hạng bạc mẫu hoặc cho đăng ký lớp cục bộ trong phiên API. Hiển thị rõ chưa triển khai trên hệ thống; ví voucher và social/giải đấu vẫn hoạt động theo API. |
| Chi trả demo | Không tạo yêu cầu chi trả cục bộ trong phiên API. Ngân hàng nhận thanh toán tiếp tục dùng màn API đã có; chưa thêm ví giữ tiền/chi trả ngân hàng tự động. |

Chế độ cục bộ và các model/demo/test cũ được giữ. Nhân viên tiếp tục lịch/ca/thu tiền/điểm danh theo API và quyền được cấp; bước này không nâng quyền nhân viên hoặc cho họ xem tổng hợp liên hệ khách hàng.

## Quy tắc và giới hạn

- Backend hiện có cho phép chủ sân tạo social/giải đấu ở cơ sở đã duyệt. Không tự thay đổi các hoạt động đang chạy sang pending hoặc thêm bước Admin duyệt bắt buộc. Vì vậy không đưa hoạt động vào danh sách chờ duyệt giả.
- Loại sân mới là danh mục đề xuất độc lập. Chưa gắn loại sân mới vào hồ sơ/court hiện hữu; không tự suy đoán hoặc chuyển dữ liệu danh mục cục bộ sang SQL. Các cơ sở cũ giữ nguyên môn/sân/giá.
- Chủ sân chỉ sửa loại sân của mình khi draft/rejected/supplement. Khi approved, phải qua Admin tạm ngưng/mở lại; sửa nháp không tự sửa loại đã duyệt.
- Tên loại sân được chuẩn hóa và duy nhất theo môn. Mutation dùng journal idempotency hiện có, khóa giao dịch, kiểm tra quyền và revision. Loại chưa duyệt/tạm ngưng không nằm trong danh mục công khai.
- Thay đổi tài khoản/epoch bỏ phản hồi cũ; lỗi API không đọc dữ liệu demo làm dự phòng. Form giữ nội dung/request khi kết quả chưa rõ do mất mạng.
- Voucher, thanh toán chuyển khoản và hủy/hoàn không đổi nghiệp vụ: trả lượt khi duyệt hủy, tiền hoàn tính trên giá sau giảm.
- Bước này không bổ sung học viện, điểm thưởng, ví giữ tiền, đối soát ngân hàng tự động, chuyển quyền quản lý sân OSM hay xác minh pháp lý chủ sân thành chức năng online. Những mục này không được báo cáo là đã hoàn thành API.

## Kiểm chứng

- 15 kiểm thử Flutter mới đạt, gồm phân quyền theo phiên, retry không đổi request, revision/lý do duyệt, API lỗi không fallback, đổi tài khoản, hoạt động hai nguồn, tổng hợp khách hàng, đối soát API và chặn điểm/khóa học/chi trả demo.
- 33 kiểm tra HTTP đạt trên database thử riêng SportMatchPaymentChecks_f2ae0a26259048dcaf4dabbd1267f1c0. Kiểm tra danh mục/duyệt/uniqueness/ownership/idempotency/revision, hoạt động social + giải đấu và tổng hợp khách hàng SQL với dữ liệu fixture thực. Database thử được giữ, không xóa.
- Log HTTP: thư mục làm việc step7_role_completion/http-checks.log; script API scripts/Run-IsolatedRoleCompletionTests.ps1 và Invoke-RoleCompletionChecks.ps1. Harness truyền connection rõ ràng, guard tên database, không dùng database chính và không có lệnh drop database.
- Log Flutter: build/role_actions_tmp/step7-visual-tests.log và step7-regression.log. Ảnh build/previews/step7-*.png ở 402px/100% và 320px/200% đã được xem.
- Hồi quy 23 tệp: 284/284 ca đạt, gồm cả 15 ca mới. Sau chỉnh sửa lint/hiển thị giờ cuối, chạy lại 19 ca liên quan loại sân/hoạt động/chi trả: đều đạt; có trùng ca với nhóm 284, không cộng thành tổng mới. Phân tích toàn bộ flutter analyze --no-pub đạt No issues found; Git diff/check staged và unstaged không có lỗi khoảng trắng. Backend build đạt 0 lỗi, 0 cảnh báo.

## Migration đã triển khai theo xác nhận người dùng

Migration 20261127215728_RoleCourtTypesStep7 chỉ tạo bảng ManagedCourtType, khóa ngoại đến Users, index và check constraint; không alter/drop bảng nghiệp vụ cũ. SQL để duyệt: API scripts/RoleCourtTypesStep7.sql.

Đã áp dụng migration 20261127215728_RoleCourtTypesStep7 vào SportMatchDb ngày 28/11/2026 sau khi người dùng cho phép triển khai.

- Tạo bản sao lưu COPY_ONLY/CHECKSUM và RESTORE VERIFYONLY WITH CHECKSUM đạt trước khi chạy SQL. File: D:\PTUDDD\SportMatch_Backups\SportMatch_Before_RoleCourtTypesStep7_20261128_f97b52e9c23b46f4848b2e2417856026.bak.
- Đối chiếu 55 bảng nghiệp vụ cũ, gồm hai bảng voucher: số dòng và checksum tổng hợp khớp trước/sau. Checksum tổng hợp là kiểm tra đối chiếu, không thay cho so sánh từng byte.
- Vẫn 82 tài khoản, 101 lịch và 58 cơ sở. ManagedCourtType mới có 0 dòng; không seed lại hoặc tự thêm hồ sơ thử/danh mục cục bộ vào database chính.
- Khóa ngoại, check constraint và các index mới đều bật/trusted; DBCC CHECKDB không báo lỗi. EF migrations list xác nhận migration bước 7 đã áp dụng, không có migration pending trong danh sách hiện tại.
- Đối chiếu lưu tại thư mục làm việc step7_role_completion/migration_before.txt và migration_after.txt; đường dẫn backup lưu trong migration_backup_path.txt.

Phần source và migration bước 7 đã hoàn tất. Chưa khởi động lại tiến trình API/Flutter hoặc tạo giao dịch thử trên dữ liệu chính trong lượt triển khai migration này. Cần chạy lại API và hot restart Flutter để dùng giao diện/code mới.

Chưa build/cài APK mới và chưa thử hai thiết bị thật. Bước 8 rà dữ liệu/nghiệm thu và bước 9 Word/PPT/bản APK chưa được thực hiện trong đợt này.

## Kiểm tra trên app sau khi được triển khai

1. Chủ sân mở Loại sân ở Dashboard → lưu nháp → gửi duyệt. Admin mở Duyệt → Loại sân → duyệt/yêu cầu bổ sung và xem cập nhật ở tài khoản chủ sân.
2. Admin mở Quản lý → Hoạt động, tìm kiếm và lọc social/giải đấu. Chủ sân mở Quản lý hoạt động và chuyển hai nhóm để quản lý bằng các luồng hiện có.
3. Admin chuyển nhóm xử lý sang cơ sở/hội nhóm/bài viết/hỗ trợ; kiểm tra danh sách và các thao tác hiện có.
4. Chủ sân mở Khách hàng, đối chiếu số lượt theo các cơ sở của mình, rồi xem báo cáo thu/hoàn theo khoảng ngày/cơ sở. Đổi sang chủ sân khác phải cách ly danh sách.
5. Thử mất mạng, retry và đổi tài khoản trong lúc tải. Khách không thấy điểm mẫu và không tạo đăng ký lớp hay chi trả cục bộ trong phiên API.
