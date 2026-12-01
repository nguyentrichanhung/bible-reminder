# Bible Reminder — Kế hoạch triển khai đầy đủ MVP Flutter

> **Dành cho người thực hiện:** Dùng `superpowers:executing-plans` nếu triển khai trực tiếp hoặc `superpowers:subagent-driven-development` nếu người dùng chọn phân công. Chỉ bắt đầu triển khai sau khi duyệt kế hoạch; các bước bên dưới dùng checklist.

**Mục tiêu:** Xây dựng app Android và iPhone từ đầu, đầy đủ năm màn đã duyệt, tích hợp đo thời gian sử dụng app đọc ngoài theo khả năng mỗi hệ. Giai đoạn phát triển chỉ dùng máy ảo; kiểm tra trên thiết bị thật là cổng riêng trước phát hành.

**Kiến trúc:** Flutter/Dart cho UI và luật mục tiêu; Kotlin `UsageStatsManager` qua platform channel cho Android; Swift/SwiftUI `FamilyControls` và `DeviceActivityReport` cho iPhone. SQLite lưu mục tiêu, số đo được phép truy cập và tiến độ tranh trên thiết bị; không có backend.

**Nguồn:** [Stack đã chọn](../specs/2026-11-30-bible-reminder-time-stack.md) · [Màn đặt mục tiêu B](../specs/2026-11-30-thiet-lap-muc-tieu-den-trang-design.md) · [DESIGN.md](../../../DESIGN.md) · [Bản xem thử năm màn V14](../../../.superpowers/brainstorm/1856057-1796013201/content/bible-reminder-approved-v14.html) (tham chiếu local, không dùng làm mã app). Bản này thay thứ tự triển khai của [kế hoạch Flutter](2026-11-30-bible-reminder-flutter-mvp.md) và [kế hoạch emulator](2026-11-30-bible-reminder-emulator-first.md); hai bản cũ lưu bối cảnh, không chạy song song.

## Phạm vi và quyền riêng tư

- Giữ **Black-and-white editorial frame** và tiếng Việt; gồm Thiết lập mục tiêu, Hôm nay, Nhật ký, Bộ tranh và Trang chung. Bốn tab xuất hiện sau thiết lập; **Đổi mục tiêu** mở lại cùng màn.
- Vẫn đọc ở app ngoài; không trình đọc, đoạn gợi ý, kế hoạch đọc, bấm giờ hay nhập tay số phút. Không đưa công cụ mô phỏng hoặc số liệu thử vào app phân phối. Thời gian sử dụng không chứng minh đã đọc.
- Chỉ sau khi người dùng đồng ý, đo app đọc đã chọn trên thiết bị của họ. Không thu danh sách hay lịch sử app khác; không gửi mục tiêu, số phút, quà hay dữ liệu Screen Time lên mạng. Không có giám sát người khác. Trang chung luôn hiển thị **Chưa có bài đăng**; chưa làm feed, chia sẻ, tài khoản, đồng bộ hoặc nhắc lịch.

## Hành vi theo nền tảng

| Chức năng | Android | iPhone |
|---|---|---|
| Mục tiêu | Số nguyên 1–180 phút, ±1 hoặc nhập trực tiếp, lưu cục bộ | Giống Android |
| Hôm nay | Số phút, mục tiêu và tiến độ từ tổng đo hợp lệ; phân biệt đạt, vượt, còn thiếu, 0 thật và thiếu dữ liệu | Nhúng báo cáo Screen Time đã lọc đúng app nếu khả dụng. Không có số đọc được trong app chính thì không vẽ thanh tiến độ theo số. Chỉ hiện đạt mục tiêu nếu tín hiệu mốc đúng ngày/app đã được chứng minh và cách dùng được duyệt. |
| Nhật ký | Ngày = 7 ngày gần nhất; Tháng = từng ngày tháng hiện tại; Năm = từng tháng năm hiện tại. Có bảng số liệu, nhận biết kỳ thiếu dữ liệu. | Dùng báo cáo native cho các khoảng đã xác minh; kỳ chưa hỗ trợ không có số giả hoặc bảng do Flutter tự dựng. |
| Bộ tranh | Mở mảnh theo tổng thời gian hợp lệ, lưu tiến độ riêng trên máy | Vẫn có tab Bộ tranh. Nếu chỉ có báo cáo/tín hiệu mốc thì không tự mở tranh theo phút; giải thích giới hạn, không hiện `0` thay cho dữ liệu chưa có. Bố cục phát hành của nhánh này cần duyệt. |
| Trang chung | Trạng thái trống; không truy cập lịch sử, mục tiêu, quà | Giống Android |

