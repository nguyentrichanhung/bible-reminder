# Bible Reminder 1.0: giao diện mới, Community và bản phát hành Android

**Trạng thái:** bản nháp, chờ chủ dự án duyệt. Các mockup đã được duyệt trong buổi brainstorm ngày 01/12/2026. Mockup nằm ở `.superpowers/brainstorm/1246172-1796093745/content/`, gồm `direction.html` (hướng A), `start-journal.html`, `album-rewards.html`, `design-md-align.html` và `account-settings.html`. Nếu mockup và tài liệu này khác nhau thì theo tài liệu này.

Tài liệu này thay thế hoặc bổ sung các spec ngày 30/11 ở những điểm sau:
- Giao diện chuyển sang tiếng Anh.
- Community trở thành bảng tin thật.
- Ngưỡng của bộ tranh đổi sang giá trị phát hành.
- Ứng dụng đọc Kinh Thánh do người dùng tự chọn trong app.

Các nguyên tắc cũ vẫn giữ nguyên:
- Đo số phút bằng Usage Access và không cho nhập tay.
- Mục tiêu, số phút và bộ tranh là riêng tư.
- Không dùng chuỗi ngày liên tiếp (streak) để làm mất tiến độ.
- Không bắt chia sẻ mới được nhận quà.

## Ý định

App lên Google Play cho người dùng nói tiếng Anh. Bản hiện tại chạy đúng nhưng trông như bản thử: chữ thừa, khoảng trắng chết, tranh chỉ là vài nét kẻ và Community để trống. Bản 1.0 cần:

- Trông như một sản phẩm có chủ đích, với chất "giấy và mực" của một cuốn Kinh Thánh hay dùng.
- Có phần thưởng đủ dài để giữ người đọc trong nhiều tháng.
- Có Community kiểu Duolingo. Người dùng chỉ chia sẻ thẻ thành tích do app dựng sẵn, nên không có nội dung tự viết cần kiểm duyệt.
- Phát hành được trên Play Store.

## Mục tiêu, ngoài phạm vi và điều phải tránh

**Mục tiêu**
- Làm lại Start (onboarding), Today, Journal và Album theo hướng A, đặt trên khung DESIGN.md. Toàn bộ chữ trong app là tiếng Anh.
- Có nội dung phần thưởng đầy đủ: 12 tranh, mỗi tranh kèm câu Kinh Thánh.
- Community gồm bảng tin công khai, thẻ thành tích, reaction, ẩn bài, và một màn quản trị cho admin.
- Lời nhắc đọc mỗi ngày.
- Bản AAB ký bằng khóa phát hành, kèm đủ tài liệu cho Play Console.

**Ngoài phạm vi**
- Phát hành iOS. Phần iOS, gồm cả Sign in with Apple, chỉ được viết code. Chưa build hay thử được vì chủ dự án chưa có máy Mac và tài khoản Apple Developer, và quyền Screen Time cũng chưa được Apple duyệt. Code iOS phải được ghi rõ là "chưa kiểm chứng".
- Giao diện tiếng Việt.
- Theo dõi bạn bè, Friends Quest và bình luận.
- Ảnh đại diện do người dùng tải lên.
- Đồng bộ mục tiêu và số phút lên máy chủ.

**Điều phải tránh** (nếu xảy ra thì coi như thất bại dù app vẫn chạy)
- Số phút, mục tiêu hoặc tên ứng dụng đọc bị lộ ra Community hay gửi lên máy chủ.
- Người dùng đăng được chữ tự do, ngoài tên hiển thị.
- Thiếu quyền truy cập hoặc thiếu dữ liệu mà hiển thị như "0 min".
- Bỏ lỡ một ngày làm mất tiến độ hoặc mất tranh đã mở.
- Khóa ký phát hành hoặc khóa dịch vụ Supabase bị đưa vào Git.

## Ràng buộc

