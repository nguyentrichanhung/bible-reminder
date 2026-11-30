# Bible Reminder — Kế hoạch triển khai Flutter MVP

> **Dành cho người thực hiện:** Dùng `superpowers:executing-plans` nếu triển khai trực tiếp, hoặc `superpowers:subagent-driven-development` nếu người dùng chọn phân công. Chỉ chạy các bước sau khi kế hoạch được duyệt.

**Mục tiêu:** Từ repo chưa có ứng dụng, xây dựng Bible Reminder cho Android và iPhone, giữ việc đọc ở app ngoài và hiển thị thời gian sử dụng qua API hệ điều hành.

**Tài liệu lịch sử:** Dùng [kế hoạch MVP hợp nhất](2026-11-30-bible-reminder-full-mvp.md) làm kế hoạch thực hiện. Kế hoạch mới bao quát từng chức năng, giữ phát triển bằng máy ảo và tách kiểm tra thiết bị thật thành cổng phát hành.

**Kiến trúc:** Flutter/Dart dùng chung giao diện và luật mục tiêu. Kotlin tích hợp Android Usage Access; Swift/SwiftUI nhúng Screen Time native trên iPhone. SQLite chỉ giữ mục tiêu và số liệu mà app chính được phép truy cập. Kết quả kiểm chứng nguồn đo quyết định phần nào của giao diện theo phút được phát hành trên iPhone.

**Stack:** Flutter, Dart, `flutter_test`, Kotlin, Swift/SwiftUI, platform channels, platform view cho báo cáo iOS, SQLite. Không cần backend cho MVP này.

**Nguồn yêu cầu:** [Stack đã chọn và phạm vi](../specs/2026-11-30-bible-reminder-time-stack.md) · [Thiết kế đặt mục tiêu](../specs/2026-11-30-thiet-lap-muc-tieu-den-trang-design.md) · [Bản xem thử năm màn không có công cụ mô phỏng](../../../.superpowers/brainstorm/1856057-1796013201/content/bible-reminder-approved-v14.html) (artifact local; không phụ thuộc vào file này để build). Tham khảo [DESIGN.md](../../../DESIGN.md) cho kiểu chữ và khoảng cách, nhưng không dùng pastel vì giao diện đã chốt đen trắng. [Stack theo mô hình cặp đọc](../specs/2026-11-30-bible-reminder-stack-proposal.md) là lịch sử, không bổ sung phạm vi MVP.

## Ràng buộc chung

- Năm màn tiếng Việt theo **Black-and-white editorial frame**: Thiết lập mục tiêu, Hôm nay, Nhật ký, Bộ tranh, Trang chung. Giữ Trang chung ở trạng thái trống; không thêm đăng bài, tài khoản, chia sẻ hoặc đồng bộ. Số phút, mục tiêu và quà là riêng tư.
- Không trình đọc trong app, không gợi ý đoạn đọc, không nút bắt đầu/dừng, không nhập tay số phút đã đọc và không có dữ liệu hay nút mô phỏng trong bản phát hành. Thời lượng đo là thời gian sử dụng app đọc, không phải bằng chứng đã đọc.
- Mục tiêu là số nguyên **1–180 phút/ngày**, nhập số hoặc ±1, chỉ lưu khi xác nhận. **10 phút chỉ là giá trị minh họa**; trước tích hợp giao diện chốt để trống hay điền sẵn. Không tự thêm hẹn giờ nhắc đọc hoặc thông báo khi chưa duyệt.
- Chỉ theo dõi app đọc đã chọn trên thiết bị của chính người dùng sau khi được cấp quyền theo quy trình hệ điều hành. Nếu quyền bị giới hạn hoặc chưa cấp thì hiển thị trạng thái tương ứng; không tìm cách vượt giới hạn. Không ghi log app khác, không gửi dữ liệu sử dụng hoặc giá trị mục tiêu ra mạng; không có giám sát thành viên hay báo cáo cho người khác. Dùng thiết bị thử và dữ liệu kiểm thử, không yêu cầu thành viên trẻ gửi ảnh Screen Time hoặc log cá nhân.
- Không hứa số phút chính xác từ app ngoài trên iPhone tại Việt Nam. Không xuất dữ liệu nhạy cảm khỏi `DeviceActivityReport` sandbox và không dựa vào `DeviceActivityData.activityData(filteredBy:using:)` vốn giới hạn vùng ở bản phát hành.

