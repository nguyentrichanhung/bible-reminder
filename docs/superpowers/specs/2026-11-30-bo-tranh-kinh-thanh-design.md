# Bible Reminder — Bộ tranh Kinh Thánh

**Trạng thái:** Người dùng đã duyệt hướng thiết kế và bản xem trước. Tài liệu này ghi lại phạm vi để rà soát trước khi lập kế hoạch triển khai.

## Mục tiêu

Giúp người đọc Kinh Thánh trên Android và iPhone thấy thành quả sau mỗi phần đọc, có món quà muốn sưu tập và biết bắt đầu từ đâu khi quay lại. Việc đọc và rủ một người bạn đọc trọn chặng vẫn là hoạt động chính. Giao diện tiếng Việt, có lối mở đoạn đọc bằng tiếng Anh và tiếng Hàn.

## Các phương án đã cân nhắc

- **Dấu sách cuối chặng (v6):** giữ được một ý từ đoạn đọc, nhưng trong lúc đọc chưa thấy món quà thành hình và chưa có một bộ rõ ràng để sưu tập.
- **Bộ tranh mở theo phần (v7, được chọn):** thấy tranh hiện dần, lưu tranh hoàn chỉnh trong một bộ có tên và biết cần đọc gì để nhận tranh kế. Đổi lại, mỗi chặng cần một hình minh họa và một câu gợi nhớ riêng.

## Luồng đã chốt

1. **Đọc một phần, mở một mảnh.** Chặng mẫu có 3 phần. Mỗi phần được người đọc đánh dấu đã đọc làm hiện thêm một mảnh của tranh hiện tại, từ `0/3` đến `3/3`. Một phần đã ghi nhận không thể mở thêm mảnh lần nữa. Không dùng số phút đọc để quyết định quà.
2. **Đọc trọn chặng, nhận tranh.** Khi người đọc đủ phần, tranh hoàn chỉnh tự vào bộ sưu tập riêng, đúng một lần. Tranh có hình minh họa, tên, đoạn Kinh Thánh và một câu gợi nhớ. Người đọc có thể xem lại, không cần đăng bài, gửi lời nhắn, hay làm thêm việc để nhận. Quà và tiến độ đã đạt không hết hạn hoặc bị xóa vì bỏ lỡ ngày đọc.
3. **Biết mình đọc gì tiếp.** Bộ mẫu *Từ hạt giống đến bình an* gồm *Hạt giống*, *Qua cơn bão*, *Đồng cỏ xanh*. Thấy tên và hình thu nhỏ của tranh chưa nhận, đoạn cần đọc và số tranh đã nhận trong bộ. Khi nhận đủ ba tranh, bộ hiển thị hoàn thành. Màn hình đưa ra đoạn tiếp theo; có thể chọn nhịp đọc quen thuộc, chẳng hạn **Sau bữa sáng**, hoặc để sau. Nhịp đọc không phải điều kiện nhận quà.
4. **Đọc cùng nhau, nhận thành quả theo hai mức.** Hai người cùng theo một chặng và có thể đọc vào thời điểm khác nhau. Tiến độ chung chỉ tính phần cả hai đã đọc. Mỗi người vẫn nhận tranh khi tự đọc đủ; khi cả hai hoàn thành, tranh thêm dấu **Đọc cùng nhau**, không phát thêm một bản sao. Có thể bắt đầu chặng kế tiếp trong lúc chờ bạn hoàn thành.

## Ranh giới và kiểm tra

- Không dùng điểm, bảng xếp hạng, hộp quà ngẫu nhiên, đếm ngược hay chuỗi ngày gây mất tiến độ. Không hiển thị danh tính hay hoạt động đọc riêng trong quà công khai; bộ sưu tập và nhịp đọc mặc định riêng tư. Trang chung không phải điều kiện nhận quà. Nếu có gợi ý đăng cột mốc, chỉ đăng khi người dùng xác nhận. Phạm vi hiển thị Trang chung, cách bảo vệ người dùng trẻ và quyền xem giữa các tài khoản chưa được chốt trong thiết kế này.
- Trạng thái mở mảnh, đã nhận và hoàn thành chung có nhãn chữ; không chỉ phân biệt bằng màu. Màn hình sản phẩm không có nút giả lập bạn đọc xong. Bộ mẫu có thể dùng bản phác thảo; trước khi phát hành cần xác nhận nguồn và quyền sử dụng hình minh họa, bản dịch và nội dung trích nếu có.
- Tiêu chí nghiệm thu: mỗi lượt đọc hợp lệ mở đúng một mảnh; bấm lại không tăng tiến độ; đọc đủ vẫn nhận tranh nếu bạn chưa xong; khi bạn đọc đủ thì chỉ thêm dấu chung; đọc chặng kế tiếp giữ nguyên tranh đã nhận; bỏ qua nhịp đọc và không đăng bài vẫn nhận quà. Bản xem trước chỉ mô phỏng trong phiên, chưa lưu tài khoản, đồng bộ hay gửi thông báo thật. Chưa đánh giá hiệu quả duy trì thói quen với người dùng thật.

## Tham khảo thiết kế

- [Khan Academy — Course and Unit Mastery](https://support.khanacademy.org/hc/en-us/articles/115002552631-What-are-Course-and-Unit-Mastery): tiến độ theo từng phần, không dùng để chấm điểm đọc Kinh Thánh.
- [Duolingo — Achievement Badges](https://blog.duolingo.com/achievement-badges/): tập hợp thành quả vào một nơi để xem lại.
- [Khan Academy — Student dashboard](https://support.khanacademy.org/hc/en-us/articles/46935588089997-How-do-I-use-the-student-dashboard-in-Khan-Academy): đưa việc tiếp theo ra màn hình chính, không lấy hạn chót hay chuỗi ngày của họ.