- Stack giữ nguyên: Flutter/Dart, nguồn Android dùng Kotlin `UsageStatsManager` qua platform channel, dữ liệu cục bộ dùng SQLite (`sqflite`).
- Máy chủ là **Supabase**: Auth, Postgres có Row Level Security và Edge Functions. Chủ dự án chọn Supabase để dùng chung cho iOS.
- Đăng nhập Google trên Android. Trên iOS có thêm Sign in with Apple, vì App Store bắt buộc khi app có đăng nhập Google.
- Play Store, đối tượng 13+. App có bảng tin công khai với người lạ nên không đăng ký vào nhóm Families.
- Chính sách UGC của Google Play: tên hiển thị là nội dung người dùng tạo. Ở đây "Hide" (ẩn một bài hoặc ẩn một người) đóng vai trò cơ chế chặn và tín hiệu báo cáo, vì mỗi lượt ẩn được đếm và hiện cho admin. Nếu Google yêu cầu một nút báo cáo riêng, chỉ cần thêm dòng "Hide and tell the admin" vào menu ⋯.
- Nội dung Kinh Thánh dùng **World English Bible (WEB)**, thuộc phạm vi công cộng. Trước khi phát hành phải đối chiếu từng câu với văn bản WEB chính thức (ebible.org).
- Phông Newsreader và Inter Tight (giấy phép OFL) được đóng gói vào app. App không tải phông qua mạng.

## Các hướng đã cân nhắc

**Hướng hình ảnh**
- **A · Paper and ink (được chọn).** Nền giấy, chữ có chân cho tiêu đề và con số, một màu đỏ ruy băng. Nhận diện rõ, hợp với Kinh Thánh, và tranh không lấn át con số.
- **B · Painting first.** Tranh chiếm nửa trên màn hình. Tạo động lực mạnh nhất nhưng cần tranh hoàn thiện ở mức cao, và đẩy số phút xuống hàng thứ hai.
- **C · Editorial blocks** (đúng theo DESIGN.md). Gần bản hiện tại nhất nhưng chung chung nhất.

Sau đó chủ dự án yêu cầu đồng bộ với DESIGN.md. Bản được duyệt là **A đặt trên khung DESIGN.md**, chi tiết ở mục Hệ thống hình ảnh.

**Community**
- **Chỉ chia sẻ ra ngoài qua menu Share** (không có máy chủ). Đơn giản nhất, nhưng không có bảng tin trong app.
- **Bảng tin chỉ hiện người mình theo dõi**, như Duolingo. Riêng tư hơn, nhưng lúc mới cài bảng tin trống.
- **Bỏ tab Community.**
- **Một bảng tin công khai cho mọi người dùng (được chọn).** Mở ra là có nội dung ngay. Riêng tư được giữ vì chỉ thẻ người dùng tự bấm Share mới công khai.

**Kiểm duyệt**
- **Có nút Report và tự ẩn khi đủ 3 báo cáo.** Chủ dự án đã bỏ hướng này.
- **Admin tự duyệt toàn bộ bài, người xem chỉ được ẩn, và lượt ẩn được đếm làm tín hiệu (được chọn).**

**Lời nhắc**
- **Nhắc mỗi ngày vào giờ người dùng chọn (được chọn).**
- **Chỉ nhắc buổi tối khi chưa đạt mục tiêu.** Hướng này không làm được trên iOS.
- **Không có lời nhắc.**

## Hệ thống hình ảnh (A trên khung DESIGN.md)

**Theo DESIGN.md:**
- Khoảng cách theo thang 4, 8, 12, 16, 24, 32, 48.
- Bo góc 8 cho ô, 24 cho khối màu và bottom sheet. Nút dạng viên thuốc (pill).
- Nút chính đen chữ trắng, nút phụ trắng có viền #e6e6e6.
- Mục đang chọn tô nền đen: tab dưới, nút chuyển Week/Month/Year, mức chọn nhanh.
- Không đổ bóng. Đường viền mảnh #e6e6e6, đường kẻ phụ #f1f1f1.
- Mỗi màn hình có tối đa một khối màu pastel.