## Điều kiện xác minh thiết bị và phát hành (hoãn trong giai đoạn emulator)

- Có một Android thật, một iPhone thật và chọn một app đọc để thử, đề xuất **YouVersion** nhưng chưa chốt. Cần macOS + Xcode, Apple Developer Program và tài khoản có quyền tạo hồ sơ ký/phân phối; Linux không thay thế bước build iOS. Hiện `adb` có trên PATH; chưa xác minh Flutter/Dart, JDK, Android build tools, thiết bị kết nối hoặc môi trường Mac.
- Khi triển khai, kiểm tra `flutter doctor -v`, `adb devices -l` và trên Mac `xcodebuild -version`, `flutter devices`. Chốt org ID/bundle ID trước khi ký. Đề nghị Apple cấp **Family Controls distribution** sớm cho app và các extension dùng để phân phối, theo [hướng dẫn Apple](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement). Quyền phân phối có thời gian chờ không xác định; yêu cầu riêng theo từng bundle ID cần quyền. Debug ký được không đồng nghĩa TestFlight/App Store được duyệt.

## Cổng duyệt iPhone

| Kết quả trên máy thật | Hệ quả cho thiết kế iPhone |
|---|---|
| Hiển thị được báo cáo cho app đã chọn, không có tín hiệu đạt mục tiêu dùng được | Hôm nay và Nhật ký dùng báo cáo Screen Time ở vị trí đã thử được; trạng thái mục tiêu không kết luận đạt/chưa đạt. Bộ tranh không tự mở theo phút. Cần duyệt khả năng Nhật ký theo từng kỳ và cách hiển thị Bộ tranh trước khi chốt phát hành. |
| Báo cáo hoạt động và nhận được tín hiệu đạt mốc qua API được hỗ trợ | Có thể đề xuất dấu **Đã đạt mục tiêu ngày** nếu kiểm chứng được tín hiệu đúng ngày và đúng app. Không suy ra số phút chính xác hoặc mở tranh tích lũy từ tín hiệu này. |
| Có nguồn số phút chính thức, dùng được cho app chính ở thị trường phát hành và đã kiểm chứng | Mới xét dùng chung biểu đồ/tiến độ/quà với Android; tài liệu này không giả định đã có nguồn đó. |
| Báo cáo không nhúng được, không lọc đúng app hoặc không có quyền phân phối | Dừng phát hành iPhone để chốt lại trải nghiệm. Không phát hành Android-only hoặc báo số giả thay cho Screen Time nếu chưa được duyệt. |

## Năm trường hợp cần kiểm tra riêng

1. Chưa cấp quyền, thu hồi quyền và nguồn chưa trả dữ liệu không phải `0 phút` (T2–T5).
2. Chuyển app, khóa máy, thiết bị khởi động lại hoặc phiên bị cắt; không kéo dài thời lượng bằng phỏng đoán (T3–T4).
3. Qua nửa đêm, đổi múi giờ và refresh cùng khoảng nhiều lần; không cộng trùng hoặc âm thầm chuyển ngày cũ (T3–T4).
4. iOS chỉ có báo cáo hoặc tín hiệu mốc: không ghi số phút SQLite hay mở tranh theo phút; mốc lỗi thời sau đổi mục tiêu không được dùng (T2, T4–T5).
5. Nhập sai, hủy sửa, app mở lại và chữ phóng lớn; không mất mục tiêu đã lưu hoặc che điều hướng (T4–T5).

