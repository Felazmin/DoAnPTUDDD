# SportMatch Backend API

Mã nguồn backend của đồ án SportMatch. Project .NET nằm trong `SportMatchAPI/`.
Đây là phần backend; ứng dụng Flutter nằm ở project riêng.

## Cấu hình chạy trên máy mới

1. Cài .NET SDK 10 và SQL Server.
2. Mở terminal trong `SportMatchAPI`.
3. Sao chép `appsettings.example.json` thành `appsettings.json`, rồi sửa chuỗi kết nối SQL Server cho máy của bạn.
4. Xem `README_API.md` và các tài liệu API đi kèm để khởi tạo và kiểm thử.
5. Chạy `dotnet run --launch-profile http`.

Khóa Firebase, cấu hình máy thật, database và tệp tải lên không nằm trong repository.
Muốn dùng Firebase Authentication/FCM, cấu hình riêng theo `FIREBASE_AUTH.md` và `FIREBASE_PUSH.md`.
Không chạy script seed/migration/kiểm thử trên dữ liệu đang dùng khi chưa xem nội dung và sao lưu.