**Khác DESIGN.md, đã duyệt** (ghi thêm vào mục "App" trong DESIGN.md):
- Nền app là `surface-soft` #f7f7f5. Các ô nằm trên nền là màu trắng.
- Phông chữ:
  - Newsreader (chữ có chân, 400) cho tiêu đề màn, con số lớn và câu Kinh Thánh.
  - Inter Tight (400/500) cho chữ giao diện, thay figmaSans vì figmaSans không có giấy phép dùng trong app.
  - Chữ mono cỡ 11 cho ngày tháng và thông tin phụ, viết thường như câu bình thường, không viết hoa toàn bộ.
- Màu nhấn duy nhất là đỏ ruy băng #9E2B25. Chỉ dùng cho tiến độ, cột hoặc ngày hôm nay, và vạch bước trong Start.
- Một mức chữ phụ #555 (độ tương phản khoảng 7:1 trên nền).
- Không dùng: marquee, bảng giá, footer, nút magenta.
- Số dùng chữ số đều cột (tabular). Thời lượng viết dạng `14 min` và `3 h 40 min`.

## Các màn hình

Thanh tab dưới có Today, Journal, Album và Community. Tab đang chọn là viên thuốc đen. Không có thanh tiêu đề trên cùng; mỗi màn tự có tiêu đề bằng chữ có chân.

### Start: hiện ở lần mở app đầu tiên, có vạch đánh dấu bước

1. **Goal.** "How long do you want to read each day?"
   - Nút tròn −/+ hai bên một con số lớn (giá trị 1–180, gõ trực tiếp được).
   - Bốn mức chọn nhanh 10, 15, 20, 30. Mặc định 20.
   - Nút "Continue".
2. **Reading app.** "Where do you read your Bible?"
   - Danh sách app có trên máy, lấy bằng truy vấn intent LAUNCHER trong `<queries>`. Không dùng quyền `QUERY_ALL_PACKAGES` vì Play hạn chế quyền này.
   - Các app Kinh Thánh quen thuộc xếp lên đầu, ví dụ YouVersion. Package name cụ thể do builder kiểm tra.
   - "Show all apps" để hiện phần còn lại.
   - Lựa chọn lưu trên máy, thay cho `READER_PACKAGE` gắn lúc build.
   - Mỗi lúc chỉ đếm một app. Lịch sử số phút là **một lịch sử chung**, không tách theo app. Đổi app trong Settings thì giữ nguyên Journal, tổng phút, tranh và cột mốc; từ đó chỉ đếm phút của app mới. Dữ liệu cũ đang lưu theo `source_key` phải được chuyển sang lịch sử chung.
3. **Usage access.** "Let Bible Reminder see your time in {app}"
   - Một câu giải thích: chỉ đếm phút của app đã chọn, dữ liệu ở lại trên máy.
   - Nút "Open Settings" và nút "Not now".
   - Khi quay lại từ Settings với quyền đã bật thì đi tiếp.
4. **Reminder.** "When should we remind you?"
   - Giờ nhắc, mặc định 7:00, chạm vào để mở bộ chọn giờ của hệ thống.
   - Nút "Turn on reminder" (xin quyền thông báo trên Android 13+) và nút "Skip".

### Today

- **Đầu màn:** tiêu đề "Today", nhãn viên thuốc "Goal 20 min" (mở sửa mục tiêu) và nút bánh răng tròn 40px (mở Settings).
- **Khối kem:** ngày (mono), con số lớn "14 / 20 min", thanh tiến độ đỏ và một dòng trạng thái:
  - "6 min left today"
  - "Goal reached"
  - "10 min over goal"
- **Khi chưa đo được số phút:** khối kem thay con số bằng một dòng trạng thái tiếng Anh ngắn, kèm nút khi cần:
  - Thiếu quyền: "Allow usage access" và nút "Open Settings".
  - Chưa có số liệu: "Today's time isn't ready yet".
  - Không đo được: "Can't measure on this device".
  - Chỉ có báo cáo (iOS): "Shown in your iPhone Screen Time report".
- **Ô tranh:** tranh đang mở. Ví dụ "The Seed · Piece 2 of 3 · 16 min away". Chạm vào để mở tranh.
- **Hai số liệu:** "This month" và "This year", tổng số phút đã đo.

Những phần đã bỏ: "(tính đến hôm nay)", "thiếu N ngày", nút "Sửa mục tiêu" đứng riêng dòng, nút "Xem biểu đồ" và khoảng trắng chết.

