# Đào v2.7.4 · Phát nhạc qua server XiaoZhi

Chế độ này là tùy chọn thử nghiệm cho server riêng tương thích XiaoZhi CE. Sử dụng đường truyền âm thanh và quy trình kích hoạt hiện có của client. Với server chính thức hoặc khi công tắc tắt, Đào dùng cài đặt phát YouTube hiện tại.

## Kết nối

1. Trong **Cài đặt → Hệ thống**, lưu sẵn địa chỉ OTA đang dùng rồi nhập địa chỉ OTA do server riêng cung cấp. Đóng và mở lại Đào để lấy cấu hình kết nối mới.
2. Nếu server yêu cầu mã kích hoạt, liên kết thiết bị với agent theo trang quản trị server. Kiểm tra hội thoại bình thường trước.
3. Mở **⋯ → YouTube** rồi bật **Phát qua server XiaoZhi**. Đóng bảng, bấm mic và nói yêu cầu, hoặc gõ vào ô chat chính.

Khi chế độ bật, Đào chuyển lệnh cho trợ lý trên server. Điều chỉnh chỉ dẫn agent và công cụ media của server để **“phát bài”** tìm và phát, còn **“tìm bài”** chỉ trả thông tin và chờ **“phát đi”**. Các lệnh này phụ thuộc vào cấu hình agent và nguồn nhạc server cung cấp. Kiểm tra với một bài hoặc luồng được phép sử dụng trước. Nếu server thiếu công cụ tìm hoặc phát nhạc, công tắc trên Đào chưa đủ để thêm kho nhạc.

Khi server thông báo bắt đầu phát kèm tên bài, Đào hiện tên bên dưới khuôn mặt. Dùng nút **■** để dừng. Khi muốn về kết nối ban đầu, tắt công tắc rồi khôi phục địa chỉ OTA cũ và khởi động lại.

## Giao thức

Server Xiaozhi PY Vietnam tham chiếu gửi nhạc như một lượt phát TTS qua các gói Opus, kèm chuỗi tên bài trong sự kiện `tts/start`. Đào nhận thẻ tiêu đề theo quy ước đó và cũng hỗ trợ thông báo `music/start` có `title`, `music/stop` nếu backend cung cấp trạng thái media riêng. Audio vẫn đi qua bộ giải mã XiaoZhi hiện có.

Tham chiếu: https://github.com/nguyenduchoai/Server-Xiaozhi-PY-Vietnam và https://xiaozhi.me/home/en/ecosystem/.