## Quyết định chưa chốt và cách làm trước khi có câu trả lời

| Quyết định | Dùng để phát triển ngay | Phải chốt trước |
|---|---|---|
| App đọc | Android dùng APK thử do dự án tự tạo, không cần tài khoản. App thật: YouVersion là ứng viên, không hard-code làm lựa chọn phát hành. | Nghiệm thu với app đọc thật và hồ sơ quyền nền tảng. |
| Mục tiêu mở lần đầu | Đề xuất điền 10 phút như V14 nhưng không lưu trước **Tiếp tục**; test luôn trường hợp chưa có mục tiêu đã lưu. | Khóa UI phát hành của M1. |
| Ranh giới ngày, đổi múi giờ và hiệu chỉnh | Đề xuất dùng một múi giờ báo cáo ổn định, ghi nhận ở lần thiết lập; nguồn Android nhận cửa sổ UTC từ ngày lịch trong múi giờ đó. Giữ nguyên ngày đã lưu khi đổi múi giờ hệ thống. Bản đo hợp lệ mới thay bản cũ cùng ngày kể cả khi giảm; thiếu quyền/lỗi không ghi đè. | Chốt sau M3, trước nghiệm thu lịch sử ngày/tháng/năm và quà theo dữ liệu thật. |
| Mốc tranh và hiệu chỉnh | Dùng cấu hình phát triển theo V14: mảnh **15/30/45**, **60/75/90**, **120/150/180 phút tích lũy**; không đổi theo mục tiêu ngày. Đề xuất giữ mảnh đã nhận khi một phép đo ngày được sửa giảm; không mở mảnh mới bằng dữ liệu thiếu hoặc giả. | Khóa luật M6 và mốc phát hành; nếu đổi luật thì sửa test trước khi khóa. |
| iPhone không có số phút cho app chính | Phát triển nhánh báo cáo có sẵn; Bộ tranh không mở theo phút. | Duyệt nhánh iPhone sau xác minh native, không chặn Flutter/Android. |

## Kiểm tra trọng điểm

M1 kiểm tra hủy sửa và mở lại; M2/M3 kiểm tra refresh lặp, thiếu quyền, nửa đêm và múi giờ; M4/M5 phân biệt 0 với thiếu dữ liệu; M6 kiểm tra qua mốc và hiệu chỉnh giảm; M8 kiểm tra báo cáo chỉ hiển thị không cấp quà. M9 kiểm tra các trạng thái này trên phần máy ảo tương ứng, không lấy fixture làm bằng chứng API hệ điều hành.

## Task 0: M0 — Môi trường và khung app

**Tệp:** `app/pubspec.yaml`, `app/lib/main.dart`, `app/android/`, `app/ios/`, `app/test/app_smoke_test.dart`.

- [ ] Kiểm kê ngày 30/11/2026: Linux có `adb`, `emulator`, `sdkmanager`, một AVD và `/dev/kvm`; chưa thử boot/quyền KVM, chưa thấy Flutter/Dart trên PATH. Khi bắt đầu, xác minh `flutter doctor -v`, `emulator -accel-check`, `emulator -list-avds`. Dùng AVD riêng/được phép; sau boot, `adb shell getprop sys.boot_completed` phải trả `1` và `flutter devices` thấy Android Emulator. Không xóa hoặc ghi đè AVD có sẵn.
- [ ] Chốt org ID; chạy `flutter create --platforms=android,ios --project-name bible_reminder --org <org-id> app`. Thay màn đếm mẫu bằng shell tối thiểu; viết smoke test đỏ kiểm tra tên app, rồi chạy `flutter analyze` và `flutter test` trong `app/` đến khi xanh. Chốt Flutter SDK và commit lockfile khi triển khai.
- [ ] Trên Mac có Xcode và Simulator runtime: `flutter build ios --simulator` và chạy shell trên Simulator. Linux không build iOS; nếu chưa có Mac/CI macOS, ghi iOS **bị chặn**, tiếp tục M1–M7 và nhánh Android của M9. Chuẩn bị tài khoản và yêu cầu [Family Controls distribution](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement) cho app và từng extension cần quyền khi có bundle ID; không chờ kết quả để dựng app.

## Task 1: M1 — Điều hướng và Thiết lập mục tiêu

**Tệp:** `app/lib/screens/goal_setup_screen.dart`, `app/lib/ui/editorial_theme.dart`, `app/lib/domain/goal.dart`, `app/test/goal_setup_test.dart`.