### Journal

- Nút chuyển **Week / Month / Year**. "Week" thay cho kỳ "Day" hiện tại, vẫn là 7 ngày gần nhất.
- Đầu màn là một con số tổng bằng chữ có chân, kèm một dòng mono nêu khoảng thời gian, ví dụ "Nov 25 – Dec 1 · goal reached on 4 days".
- **Week:** 7 cột màu đen, một đường mục tiêu nét đứt.
  - Cột hôm nay màu đỏ.
  - Ngày không có dữ liệu là một vạch chấm, không vẽ thành cột 0.
  - Không có danh sách ngày dạng chữ dưới biểu đồ (chủ sở hữu yêu cầu 2026-12-02). Số phút từng ngày nằm trong nhãn đọc màn hình của mỗi cột.
- **Month:** dạng lịch.
  - Tròn đặc: đạt mục tiêu.
  - Vòng tròn: có đọc nhưng chưa đạt.
  - Ô trống: không có dữ liệu.
  - Một dòng chú thích bên dưới.
- **Year:** 12 cột theo tháng, vẽ giống Week, tháng hiện tại màu đỏ.
- Không có khối màu ở màn này, biểu đồ là điểm nhấn.

### Album

- Tiêu đề "Album" và một dòng mono, ví dụ "3 of 12 paintings · 6 h 52 min read".
- Tranh xếp theo bộ, mỗi bộ có tên nhỏ ở trên. Mỗi tranh là một hàng gồm:
  - Ảnh thu nhỏ: chỉ hiện các mảnh đã mở, mảnh chưa mở là ô màu #E9E4DA.
  - Tên tranh và ba chấm mảnh.
  - Bên phải: đoạn Kinh Thánh nếu đã xong, "X min to go" nếu đang mở, hoặc "Locked".
- **Trang chi tiết tranh:**
  - Tranh rộng hết màn hình. Các mảnh chưa mở bị che.
  - Tên bộ và vị trí, ví dụ "From Seed to Peace · 2 of 3".
  - Tên tranh, câu Kinh Thánh (chữ có chân) và đoạn tham chiếu.
  - Ngày hoàn thành.
  - Nút "Share to Community", chỉ hiện khi tranh đã xong và chưa đăng.
  - Tranh chưa xong hiện số phút còn thiếu thay cho câu Kinh Thánh.
- Không có "câu gợi nhớ" như spec cũ. Mockup đã duyệt chỉ có câu Kinh Thánh.

### Community

- **Bảng tin công khai**, bài mới nhất ở trên, cuộn vô hạn. Ai cũng đọc được, không cần đăng nhập.
- **Thẻ bài:** avatar, tên hiển thị, loại thành tích ("completed a painting" / "completed a set" / "reached a milestone"), thời gian tương đối, phần hình hoặc con số, và ba reaction **Amen**, **Well done**, **Keep going** kèm số đếm.
  - Mỗi người được chọn một reaction cho mỗi bài, đổi được hoặc bỏ được.
- **Menu ⋯ trên bài của người khác:** "Hide this post" và "Hide posts from {name}". Trên bài của mình: "Delete post".
- **Chưa đăng nhập:** một ô trên đầu bảng tin ghi "Share your paintings and milestones", kèm câu "Your minutes and goal stay private" và nút "Continue with Google". Trên iOS có thêm "Continue with Apple". Bấm reaction hoặc Share khi chưa đăng nhập cũng dẫn tới bước đăng nhập.
- **Tạo hồ sơ** sau lần đăng nhập đầu tiên:
  - Tên hiển thị dài 2–24 ký tự, lọc từ ngữ xấu. Sau lần đặt đầu tiên, mỗi người chỉ đổi tên được 30 ngày một lần. Tên đã bị admin khóa thì không đổi được.
  - Chọn một trong 8 avatar có sẵn: màu phẳng lấy từ bảng màu khối của DESIGN.md, mỗi avatar có một họa tiết nhỏ từ các tranh.
  - Nút "Join Community".
  - Tên tài khoản Google không bao giờ được hiển thị.

### Settings (mở từ nút bánh răng ở Today)