## Giai đoạn 1 — Quy trình gốc để xác minh nguồn dữ liệu trên máy thật

Không chạy theo thứ tự này trong môi trường chỉ có emulator; dùng E0–E5 theo kế hoạch liên kết ở trên.

### T1. Khung Flutter và điều kiện chạy thiết bị

**Tệp dự kiến:** `app/pubspec.yaml`, `app/lib/main.dart`, `app/test/app_smoke_test.dart`, `app/android/`, `app/ios/`, `app/README.md`.

- [ ] Chốt org ID, quyền với tài khoản phân phối và app đọc dùng cho spike. Ghi kết quả kiểm tra công cụ ở trên. Bắt đầu yêu cầu entitlement Apple ngay khi có bundle ID của app/extension cần thiết.
- [ ] Tạo khung tối thiểu tại `app/` bằng `flutter create --platforms=android,ios --project-name bible_reminder --org <org-id> app`. Thay test bộ đếm mặc định bằng `app_renders_title`, kiểm tra màn tối thiểu có nhãn `Bible Reminder`; chạy đỏ trước khi thay giao diện mặc định.
- [ ] Từ `app/`, chạy `flutter analyze` và `flutter test`; phải xanh. `flutter run -d <device>` phải mở được trên từng máy thật; ghi kết quả Android và iOS riêng. Không cần scaffold backend, đăng nhập hay kiến trúc nhiều package.

### T2. Spike iPhone — Screen Time report và tín hiệu mốc

**Tệp dự kiến:** `app/ios/Runner/ScreenTimeBridge.swift`, `app/ios/Runner/ScreenTimeReportView.swift`, target `app/ios/ReadingUsageReport/`, extension monitor riêng nếu thử mốc, `app/lib/spike/ios_usage_spike.dart`, `docs/spikes/ios-screen-time.md`.

- [ ] Qua API Family Controls, thử cấp/từ chối/thu hồi quyền, chọn app bằng picker và kiểm chứng không lẫn category/app khác; xác minh UI có thể hiển thị lựa chọn qua nhãn native hoặc cách xác nhận thích hợp với token mờ. Không tự dò danh tính app từ token.
- [ ] Nhúng `DeviceActivityReport` SwiftUI vào một platform view Flutter. Giữ số phút trong report extension. Trên iPhone thật: dùng app đọc rồi dùng một app khác; báo cáo chỉ phản ánh app đã chọn, render trong khung và cập nhật khi quay lại; kiểm tra khoảng ngày/tháng/năm riêng, từ chối quyền không hiện `0 phút`.
- [ ] Nếu có quyền phù hợp, thử riêng `DeviceActivityMonitor` với một mục tiêu ngắn. Xác nhận mốc không kích hoạt do app khác, không nhân đôi sau refresh và tín hiệu cũ không được tính sau khi đổi mục tiêu/ngày. Không ghi dữ liệu báo cáo qua App Group hoặc channel. Nếu không xác minh được API/phạm vi tín hiệu, chọn report-only cho đề xuất, không cấp quà.
- [ ] Build/ký trên Mac, thử thiết bị thật và xác minh điều kiện phân phối với bundle ID. Ghi phiên bản iOS, trạng thái entitlement, ba kết quả **báo cáo / tín hiệu mốc / số phút đọc được trong app chính** và evidence đã ẩn dữ liệu cá nhân. Ghi rõ các lỗi hoặc mục chưa chạy; trình người dùng chọn nhánh ở bảng trên trước khi làm màn iOS phụ thuộc tiến độ/quà.

### T3. Spike Android — đo app đọc được chọn