- [ ] Viết test cho `Goal.parse(String raw) -> Goal?` và giao diện: 1/180 hợp lệ; rỗng/0/181/số lẻ báo lỗi; nút ± dừng ở biên; lần đầu chưa lưu thì mở thiết lập; **Tiếp tục** mới lưu; sửa rồi **Hủy** giữ mục tiêu cũ. Chạy `flutter test test/goal_setup_test.dart` đỏ trước khi làm.
- [ ] Hiện thực editor đen trắng, hỗ trợ bàn phím số, lỗi dưới ô nhập và nút ≥44 điểm logic. Sau lưu vào Hôm nay; lần sau bỏ qua setup nếu đã lưu. Dùng kho test cho widget, nối SQLite ở M2 và chạy lại test sau khi nối.

## Task 2: M2 — Lớp nguồn đo và SQLite

**Tệp:** `app/lib/domain/usage.dart`, `app/lib/data/{usage_source,local_store}.dart`, `app/test/local_store_test.dart`.

**Hợp đồng:** `UsageSource.readDay(DayWindow day) -> Future<UsageDay>`; `DayWindow` gồm `localDateKey`, `startUtc`, `endUtc` theo khoảng `[startUtc, endUtc)`. `UsageDay` gồm `localDateKey`, `status`, `seconds?`. Trạng thái: `measured`, `permissionMissing`, `pending`, `unavailable`, `reportOnly`; chỉ `measured` có số nguyên không âm. `LocalStore.saveGoal(Goal)`, `loadGoal()`, `upsertMeasuredDay(String sourceKey, UsageDay day)`, `readDays(String sourceKey, String fromDateKey, String untilDateKey)` là thao tác bất đồng bộ; khóa ngày theo lịch báo cáo có dạng `YYYY-MM-DD`, đầu bao gồm, cuối loại trừ. Kho không tự chuyển múi giờ; UTC chỉ dùng ở cửa sổ hỏi hệ điều hành.

- [ ] Viết test đỏ: lưu/mở lại mục tiêu; refresh cùng ngày không nhân đôi; số đo giảm thay bản hợp lệ; thiếu quyền/`reportOnly` không ghi đè; nguồn không khớp không cộng chung; qua nửa đêm và đổi múi giờ hệ thống không dồn số sang ngày khác. Dùng đồng hồ và cửa sổ thời gian kiểm thử, không chỉnh đồng hồ AVD.
- [ ] Dùng khóa duy nhất `(sourceKey, localDateKey)` và ghi thay thế bản tổng ngày hợp lệ; xử lý refresh đồng thời để kết quả cũ không ghi đè kết quả mới. Chỉ làm tròn khi hiển thị. Nối app shell với kho thật, test double chỉ ở `test/` và `integration_test/`. Chạy `flutter test test/local_store_test.dart test/goal_setup_test.dart` xanh.

## Task 3: M3 — Android: kết nối app đọc ngoài

**Tệp:** `app/android/app/src/main/kotlin/<org>/bible_reminder/UsageAccessBridge.kt`, `app/android/app/src/main/AndroidManifest.xml`, `app/lib/data/android_usage_source.dart`, `tools/test_reader/`, `app/integration_test/android_usage_flow_test.dart`.

- [ ] Viết unit test Kotlin trước khi ghép sự kiện sử dụng: hai phiên rời, app ngoài danh sách, phiên qua biên ngày, sự kiện thiếu hoặc trùng; phần chưa xác nhận không tự cộng. Bridge nhận đúng package được chọn và cửa sổ `[startUtc, endUtc)`, trả hợp đồng M2; nguồn không đủ lịch sử trả `pending`/`unavailable`, không gán mặc định 0. Không dùng `QUERY_ALL_PACKAGES`; nếu cần kiểm tra app cài, khai báo mục đích hẹp.
- [ ] Tạo APK đọc thử tối giản tại `tools/test_reader/`, cài riêng trên AVD. Bài integration truyền package thử vào adapter tại test entrypoint; bản chạy bình thường chỉ lấy package từ lựa chọn đã xác nhận, không mặc định sang package thử. Trên AVD, kiểm tra từ chối/cấp/thu hồi qua Settings Usage Access ít nhất một lần; đo đối chứng khoảng 2 phút app thử và ít nhất 1 phút app khác, thử khóa màn hình, refresh lặp. Ghi sai số (mục tiêu ≤60 giây trong kịch bản kiểm soát), tách kiểm tra lọc app/khóa máy khỏi sai số tổng; hành vi khóa không xác minh được thì ghi chưa chạy hoặc bị chặn.
- [ ] Chạy `cd app/android && ./gradlew testDebugUnitTest`; chạy `flutter test integration_test/android_usage_flow_test.dart -d <android-id>` từ `app/`. Ghi rõ bài integration dùng fixture hay API OS. Làm mới chỉ khi mở/quay lại app; không thêm service chạy nền hoặc ghi event của app khác.