- **Reading:** Daily goal, Reading app, Usage access (trạng thái và lối mở cài đặt hệ thống).
- **Reminder:** bật/tắt nhắc và giờ nhắc.
- **Community** (khi đã đăng nhập):
  - Name and picture.
  - Hidden people: danh sách những người đã ẩn, bỏ ẩn được.
  - Sign out.
  - Delete account: hiện bảng xác nhận. Tên, avatar, bài đăng và reaction bị xóa khỏi máy chủ trong 30 ngày. Dữ liệu đọc ở lại trên máy.
- **About:** Privacy policy, Community guidelines, Version.
- **Admin** (chỉ hiện với tài khoản admin): "All posts".

### All posts (chỉ admin)

- Danh sách mọi bài, mới nhất ở trên. Sắp xếp lại được theo "Most hidden".
- Mỗi mục gồm: thẻ thu gọn, tên người đăng, "Hidden by N people", trạng thái Visible/Hidden.
- Thao tác:
  - **Hide / Unhide:** ẩn hoặc hiện bài với mọi người.
  - **Delete:** xóa hẳn bài.
  - **Reset name:** đổi tên người đăng thành "Reader" kèm 4 chữ số ngẫu nhiên.
  - **Lock name:** đặt lại tên như trên và khóa vĩnh viễn, người đó không đổi tên được nữa.
- Không có nút Report và không có hàng đợi báo cáo.

## Phần thưởng

Mỗi tranh có 3 mảnh. Mảnh mở khi **tổng số phút đã đo (cộng dồn)** vượt ngưỡng. Mảnh đã mở không bao giờ bị thu hồi. Giữ id `seed`, `sea`, `valley` cho bộ 1 để dữ liệu đã lưu vẫn khớp.

| Bộ | Tranh (id) | Câu Kinh Thánh (WEB) | Ngưỡng mở mảnh (phút, cộng dồn) |
|---|---|---|---|
| From Seed to Peace | The Seed (`seed`) | Mark 4:28 | 15 · 30 · 60 |
| | Through the Storm (`sea`) | Mark 4:39 | 90 · 120 · 150 |
| | Green Pastures (`valley`) | Psalm 23:2 | 180 · 210 · 240 |
| Light for the Path | The Lamp (`lamp`) | Psalm 119:105 | 300 · 360 · 420 |
| | Morning Mercies (`morning`) | Lamentations 3:22–23 | 480 · 540 · 600 |
| | City on a Hill (`city`) | Matthew 5:14 | 660 · 720 · 780 |
| Rivers and Roots | The Tree by the Stream (`tree`) | Psalm 1:3 | 870 · 960 · 1050 |
| | The Well (`well`) | John 4:14 | 1140 · 1230 · 1320 |
| | The Vine (`vine`) | John 15:5 | 1410 · 1500 · 1590 |
| Wings and Mountains | On Eagles' Wings (`eagle`) | Isaiah 40:31 | 1710 · 1830 · 1950 |
| | The Sparrows (`sparrow`) | Matthew 10:29–31 | 2070 · 2190 · 2310 |
| | The Hills (`hills`) | Psalm 121:1–2 | 2430 · 2550 · 2700 |

- Đọc 20 phút mỗi ngày thì xong các bộ sau khoảng 12 ngày, 39 ngày, 80 ngày và 135 ngày.
- Mỗi câu Kinh Thánh hiển thị nguyên văn bản WEB của đoạn đó. Nếu đoạn dài thì dùng câu then chốt và giữ đúng chữ.
- Khi xong cả 12 tranh, Album ghi "All 12 paintings complete". Bộ mới sẽ đến qua bản cập nhật app.
- **Tranh:** 12 tranh phong cảnh phẳng nhiều lớp, cùng một phong cách với ba tranh mẫu trong `album-rewards.html`.
  - Bảng màu ấm, không có người được vẽ chi tiết, không có chữ.
  - Mỗi tranh chia 3 mảnh dọc bằng nhau.
  - Mỗi tranh là một file riêng để sau này thay bằng tranh vẽ tay.

### Cột mốc tạo thẻ chia sẻ

