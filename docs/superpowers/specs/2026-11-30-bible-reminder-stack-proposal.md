# Bible Reminder — Đề xuất công nghệ cho bản đầu

**Tài liệu lịch sử:** Đề xuất này áp dụng cho mô hình cặp đọc trước đây. Đề xuất hiện tại là [stack MVP theo thời gian](2026-11-30-bible-reminder-time-stack.md).

## Phạm vi giao diện

Bản Visual Companion có bốn tab: **Hôm nay** (chặng hiện tại, đoạn kế, lời mời và tiến độ chung), **Nhật ký** (ngày/tuần/tháng, ghi tay), **Bộ tranh** (mảnh đã mở, tranh đã nhận và chặng tiếp theo), **Trang chung** (cột mốc mẫu, xem trước rồi xác nhận đăng). **Cài đặt** minh họa chọn nhịp đọc. Trình đọc trong bản xem trước mở bản tiếng Anh hoặc tiếng Hàn qua liên kết. Mọi dữ liệu là mẫu trong phiên, không gửi lời mời, bài đăng hay thông báo thật. Các màn tài khoản, chấp nhận lời mời và các trạng thái lỗi/mất mạng chưa được duyệt.

## Đề xuất và phương án khác

- **Đề xuất: React Native + Expo + TypeScript, Expo Router, Supabase (Auth + PostgreSQL).** Một dự án Android/iPhone; dùng bản development build trên thiết bị và EAS Build nếu cần build trên đám mây. PostgreSQL phù hợp với dữ liệu có quan hệ như cặp đọc, phần đọc, tranh và quyền xem. Dùng ràng buộc duy nhất *người đọc + phần đọc*, kiểm soát cặp có đúng hai người và tính tiến độ chung từ các phần cả hai đã hoàn thành. Chưa cần tự vận hành một API riêng nếu truy cập có xác thực, chính sách Row Level Security và các thao tác máy chủ nhỏ đáp ứng đủ. Cần kiểm thử quyền với hai người trong cặp, một tài khoản ngoài cặp và người chưa đăng nhập.
- **Flutter + Supabase:** thay phần mobile bằng Flutter/Dart, giữ mô hình dữ liệu và các kiểm tra quyền. Cân nhắc nếu người bảo trì đã quen Flutter/Dart hơn TypeScript.
- **Expo + Firebase/Firestore:** cân nhắc nếu đội đã dùng Firebase hoặc phải làm việc ngoại tuyến sớm. Hỗ trợ bộ nhớ đệm của SDK native không thay cho luật hợp nhất dữ liệu hay kiểm tra quyền. Nếu chọn React Native Firebase dùng module native, phải dùng development build, không dựa vào Expo Go. Cần thiết kế lại dữ liệu theo tài liệu và kiểm tra các thao tác ghi đồng thời, không bê nguyên mô hình PostgreSQL.

## Những quyết định còn mở

1. **Ngoại tuyến:** Đề xuất pilot đồng bộ khi có mạng; báo rõ khi chưa lưu thành công, không hiện đã nhận tranh trước khi lưu. Nếu phải ghi tiến độ khi không có mạng, thiết kế hàng đợi bền vững và đồng bộ không ghi trùng. Đọc nội dung Kinh Thánh ngoại tuyến là quyết định riêng, phụ thuộc quyền cung cấp bản dịch.
2. **Nhắc đọc và báo từ bạn đồng hành:** Nhắc lịch cá nhân có thể đặt trên thiết bị bằng `expo-notifications`, khi người dùng cho phép. Nhịp *sau bữa sáng* chỉ là nhãn cho đến khi chọn giờ cụ thể. Lời mời và cột mốc đồng bộ qua máy chủ; nếu pilot chưa có push từ máy chủ, người nhận chỉ thấy cập nhật khi mở app. Push ngoài app là phạm vi riêng; đề xuất không hiện tên bạn hay hoạt động đọc tôn giáo trên màn hình khóa mặc định.
3. **Nhật ký:** Đề xuất ghi tay không mở mảnh hay tăng tiến độ chung. Bản xem trước chưa tự ghi nhật ký khi đánh dấu đã đọc một phần; việc tự ghi có cần cho pilot không vẫn cần chốt. Không xin quyền theo dõi việc dùng các app khác trong phương án này.
4. **Tài khoản, nội dung và Trang chung:** Cần chọn cách đăng nhập, xác thực/chấp nhận lời mời, và nguồn nội dung Anh/Hàn. Đề xuất chưa mở Trang chung cho dữ liệu thật khi chưa chốt quyền người xem, chính sách bảo vệ thành viên trẻ, báo cáo/gỡ nội dung và kiểm tra quyền truy cập. Bộ tranh và nhịp đọc vẫn riêng tư. Không cần nhập danh bạ hoặc thu vị trí để thử luồng đọc.

## Tài liệu kỹ thuật

- Expo: [Router](https://docs.expo.dev/router/introduction/), [EAS Build](https://docs.expo.dev/build/introduction/), [Notifications](https://docs.expo.dev/versions/latest/sdk/notifications/), [dùng Firebase](https://docs.expo.dev/guides/using-firebase/).
- Supabase: [Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security).
- Firebase: [Đọc và ghi dữ liệu ngoại tuyến](https://firebase.google.com/docs/firestore/manage-data/enable-offline).
