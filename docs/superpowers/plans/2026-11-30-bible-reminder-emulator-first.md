# Bible Reminder — Kế hoạch phát triển bằng emulator

> **Dành cho người thực hiện:** Dùng `superpowers:executing-plans` khi triển khai trực tiếp. Đây là kế hoạch, chưa cho phép cài công cụ, tạo project hoặc phát hành app.

**Mục tiêu:** Dựng Bible Reminder từ repo chưa có app, kiểm thử trong giai đoạn phát triển bằng Android Emulator và iOS Simulator, không cần thiết bị thật trong môi trường hiện tại.

**Kiến trúc:** Flutter/Dart cho năm màn, Kotlin cho Android Usage Access, Swift/SwiftUI cho iPhone Screen Time, SQLite lưu dữ liệu riêng tư. Dữ liệu kiểm thử đi qua test entrypoint; app chạy bình thường dùng nguồn native hoặc hiển thị trạng thái chưa khả dụng.

**Nguồn:** [Kế hoạch Flutter MVP](2026-11-30-bible-reminder-flutter-mvp.md) · [Stack và phạm vi đã chốt](../specs/2026-11-30-bible-reminder-time-stack.md).

**Tài liệu lịch sử:** Dùng [kế hoạch MVP hợp nhất](2026-11-30-bible-reminder-full-mvp.md) làm kế hoạch thực hiện. Các mốc E0–E5 dưới đây chỉ lưu bối cảnh. Kế hoạch mới vẫn dùng máy ảo trong phát triển và không coi kết quả emulator là đủ điều kiện phát hành.

## E0 — Xác nhận môi trường, chưa đụng AVD hiện có