| Cột mốc | Mã | Thẻ hiển thị |
|---|---|---|
| Hoàn thành một tranh (12) | `painting:<id>` | Tranh, tên, câu Kinh Thánh ngắn kèm tham chiếu |
| Hoàn thành một bộ (4) | `set:<id>` | Ba tranh cạnh nhau và tên bộ |
| Số ngày đạt mục tiêu: 1, 7, 30, 100, 365 | `goal-days:<n>` | "{n} days" lớn, kèm "of reaching the daily goal" |
| Tổng thời gian đọc: 10, 50, 100 giờ | `hours:<n>` | "{n} hours" lớn, kèm "of reading" |

- Mỗi lần mở app, app đo bù mọi ngày chưa đo kể từ lần mở trước, trong giới hạn lịch sử Android còn giữ. Đọc mà không mở app vẫn được tính. Chỉ tính từ ngày cài app, không tính lịch sử trước khi cài *(quyết định của người thiết kế)*.
- Số ngày đạt mục tiêu là **tổng số ngày**, không cần liên tiếp. Một ngày tính là đạt khi số phút đo được ≥ mục tiêu đang đặt vào ngày đó. Vì vậy mục tiêu được lưu kèm từng ngày đã đo, và đổi mục tiêu không làm thay đổi kết quả của những ngày trước *(quyết định của người thiết kế)*.
- Khi đạt một cột mốc, Today hiện một thông báo nhẹ, chạm vào để xem thẻ và nút Share. Cuối màn Album có mục "Milestones" liệt kê mọi cột mốc đã đạt, mỗi cột mốc chưa đăng có nút Share để chia sẻ sau *(quyết định của người thiết kế)*.
- Mỗi người chỉ đăng mỗi cột mốc một lần.

## Máy chủ (Supabase)

- **Dữ liệu:**
  - `profiles`: id, tên hiển thị, avatar, is_admin, name_changed_at, name_locked. Giới hạn 30 ngày và khóa tên được kiểm tra ở máy chủ, không chỉ trong app.
  - `posts`: id, người đăng, mã cột mốc, thời gian, hidden_by_admin.
  - `reactions`: bài, người, loại. Mỗi người một reaction cho mỗi bài.
  - `post_hides`: người, bài.
  - `person_hides`: người, người bị ẩn.
- **Đăng bài:**
  - App chỉ gửi **mã cột mốc**.
  - Một Edge Function kiểm tra mã nằm trong danh sách cố định và chưa được người đó đăng, rồi tạo bài.
  - Nội dung thẻ do app dựng từ mã, nên không có chữ tự do nào lên máy chủ.
  - Máy chủ không kiểm chứng được người dùng có thật sự đạt cột mốc hay không. Đây là rủi ro đã chấp nhận, vì nội dung thẻ vẫn chỉ là mẫu.
- **Phân quyền:**
  - Ai cũng đọc được bài chưa bị admin ẩn, kèm tên và avatar người đăng.
  - Chỉ chủ bài được xóa bài của mình.
  - Chỉ admin được ẩn, xóa bài, đặt lại tên và xem số lượt ẩn.
  - `is_admin` do chủ dự án đặt trực tiếp trong cơ sở dữ liệu. Người dùng không tự cấp được.
- **Xóa tài khoản:** một Edge Function xóa người dùng trong Auth và toàn bộ dữ liệu liên quan. Cần thêm một trang web xóa tài khoản để Play Console liên kết tới.
- **Gói Supabase:** gói miễn phí, cho cả dự án chính thức và một dự án thử riêng. Gói miễn phí tự tạm dừng sau khoảng 7 ngày không có hoạt động, nên dự án chính thức cần một tác vụ hẹn giờ gọi cơ sở dữ liệu mỗi ngày (builder chọn cách chạy). Khi máy chủ không phản hồi, Community hiện một dòng "Community is unavailable right now" và các tab còn lại vẫn chạy bình thường.
- **Bảo mật:** URL và anon key đưa vào lúc build. Service key chỉ nằm trong Edge Functions, không bao giờ có trong app hay Git.

## Lời nhắc

