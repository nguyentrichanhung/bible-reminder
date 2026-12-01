# Bible Reminder — Đề xuất công nghệ cho MVP theo thời gian

**Trạng thái:** Giao diện năm màn đã duyệt sau khi bỏ công cụ mô phỏng. Đã chọn **B — Flutter/Dart**, phát hành cho **Android và iPhone**, đọc Kinh Thánh ở app ngoài và tích hợp **Screen Time trên iPhone**. App đọc cụ thể, khả năng dùng số phút cho tiến độ/quà trên iPhone, giá trị mặc định của mục tiêu và phạm vi thông báo chưa chốt. Tài liệu này thay đề xuất stack theo mô hình cặp đọc cho MVP hiện tại; không xóa thiết kế lịch sử hoặc quyết định về sau của tính năng đọc cùng nhau.

## Phạm vi đã duyệt

Thiết lập mục tiêu dùng nút −/+ và cho nhập số trực tiếp; Hôm nay hiển thị tiến độ tự động; Nhật ký có biểu đồ ngày/tháng/năm; Bộ tranh mở theo tổng phút; Trang chung chưa có bài đăng. Mục tiêu, phút và bộ tranh là riêng tư. Không có nút bắt đầu/dừng, nhập tay số phút đã đọc, hoặc gợi ý đoạn đọc/challenge. Bản HTML chỉ minh họa bằng số liệu mẫu, không đo hoạt động thật.

## Stack đã chọn: B — Flutter

| Lớp | Công nghệ | Vai trò |
|---|---|---|
| Giao diện Android/iPhone | Flutter + Dart | Dùng chung năm màn và logic mục tiêu. Đã chọn thay cho React Native/Expo hoặc hai ứng dụng native riêng. |
| Android native | Kotlin + `UsageStatsManager` | Xin Usage Access, lấy thời gian dùng app đọc được chọn. Kết nối Flutter qua platform channel. |
| iPhone native | Swift/SwiftUI + Screen Time (`FamilyControls`, `DeviceActivity`) | Thử nhúng báo cáo Screen Time vào luồng Flutter; dùng platform channel cho các thao tác native thích hợp, không dùng channel để xuất dữ liệu nhạy cảm khỏi report extension. |
| Dữ liệu riêng tư | SQLite trên thiết bị | Lưu mục tiêu và dữ liệu tiến độ mà app được phép truy cập. Không giả định có thể ghi số phút của Screen Time vào SQLite. |
| Nhắc đọc và đồng bộ | Chưa chốt | Có thể đặt lịch nhắc trên máy nếu duyệt, không cần push cho lịch cá nhân. Chưa thêm tài khoản/backend; Trang chung giữ trạng thái trống. |

SQLite không tự đồng bộ hoặc đảm bảo khôi phục khi đổi máy/gỡ app. Trước pilot cần kiểm tra cấu hình sao lưu của hệ điều hành để chính sách dữ liệu phù hợp lời hứa quyền riêng tư. Không đưa số phút, lịch sử đọc hoặc mục tiêu vào telemetry mặc định.

## Đã chốt: đọc ở app ngoài

YouVersion là ứng viên, chưa chốt app cụ thể. Không thêm trình đọc, bộ đếm tay hoặc nhập tay số phút. Android có `UsageStatsManager` với quyền Usage Access người dùng bật trong Settings, cho hoạt động sử dụng app, không xác minh việc đọc. Hướng này cần tích hợp native Android và development build. Trên iOS, tài liệu `DeviceActivityReport` mô tả extension bị sandbox và không được chuyển nội dung nhạy cảm ra ngoài không gian địa chỉ của nó; không coi báo cáo Screen Time là nguồn số phút mà app chính có thể lấy để mở tranh hoặc đồng bộ. Phân phối app và extension dùng Screen Time API còn cần [Apple duyệt quyền Family Controls](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement). API truy vấn trực tiếp `DeviceActivityData.activityData(filteredBy:using:)` không làm nền cho bản phát hành tại Việt Nam: Apple giới hạn cài đặt của người dùng ở thiết bị tại EU, tài khoản Apple vùng EU và có quyền phù hợp.

## Bước kỹ thuật đề xuất trước khi làm toàn bộ app

- **iPhone thật:** xác minh việc cấp/thu hồi quyền, chọn một app đọc và nhúng báo cáo chỉ của app đó. Thử riêng khả năng nhận tín hiệu đạt mốc qua `DeviceActivityMonitor`; tín hiệu không phải số phút chính xác. Chưa cam kết mở tranh theo phút tích lũy trên iPhone. Nếu chỉ nhúng được báo cáo, cần duyệt cách trình bày Nhật ký và Bộ tranh trên iPhone trước khi phát hành.
- **Android thật:** chỉ cộng thời gian app đọc đã chọn hoạt động và chỉ lưu dữ liệu cần thiết trên máy; không lưu danh sách hay nhật ký các app khác. Trên thiết bị thật, kiểm tra cấp/thu hồi quyền, chuyển app/khóa máy, qua nửa đêm, và làm mới nhiều lần không cộng trùng. Lưu theo đơn vị nhỏ hơn phút, chỉ làm tròn khi hiển thị; phân biệt 0 phút với thiếu quyền, chưa có dữ liệu hoặc nền tảng chưa hỗ trợ. Chốt múi giờ và phiên gián đoạn trước khi tích hợp.

## Tài liệu nền tảng

- Android: [UsageStatsManager](https://developer.android.com/reference/android/app/usage/UsageStatsManager?hl=en).
- Apple: [DeviceActivityReport](https://developer.apple.com/documentation/deviceactivity/deviceactivityreport), [DeviceActivityData.activityData](https://developer.apple.com/documentation/deviceactivity/deviceactivitydata/activitydata(filteredby:using:)).
- Flutter: [Platform channels](https://docs.flutter.dev/platform-integration/platform-channels).