## Task 4: M4 — Hôm nay

**Tệp:** `app/lib/screens/today_screen.dart`, `app/lib/domain/progress.dart`, `app/test/today_screen_test.dart`.

- [ ] Kiểm tra 12/15 phút → **Còn 3 phút**; 15/15 → **Đã đạt mục tiêu**; 18/15 → vượt 3 phút, thanh không quá 100%; 0 đã đo ≠ thiếu quyền/chờ/không khả dụng. Khi kết quả mới không hợp lệ, không trình bày kết quả đã lưu như số đo mới. Kiểm tra tổng tháng/năm và liên kết **Xem biểu đồ**.
- [ ] Hiện thực `GoalProgress.from(Goal goal, UsageDay usage)`, chỉ cung cấp thanh số khi `measured`. Nối Hôm nay với DB/source và vị trí báo cáo native iOS; không có bộ đếm hay mục mô phỏng. Chạy `flutter test test/today_screen_test.dart` xanh.

## Task 5: M5 — Nhật ký

**Tệp:** `app/lib/screens/journal_screen.dart`, `app/lib/domain/journal.dart`, `app/test/journal_screen_test.dart`.

- [ ] Kiểm tra chính xác 7 cột gần nhất, 28/29/30/31 ngày của tháng, 12 tháng của năm; kỳ thiếu số liệu khác kỳ có tổng đã đo bằng 0. Không gọi tổng **cả kỳ** nếu chỉ biết một phần dữ liệu mà không ghi rõ. Bảng chi tiết khớp các kỳ đã hiển thị; ngày/tháng đầy đủ đọc được bằng trợ năng.
- [ ] Hiện thực `Journal.build(JournalPeriod period, DateTime anchor, List<UsageDay> days)` để dùng cùng dữ liệu với Hôm nay, không lưu tổng lần hai. Trên iOS `reportOnly` dùng khung báo cáo Apple, không dựng bản sao số liệu của extension. Chạy `flutter test test/journal_screen_test.dart` xanh; kiểm tra 320 điểm logic và chữ lớn không chồng nhãn.

## Task 6: M6 — Bộ tranh

**Tệp:** `app/lib/screens/album_screen.dart`, `app/lib/domain/album.dart`, `app/lib/data/local_store.dart`, `app/test/album_test.dart`, `app/assets/art/`.

- [ ] Kiểm tra theo mốc V14 dùng cho phát triển: 14:59 chưa mở, đúng 15:00 mở một mảnh, 45:00 hoàn tất Hạt giống, 180:00 hoàn tất ba tranh. Đọc lặp không cấp trùng; hủy/đổi mục tiêu ngày không đổi mốc; `reportOnly` và số mẫu không mở mảnh. Kiểm tra thử chính sách giảm số đã nêu và đóng/mở app không mất mảnh đã nhận.
- [ ] Hiện thực `Album.evaluate(int measuredSeconds, Set<String> unlockedPieceIds)` và lưu mảnh mới có khóa duy nhất cùng lần cập nhật số đo đủ điều kiện. Dùng tranh có quyền sử dụng; hiển thị số mảnh, tranh hoàn tất và mốc kế tiếp. Không xếp hạng, ngẫu nhiên, streak hoặc yêu cầu đăng bài. Chạy `flutter test test/album_test.dart test/local_store_test.dart` xanh.

## Task 7: M7 — Trang chung và kiểm tra riêng tư

**Tệp:** `app/lib/screens/community_screen.dart`, `app/test/community_screen_test.dart`.

- [ ] Kiểm tra tab mở được, chỉ có trạng thái **Chưa có bài đăng**; không có điểm số, mục tiêu, số phút/mảnh, nút chia sẻ hay gọi mạng. Thực hiện màn trống đã duyệt và chạy `flutter test test/community_screen_test.dart` xanh.

## Task 8: M8 — iPhone: tích hợp Screen Time và chốt khả năng

**Tệp:** `app/ios/Runner/ScreenTimeBridge.swift`, `app/ios/Runner/ScreenTimeReportView.swift`, target `app/ios/ReadingUsageReport/`, `app/lib/data/ios_usage_source.dart`, `app/integration_test/ios_screen_time_flow_test.dart`.