- Thông báo cục bộ mỗi ngày vào giờ đã chọn, không cần máy chủ.
- Trên Android: nếu đến giờ nhắc mà hôm đó số phút đo được đã đạt mục tiêu thì bỏ qua lời nhắc.
- Không dùng quyền báo thức chính xác (`SCHEDULE_EXACT_ALARM`). Lời nhắc lệch vài phút là chấp nhận được.
- Nội dung thông báo: "Time to read" / "{n} min to reach today's goal". Chạm vào thì mở app đọc đã chọn.

## Bản phát hành Android

- **Tên app:** "Bible Reminder". Package giữ `vn.biblereminder.bible_reminder` (không đổi được sau lần phát hành đầu). Phiên bản 1.0.0.
- **Icon thích ứng (adaptive icon):** dải ruy băng đỏ trên nền #f7f7f5. Splash cùng màu nền.
- **Sao lưu:** bật Android Auto Backup cho dữ liệu cục bộ (mục tiêu, lịch sử phút, tranh, cột mốc). Bản sao lưu nằm trong Google Drive của chính người dùng, không qua máy chủ của app. Cách này thay quyết định tắt sao lưu trước đây (commit 501d5b8), và chính sách quyền riêng tư phải nêu rõ điều này. Cài lại app hoặc đổi điện thoại thì khôi phục được tiến độ.
- **Ký app:**
  - Chủ dự án tạo upload key, giữ ngoài repo. `key.properties` nằm trong `.gitignore`.
  - Dùng Play App Signing.
  - Bản release không còn ký bằng khóa debug. Build fail nếu thiếu khóa phát hành.
- Build AAB có bật R8 và thu gọn tài nguyên. Kiểm tra trên máy thật ở các trường hợp:
  - Cấp và thu hồi quyền.
  - Qua nửa đêm.
  - Chọn app đọc.
  - Lời nhắc khi đã đạt và chưa đạt mục tiêu.
  - Đăng nhập, đăng bài, reaction, ẩn, xóa tài khoản.
- **Tài liệu cho Play Console:**
  - Chính sách quyền riêng tư và quy tắc cộng đồng ở dạng trang web. App mở các trang này từ About.
  - Trang xóa tài khoản.
  - Bảng khai báo Data safety:
    - Thu thập: email và id tài khoản qua đăng nhập, tên hiển thị, nội dung bài (thành tích).
    - Không thu thập: số phút và danh sách app. Chúng ở lại trên máy, hoặc nằm trong bản sao lưu Android của chính người dùng.
  - Đối tượng 13+.
  - Khai báo Usage Access, kèm lý do và video nếu Play yêu cầu.
  - Nội dung trang Store: mô tả ngắn, mô tả dài, ảnh chụp màn hình.

## Để builder quyết định

- Thư viện cụ thể: Supabase Flutter, Google Sign-In, thông báo cục bộ, cách chạy kiểm tra nền cho lời nhắc trên Android, vẽ tranh bằng SVG hay `CustomPainter`.
- Cách tổ chức chuỗi chữ tiếng Anh, chỉ cần đặt ở một nơi.
- Danh sách package của các app Kinh Thánh quen thuộc.
- Họa tiết của 8 avatar và chi tiết vẽ 12 tranh, miễn đúng phong cách đã duyệt.
- Danh sách từ cấm trong tên và cách lưu trữ các trang web pháp lý.
- Chia công việc thành các kế hoạch riêng theo thứ tự: (1) giao diện, phần thưởng và lời nhắc; (2) Community và Supabase; (3) phát hành Android.

## Việc chủ dự án cần cung cấp

- Tài khoản Google Play Console (cá nhân) và upload key.
- Ít nhất 12 người thử kín trong 14 ngày liên tục. Đây là điều kiện để tài khoản cá nhân được xin lên production. Mốc hoàn thành của dự án này là **bản thử kín (closed testing) đã lên Play Console**; việc xin lên production làm sau khi đủ 14 ngày.
- Dự án Supabase cùng cấu hình OAuth Google (và Apple khi phát hành iOS).
- Tài khoản admin đầu tiên.
- Email liên hệ ghi trong chính sách quyền riêng tư.