**Tệp dự kiến:** `app/android/app/src/main/kotlin/<org>/bible_reminder/UsageAccessBridge.kt`, `app/android/app/src/main/AndroidManifest.xml`, `app/lib/spike/android_usage_spike.dart`, `docs/spikes/android-usage-access.md`. Spike dùng package của duy nhất app đọc đã chốt; nếu cần kiểm tra app có cài, khai báo đích cụ thể bằng `<queries><package …/></queries>`. Không dùng `QUERY_ALL_PACKAGES` cho MVP.

- [ ] Đặc tả `readSelectedAppDay` trả `{date, status, seconds?}`; `seconds` chỉ có khi nguồn trả được tổng hợp lệ. Trước khi parse dữ liệu OS, viết test native cho hai khoảng sử dụng rời nhau, phiên chồng hai ngày và lặp bản đọc cùng ngày. Các test này phải đỏ trước hiện thực logic.
- [ ] Thử `UsageStatsManager` trên máy thật sau khi cấp Usage Access qua Settings; so sánh event và bucket tổng hợp trước khi chọn nguồn. Không lưu event thô của app khác. Refresh khi app mở/quay lại, không cần service chạy nền cho spike.
- [ ] Chạy một kịch bản có đối chứng: khoảng 5 phút trong app đọc, 2 phút app khác, khóa máy; bật/tắt quyền và refresh lặp. Ghi đồng hồ đối chứng và số API, tiêu chí spike đề xuất là sai lệch không quá 60 giây trong phiên đọc có kiểm soát, không cộng phần app khác/khóa máy, không cộng trùng. Kiểm tra nửa đêm, múi giờ, khởi động lại và giới hạn lịch sử event; đối chiếu Digital Wellbeing nếu thiết bị có.
- [ ] Chạy `cd app/android && ./gradlew testDebugUnitTest`; kiểm tra bản build cài được trên Android thật. Ghi nguồn chọn, giới hạn truy hồi, trạng thái khi thiếu dữ liệu và yêu cầu Play về quyền/dữ liệu. Nếu không phân biệt được phiên ở nền/khóa máy hoặc phát hiện sai đáng kể, báo blocker thay vì coi là dữ liệu đọc.

## Giai đoạn 2 — Phạm vi MVP và các bước tích hợp phát hành

Có thể dựng và kiểm thử Flutter trước kết quả đo theo E2. Luồng số phút thật và lựa chọn phát hành iPhone vẫn phụ thuộc kết quả xác minh native và cổng duyệt iPhone.

### T4. Mục tiêu, thời lượng và SQLite

**Tệp dự kiến:** `app/lib/domain/{goal,usage,progress}.dart`, `app/lib/data/{local_store,usage_source}.dart`, `app/test/{goal,progress,local_store}_test.dart`.

**Hợp đồng:** `Goal.parse(String) -> Goal?`; `UsageSource.readDay(DateTime localDay) -> Future<UsageDay>`; `UsageDay` gồm ngày, trạng thái (`measured`, `permissionMissing`, `pending`, `unavailable`, `reportOnly`) và `seconds` chỉ có ở `measured`. Adapter iOS báo `reportOnly` khi chỉ có báo cáo. Tín hiệu mốc nếu được duyệt là dữ liệu riêng, không phải `UsageDay.seconds`. Report-only không có trạng thái dưới/vượt mục tiêu theo số; có tín hiệu hợp lệ chỉ hiển thị đạt, chưa có tín hiệu không đồng nghĩa chưa đạt. Thiếu quyền và đang chờ hiển thị riêng ở cả hai hệ.