- [ ] Khi có Mac, thử build cầu nối và nhúng `DeviceActivityReport` vào Flutter. Dùng API Family Controls để thử quy trình cấp quyền và lựa chọn app khi SDK/runtime hỗ trợ; kiểm chứng chỉ chọn/lọc một app, không suy ra danh tính từ token mờ. Trên Simulator chạy `flutter build ios --simulator` và `flutter test integration_test/ios_screen_time_flow_test.dart -d <ios-id>`; ghi tách phần thử qua fixture với phần đã quan sát bằng native. Trên Linux đánh dấu **chưa chạy iOS**.
- [ ] Không đưa số liệu nhạy cảm ra khỏi report extension, không dùng API truy vấn giới hạn vùng EU cho bản Việt Nam. Nếu cần, thử tín hiệu `DeviceActivityMonitor` riêng; kiểm chứng theo ngày, app và mục tiêu hiện hành trên iPhone thật trước khi dùng. Tín hiệu không phải số phút hay nguồn mở tranh.
- [ ] Cổng trước phát hành iPhone: **báo cáo hiển thị được** → duyệt bố cục báo cáo và Bộ tranh không mở theo phút; **có tín hiệu mốc đáng tin** → đề xuất bổ sung trạng thái đã đạt sau duyệt; **có nguồn phút chính thức dùng được tại thị trường phát hành** → mới xét luồng số/biểu đồ/quà như Android; **không có báo cáo hoặc entitlement** → hoãn phát hành hoặc xin duyệt lại, không tự chuyển sang Android-only.

## Task 9: M9 — Nghiệm thu bản phát triển và cổng phát hành

- [ ] **Unit/widget:** từ `app/`, `flutter analyze` và `flutter test` xanh. Chạy luồng từ mở lần đầu → đặt và sửa/hủy mục tiêu → duyệt bốn tab → mở lại app; xác nhận không có dữ liệu mẫu ở entrypoint thông thường. Kiểm tra cấu hình/artifact bản phân phối không chứa APK đọc thử, package thử hoặc fixture. Có test cho trạng thái dưới/đạt/vượt, ngày/tháng/năm, mảnh tranh và Trang chung riêng tư.
- [ ] **Android Emulator:** chạy luồng goal/SQLite và kiểm tra native ở M3 bằng APK thử. **iOS Simulator:** bắt buộc kết quả độc lập khi có Mac, luồng Flutter và tích hợp ở mức quan sát được; không dùng kết quả Android/widget test thay cho iOS. Ghi `docs/testing/mvp.md` với lệnh, runtime, ảnh năm màn và mục đạt / chưa chạy / bị chặn. Hoàn thành bản phát triển Android không phụ thuộc Mac.
- [ ] **Thiết bị thật và store — hoãn, không thuộc nghiệm thu máy ảo:** đo với app đọc thật; cấp/thu hồi quyền, khóa máy, khởi động lại, qua nửa đêm, đổi múi giờ; iOS kiểm chứng báo cáo, lọc app và entitlement trên bản ký. Kiểm tra VoiceOver/TalkBack, quyền artwork/font, sao lưu, quyền riêng tư store và bản cài nội bộ đã ký cho cả hai hệ. Không ghi đã đạt hoặc phát hành khi chưa có bằng chứng và phê duyệt phù hợp.

**Thứ tự:** M0 → M1/M2 → M3 → M4–M7 → M9 Android; M8 có thể chạy sau M2 khi có Mac, rồi M9 iOS. Chỉ stage mã, test và docs liên quan khi triển khai; không stage `.superpowers/`, log cá nhân hoặc khóa ký. Mỗi nhóm chức năng chỉ kết thúc sau khi test gắn với nhóm đó đạt. Kế hoạch này không tạo app, cài SDK hay khởi động emulator.

## Đối chiếu kế hoạch cũ

| Phạm vi cần giữ | Mốc trong bản hợp nhất | Bằng chứng chính |
|---|---|---|
| Khung Flutter, chuẩn bị máy ảo (T1, E0/E1) | M0 | Unit + boot Android AVD; build Simulator riêng khi có Mac |
| Thiết lập mục tiêu, dữ liệu riêng tư, giao diện (T4/T5, E2) | M1/M2, M4–M7 | Unit/widget cho từng chức năng; luồng tích hợp trên máy ảo |
| Đo app ngoài trên Android (T3, E3) | M3 | Kotlin unit, Android AVD với APK thử; app đọc thật chỉ kiểm tra ở cổng phát hành M9 |
| Screen Time và giới hạn iPhone (T2, E4) | M8 | Simulator cho phần quan sát được; quyền và số liệu thật hoãn |
| Bàn giao và phát hành (T6, E5) | M9 | Báo cáo riêng theo nền tảng, bản ký và máy thật là cổng riêng |
