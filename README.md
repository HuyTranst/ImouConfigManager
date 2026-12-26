# ImouConfigManager (Dễ Cấu Hình)

Ứng dụng iOS viết bằng SwiftUI tái hiện 100% tính năng **Dễ Cấu Hình** từ Imou Installer — loại bỏ hoàn toàn phần đăng nhập tài khoản, quảng cáo, video hướng dẫn và định vị địa điểm.

## Tính năng chính
- **Quét thiết bị LAN (UDP 37810 DHIP)**: Tự động phát hiện camera Imou / Dahua trong mạng LAN (quét 2 đợt giãn cách, giải mã bitmask `Init`, chống trùng SN, cảnh báo xung đột IP và khác lớp mạng).
- **Khởi tạo thiết bị**: Kích hoạt mật khẩu quản trị cho camera mới chưa khởi tạo.
- **Sửa đổi IP**: Hỗ trợ DHCP hoặc IP tĩnh (tự động tăng IP +1 khi sửa hàng loạt).
- **Thay đổi mật khẩu**: Đổi mật khẩu thiết bị đơn lẻ hoặc hàng loạt.
- **Đồng bộ thời gian**: Đồng bộ theo giờ điện thoại hoặc tùy chỉnh.
- **Khởi động lại / Đặt lại thiết bị**: Thực thi hàng loạt và hiển thị kết quả từng thiết bị.
- **Nâng cấp thiết bị**: Tải lên tệp `.bin` ngoại tuyến.
- **Chi tiết thiết bị**: Xem thông số, chỉnh sửa tên kênh, tầm nhìn ban đêm, giao thức TCP riêng.
- **Bộ công cụ mạng**: Quét IP, Công cụ tính công suất lưu trữ, Công cụ tính toán mạng con IP, Ping, Kiểm tra mạng Wi-Fi.

## Cài đặt bằng TrollStore (Không cần chữ ký, không cần tài khoản nhà phát triển)
1. Vào tab **Releases** (hoặc **Actions** -> chọn workflow **Build Unsigned IPA (TrollStore)**) trên GitHub.
2. Tải file `ImouConfigManager.ipa`.
3. Mở file `.ipa` bằng **TrollStore** trên iPhone/iPad và chọn **Install**.