- [ ] Viết test đỏ: `goal_bounds` nhận 1 và 180, bác 0, 181, rỗng và số lẻ; `progress_caps_at_goal` với 12 phút/10 phút cho thanh 100% và dư 2 phút; `daily_refresh_replaces` ghi lại cùng ngày không nhân đôi; `report_only_never_unlocks_rewards`; phân biệt `measured(seconds: 0)` với `permissionMissing`/`pending`; qua nửa đêm và đổi múi giờ theo quy tắc chốt sau spike.
- [ ] Lưu mục tiêu duy nhất và số đo Android theo ngày/app đã chọn bằng ghi thay thế có khóa duy nhất; không cộng dồn mỗi lần refresh. Tính ngày/tháng/năm và tổng phút từ cùng nguồn. Giữ giây trong dữ liệu; mức mở tranh quyết định theo giây, làm tròn riêng khi hiển thị. Mốc 45/90/180 phút và các mảnh trong prototype là mẫu, chỉ dùng release sau khi được duyệt. Không tạo bản ghi cho nguồn chỉ hiển thị báo cáo.
- [ ] Chạy `cd app && flutter test test/goal_test.dart test/progress_test.dart test/local_store_test.dart`; toàn bộ xanh, gồm mở lại DB và ghi cùng ngày hai lần. Chọn một thư viện SQLite hỗ trợ thiết bị và runner test; khóa phiên bản sau khi thử tương thích.

### T5. Nối năm màn với dữ liệu thật

**Tệp dự kiến:** `app/lib/screens/{goal_setup,today,journal,album,community}_screen.dart`, `app/lib/ui/editorial_theme.dart`, `app/test/editorial_flow_test.dart`, `app/integration_test/device_flow_test.dart`.

- [ ] Tạo test widget đỏ: lần đầu vào goal setup; bấm +/− và nhập số; lưu chuyển Hôm nay; hủy không lưu; bốn tab mở đúng màn. Kiểm tra Hôm nay khi chưa có quyền không hiện `0 phút`; iOS report-only không dùng số mẫu và không mở tranh theo phút. Kiểm tra 320 px tương đương và chữ phóng lớn không tràn, các nút chính có vùng bấm tối thiểu 44 điểm logic.
- [ ] Dựng đúng layout đen trắng đã duyệt. Hôm nay hiện mục tiêu và tiến độ theo nguồn khả dụng; Nhật ký có Ngày/Tháng/Năm và cách xem số liệu chi tiết trên Android; trên iPhone dùng cách trình bày đã duyệt sau spike. Bộ tranh riêng tư, chỉ mở từ dữ liệu hợp lệ; Trang chung hiển thị **Chưa có bài đăng**. Không trộn dữ liệu giả vào luồng phát hành.
- [ ] Chạy `flutter analyze`, `flutter test` và `flutter test integration_test/device_flow_test.dart -d <device>` từ `app/`; thử VoiceOver/TalkBack, chữ lớn, sửa mục tiêu, cấp/thu hồi quyền, mở lại app và mất mạng trên hai máy thật. Ghi kiểm tra báo cáo native riêng nếu integration test Flutter không đọc được nội dung extension.

### T6. Kiểm tra bản phát hành

- [ ] Trên Android tạo bản AAB ký; trên Mac tạo bản iOS Archive/IPA ký có entitlement phù hợp. Chỉ gửi Play internal testing/TestFlight nếu được duyệt; không tự phát hành công khai.
- [ ] Chốt thông tin quyền riêng tư, sao lưu, quyền artwork/font và điều kiện store. Xác minh không xuất telemetry về dữ liệu đọc và trạng thái thiếu quyền/hỗ trợ vẫn giải thích đúng. Thử bản cài phân phối nội bộ trên cả hai hệ trước khi báo sẵn sàng.
- [ ] Khi được phép commit, chỉ stage tệp app, test và docs có chủ đích; không stage `.superpowers/`, session keys, provisioning profiles, signing keys hoặc log dữ liệu thật. Chia commit theo nhóm đã kiểm chứng (`chore: scaffold flutter app`, `feat: connect supported usage sources`, `feat: build editorial reminder screens`).

## Bàn giao và thứ tự duyệt

Không triển khai theo các mã T1–T6 ở tài liệu lịch sử này. Dùng các mốc M0–M9 trong [kế hoạch MVP hợp nhất](2026-11-30-bible-reminder-full-mvp.md), bao gồm cả cổng phát hành.