- [ ] **Linux/Android (kiểm kê 30/11/2026):** `adb`, `emulator`, `sdkmanager` và một AVD xuất hiện trong kiểm kê; `/dev/kvm` tồn tại nhưng chưa thử quyền/khả năng tăng tốc. `flutter` và `dart` chưa thấy trên PATH, repo chưa có `app/`. Khi được duyệt triển khai, chuẩn bị Flutter stable và JDK tương thích, ghi `flutter --version`, `flutter doctor -v`, `emulator -accel-check`, `emulator -list-avds`. Chọn system image Google APIs phù hợp kiến trúc host, không cần Play Store cho app thử tự build. Dùng AVD riêng cho dự án hoặc AVD được cho phép; không xóa hay ghi đè AVD đang có.
- [ ] Boot AVD bằng CLI đang cài, nếu chạy không màn hình dùng `-no-window`; xác nhận `adb devices -l`, `adb -s <serial> shell getprop sys.boot_completed` trả `1` và `flutter devices` thấy emulator. Nếu tăng tốc hoặc boot lỗi, ghi blocker và tiếp tục được phần unit/widget; không báo có kết quả emulator.
- [ ] **iOS:** [Flutter iOS setup](https://docs.flutter.dev/platform-integration/ios/setup) yêu cầu Mac + Xcode cho Simulator. Host hiện tại là Linux: chưa có bằng chứng build iOS. Chọn Mac riêng hoặc macOS CI có Simulator runtime; chưa giả định đã có. Trên Mac kiểm tra `xcodebuild -version`, `xcrun simctl list devices booted` và `flutter devices`. Không có Mac thì ghi riêng **iOS chưa chạy Simulator**, không đổi tên kết quả widget test thành kết quả iOS.
- [ ] Chuẩn bị phát hành song song nếu đã có tài khoản và bundle ID: tìm quyền truy cập Mac và bắt đầu yêu cầu Family Controls distribution cho app/extension cần dùng. Không đợi kết quả để làm E1–E3.

## E1 — Dựng project chạy được trên máy ảo

**Tệp:** `app/pubspec.yaml`, `app/lib/main.dart`, `app/android/`, `app/ios/`, `app/test/app_smoke_test.dart`.

- [ ] Chốt org ID dùng khi tạo khung; chạy `flutter create --platforms=android,ios --project-name bible_reminder --org <org-id> app`. Dùng một app Flutter, chưa thêm backend hoặc tài khoản.
- [ ] Đỏ: test `app_renders_title` yêu cầu nhãn `Bible Reminder` và test `first_open_shows_goal` yêu cầu màn mục tiêu khi chưa lưu. Thay app đếm mẫu, chạy `cd app && flutter analyze && flutter test` đến khi xanh.
- [ ] Chạy `flutter run -d <android-emulator-id>`. Trên Mac, chạy `flutter build ios --simulator` và `flutter run -d <ios-simulator-id>`. Ghi Android và iOS thành hai kết quả độc lập.

## E2 — Làm dữ liệu và năm màn, không chờ Screen Time thật

**Tệp:** `app/lib/domain/`, `app/lib/data/`, `app/lib/screens/`, `app/test/`, `app/integration_test/`.

- [ ] Giữ hợp đồng `UsageSource.readDay(DateTime localDay) -> Future<UsageDay>` từ kế hoạch gốc: chỉ `measured` có số giây; `permissionMissing`, `pending`, `unavailable`, `reportOnly` không có số giây. Không chuyển `reportOnly` thành 0 và không mở tranh từ báo cáo/tín hiệu mốc. Dùng đồng hồ giả trong test để thử nửa đêm, đổi múi giờ và phiên gián đoạn mà không sửa đồng hồ hoặc xin root AVD.
- [ ] Viết test đỏ trước logic: `goal_bounds` nhận 1 và 180, bác rỗng/0/181/số lẻ; `goal_cancel_keeps_saved` giữ mục tiêu cũ; `daily_refresh_replaces` không cộng trùng ngày; `measured_zero_is_not_permission_missing`; `report_only_never_unlocks_rewards`. Kiểm tra SQLite mở lại và refresh lặp; chốt quy tắc múi giờ trước khi dùng dữ liệu thật. 10 phút điền sẵn và mốc quà trong mock vẫn cần chốt trước release.
- [ ] Dựng năm màn đen trắng đã duyệt: **Thiết lập mục tiêu, Hôm nay, Nhật ký, Bộ tranh, Trang chung**. Không đưa lại nút mô phỏng tracker, nút bấm giờ hay ghi tay phút. Trang chung giữ **Chưa có bài đăng**. Test điều hướng, chữ lớn, nút ±, thiếu quyền, 0 phút thật, có số liệu và iOS chỉ có báo cáo. Dùng dữ liệu giả có tính quyết định nhưng chỉ đặt ở `test/` hoặc `integration_test/` và truyền qua test entrypoint, không đặt fixture/kênh kích hoạt mock trong `lib/`. Kiểm tra app entrypoint mặc định không gọi nguồn giả.

## E3 — Android Emulator: đo một app ngoài do dự án kiểm soát

**Tệp:** `app/android/app/src/main/kotlin/<org>/bible_reminder/UsageAccessBridge.kt`, `app/android/app/src/main/AndroidManifest.xml`, `app/integration_test/android_usage_flow_test.dart`, `tools/test_reader/` (APK kiểm thử, không đóng gói vào Bible Reminder).

- [ ] Build app đọc thử tối giản bằng package riêng và cài lên AVD. Chỉ theo dõi package này trong kịch bản test, không dùng YouVersion, tài khoản thật hoặc dữ liệu cá nhân. App đọc phát hành vẫn chưa chốt. Chọn package trong phạm vi hẹp, không xin `QUERY_ALL_PACKAGES`.
- [ ] Tích hợp Kotlin `UsageStatsManager` qua platform channel. Trên một lần chạy có tương tác, vào **Settings → Usage Access** để từ chối/cấp/thu hồi; xác nhận khi thiếu quyền app không hiện `0 phút`. Kiểm tra ít nhất một lần qua giao diện Settings thật của AVD, không thay bằng cấp quyền qua shell.
- [ ] Mở app đọc thử khoảng 2 phút, chuyển sang app khác ít nhất 1 phút, khóa rồi mở màn hình; quay lại Bible Reminder và refresh lặp. So sánh thời gian API với đồng hồ đối chứng, đề xuất sai lệch không quá 60 giây trong lần chạy có kiểm soát và không có khoản cộng rõ rệt từ app khác/khóa màn. Nếu emulator không phản ánh trạng thái khóa đáng tin, ghi rõ **chưa xác minh**, giữ kiểm tra biên ở unit test. Không coi dữ liệu giả hay test Dart là bằng chứng `UsageStatsManager` hoạt động.

## E4 — iOS Simulator: build cầu nối, xác minh luồng thay vì hứa số đo thật

**Tệp:** `app/ios/Runner/ScreenTimeBridge.swift`, `app/ios/Runner/ScreenTimeReportView.swift`, target `app/ios/ReadingUsageReport/`, `app/integration_test/ios_screen_time_flow_test.dart`.

- [ ] Trên Mac, build runner, nền SwiftUI/platform view và report extension vào target Simulator theo khả năng SDK. Dùng test entrypoint để chứng minh màn Flutter đặt đúng khung báo cáo, trạng thái thiếu quyền/không hỗ trợ và lỗi render không làm app crash. Chỉ chứng minh integration thật ở mức đã quan sát được; ghi log nếu SDK không cho thử tiếp. Kiểm thử tháng/năm trong Flutter không thay cho kiểm thử lọc report Apple.
- [ ] Nếu Simulator/SDK cho phép đường chạy Screen Time được hỗ trợ, chỉ thử trên bộ dữ liệu kiểm thử và ghi rõ phần nào thực sự hoạt động. Không tìm cách vượt giới hạn, không xuất dữ liệu nhạy cảm khỏi report extension, không dùng API truy vấn trực tiếp giới hạn EU cho bản Việt Nam, không coi tín hiệu mốc là tổng phút. Nếu thiếu quyền hoặc nguồn không khả dụng, đường chạy bình thường hiển thị đúng trạng thái **chưa cấp quyền** hoặc **chưa thể đo trên môi trường này**, không cho rằng số phút bằng 0.
- [ ] `flutter build ios --simulator` và `flutter test integration_test/ios_screen_time_flow_test.dart -d <ios-simulator-id>` trên Mac. Không có Mac hoặc runtime thì hoãn cả hai, ghi **blocked**. Cấp quyền Screen Time theo tài khoản thật, lọc app thật, tín hiệu mốc tin cậy và quyền phân phối vẫn là cổng ngoài phạm vi emulator.

## E5 — Bàn giao bản phát triển và ma trận bằng chứng

| Mức | Điều kiện đạt | Không chứng minh |
|---|---|---|
| **Unit / widget** | `flutter analyze`, `flutter test` xanh; số mục tiêu, SQLite, trạng thái nguồn, ngày/múi giờ, điều hướng và tính quà có test | API native hay quyền hệ điều hành hoạt động |
| **Android Emulator** | `flutter test integration_test/android_usage_flow_test.dart -d <id>` xanh và có biên bản Settings/Usage Access với APK thử | Chính sách Play, số đo của app đọc thật và hành vi của từng hãng/tiết kiệm pin |
| **iOS Simulator** | Build trên Mac và integration test chạy; ghi tách phần dùng fixture với phần native thực sự quan sát được | Screen Time trên iPhone người dùng, entitlement phân phối hay khả năng mở tranh theo phút |
| **Device/Store — hoãn** | Điều kiện phát hành trong kế hoạch gốc: kiểm tra iPhone/Android thật, ký/phân phối và duyệt trải nghiệm iPhone nếu chỉ có báo cáo | Không được đánh dấu đạt khi chỉ chạy máy ảo |

- [ ] Lưu kết quả vào `docs/testing/emulator-mvp.md`: OS/runtime, lệnh, kết quả, ảnh năm màn (chỉ dữ liệu thử), phần native quan sát được và mục **chưa chạy / bị chặn**. Không đẩy `.superpowers/`, log cá nhân, thông tin ký hay khóa.
- [ ] Kết luận **sẵn sàng review trên Android Emulator**, **sẵn sàng review trên iOS Simulator** hoặc **iOS bị chặn** riêng từng hệ. Không phát hành chỉ Android nếu chưa được duyệt thay đổi mục tiêu hai nền tảng. Không gọi bản emulator là bản sẵn sàng lên store.

**Thứ tự:** E0 (nhánh Android) → E1 → E2 → E3 → E5 cho Android. Khi có Mac và khung E1, chạy nhánh iOS của E0/E1 rồi E4 → E5 cho iOS. Nếu iOS bị chặn, Flutter và Android vẫn có tiêu chí bàn giao riêng. Đề xuất triển khai trực tiếp; bước đầu chỉ dựng khung và xác minh một lần boot Android AVD. Không cài gì trong lượt viết plan này.
