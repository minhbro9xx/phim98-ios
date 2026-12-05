# Phim98 iOS 1.1.0 so với Android 2.0.3: so sánh từng phần

Đối chiếu từng file Kotlin của bản Android (`phim98-android/app/src/main/java/top/au98/phim/ui/*.kt`) với bản SwiftUI.
Ảnh chụp đặt cạnh nhau:
- **Android:** `phim98-android/app/build/parity/*.png`, chụp bằng Robolectric với dữ liệu thật của phim.au98.top, ở chế độ khách.
- **iOS:** máy ảo iPhone trên GitHub Actions, file `shots.zip` trong Release `latest`.
- **Trang so sánh:** `compare/index.html`.

Ký hiệu: ✅ đã giống Android · ➕ trước thiếu, nay đã thêm · ✏️ trước khác, nay đã sửa cho giống · ⚠️ khác có chủ ý (lý do ở mục cuối).

## 1. Khung app (Common.kt → RootView.swift, Components.swift, Icons.swift)

| Phần | Bản iOS 1.0.0 (cũ) | Bản iOS 1.1.0 |
|---|---|---|
| Thanh đầu (logo, chữ Phim**98** màu chuyển sắc, ô tìm kiếm, nút quà) trên mọi trang trừ trình phát | Không có | ➕ TopHeader cao 54, ô tìm 36, nút quà viền vàng khi đang ở trang Nhận thưởng |
| Tìm kiếm ngay trên thanh đầu, đang ở trang kết quả thì thay trang | Trang tìm kiếm riêng có ô nhập | ✏️ Giống Android: Enter → trang kết quả “Kết quả cho …” |
| Thanh tab dưới: icon vẽ tay giống Android, chữ “Trang chủ / Hội viên / Danh sách / Tôi” | Tab mặc định của iOS với SF Symbols | ✏️ TabBar tự vẽ cao 58, icon lấy đúng đường SVG của Android, tab đang chọn tô nền accent nhạt |
| Thanh tab vẫn hiện dưới trình phát; chỉ ẩn khi xem phim ngang toàn màn hình | Ẩn | ✏️ |
| Icon | SF Symbols (khác hẳn) | ✏️ Đọc lại toàn bộ 45 đường SVG của Android (bộ đọc SVG M/L/H/V/C/S/Q/T/A/Z) |
| Hộp thoại xác nhận, hộp thoại trang Tôi: hộp giữa màn hình kiểu web | Bảng iOS trượt từ dưới lên | ✏️ WebModal giống Android |
| Toast 2,8 giây, màu đỏ khi lỗi | Có, kiểu khác | ✏️ |
| Nút (Sm 34 / Md 42 / Xl 52), Chip, Tag, Badge, Card, tiêu đề mục (top 32, bottom 14), đồng xu credit, ảnh bìa khi chưa có ảnh (nền chuyển sắc + tên phim) | Kích thước, màu, bo góc khác | ✏️ Đúng thông số Android |
| Lưu dữ liệu trang trên máy, mở lại hiện ngay rồi cập nhật (như rememberApi) | Không có | ➕ Api.cached / getCached |
| Đổi ngôn ngữ vẽ lại toàn bộ giao diện | Một phần | ✏️ |

## 2. Trang chủ (HomeScreen.kt → HomeView.swift)

| Phần | Cũ | Mới |
|---|---|---|
| Hàng chip nhanh: Shorts (đỏ), Phim ngang (xanh), rồi các thể loại | Thiếu chip Shorts/Phim ngang | ➕ |
| Banner phim ngang, tự chuyển mỗi 5 giây, nhãn “PHIM NGANG”, nút “Xem ngay”, chấm trang | Khác bố cục | ✏️ |
| Xem tiếp (thẻ có thanh tiến độ, nút ▶) | Có, thẻ khác | ✏️ |
| Phim ngang mới (thẻ rộng 74%) | Thiếu | ➕ |
| Phim ngang xem nhiều (lưới 2 cột) | Thiếu | ➕ |
| Phim ngắn dọc + “Lướt Shorts ›” | Có, thẻ khác | ✏️ |
| Phim nổi bật: 6 phim, 3 cột, số hạng 1·2·3 nghiêng có viền | Không có số hạng | ✏️ |
| Khám phá: lưới 2 cột so le, chèn thẻ “Bảng xếp hạng” (ô thứ 2) và “Mới lên sóng” (ô thứ 7) | Thiếu | ➕ |
| Kéo xuống để tải lại | Có | ✅ |

## 3. Trang phim, tìm kiếm, thể loại, xếp hạng (SeriesScreen.kt → SeriesView.swift)

| Phần | Cũ | Mới |
|---|---|---|
| Bìa 110 (2:3, bo 16), tên 21, tên gốc, chip thể loại bấm được, xuống dòng tự động | Chip không bấm được, không có tên gốc | ✏️ |
| Nhãn “PHIM NGANG 16:9” hoặc “PHIM DỌC 9:16” + “N tập · lượt xem” | Chỉ nhãn “16:9” | ✏️ |
| Nút “▶ Xem tiếp tập N / Xem từ tập 1”, “♡ Yêu thích / ♥ Đã thích” | Chữ khác | ✏️ |
| Thẻ “MIỄN PHÍ N tập đầu · các tập sau X credit/tập hoặc xem quảng cáo để mở · VIP xem tất cả ›” | Câu khác | ✏️ |
| Lưới tập: ô tối thiểu 62, cao 46, khoá vàng ở góc, tập đang xem tô chuyển sắc | Khoá xám | ✏️ |
| Nút “Tải các tập mở” ở trang phim | Có (Android không có) | ✏️ Bỏ; tải từng tập trong trình phát giống Android |
| Trang danh sách: nút ‹, tiêu đề, “N phim”; 3 poster kèm lượt xem, hoặc 2 thẻ rộng nếu toàn phim ngang | Khác | ✏️ |
| Xếp hạng: nút chọn tự vẽ (🔥 Xếp hạng / ✦ Mới lên sóng), hàng có số hạng vàng/bạc/đồng, ảnh 64×86, “N tập · 👁 lượt xem”, 3 nhãn thể loại | Nút chọn mặc định của iOS | ✏️ |

## 4. Trình phát (PlayerScreen.kt → PlayerView.swift, PlayerModel.swift)

| Phần | Cũ | Mới |
|---|---|---|
| Reel dọc: vuốt lên/xuống quá 140 điểm để đổi tập, chạm để dừng/phát, nút ▶ tròn 68 | Ngưỡng 90, icon khác | ✏️ |
| Cột nút bên phải tròn 46: ♥ · ☰ Tập · CC · loa · Tải (đang tải thì hiện vòng quay, xong thì dấu ✓) | Icon SF, CC chỉ bật/tắt | ✏️ |
| Thanh tua màu chuyển sắc, có núm khi dừng/kéo, hiện “thời gian / tổng” khi kéo | Màu đỏ, không có thời gian | ✏️ |
| Phim ngang: chạm để hiện/ẩn điều khiển, **chạm đúp trái/phải tua ±10 giây, giữa = dừng/phát** | Không có chạm đúp | ➕ |
| Thanh trên ‹ tên ⚙; nút play giữa; hàng dưới: play, tập trước, tập sau, loa, thời gian, CC, “☰ Tập”, toàn màn hình | Thiếu tập trước, ☰ Tập | ✏️ |
| Toàn màn hình: hàng nút viên (Tốc độ, Danh sách tập, Phụ đề, Tự động ✓, Tập tiếp ›) + thanh độ sáng bên trái | Thiếu | ➕ |
| Bảng chọn tự vẽ: nằm dưới khi màn hình dọc (cao tối đa 62%), nằm bên phải rộng 360 khi xoay ngang | Bảng iOS mặc định | ✏️ |
| Bảng Phụ đề: Tắt + **chọn từng ngôn ngữ** | Chỉ bật/tắt, luôn lấy tiếng Việt | ➕ |
| Bảng Tốc độ 0.5x–2x; bảng Cài đặt (tốc độ, phụ đề, tự chuyển tập, tải về) | Chỉ có tốc độ | ➕ |
| Tự chuyển tập khi hết (bật/tắt được) | Luôn chuyển | ➕ |
| Phụ đề chữ trắng đậm viền đen, nằm ở 21% (reel) hoặc 6% (ngang) từ dưới lên | Nền đen mờ | ✏️ |
| Phần dưới phim ngang: TÊN IN HOA + thông tin; nút tròn lưu/chia sẻ; tab “Danh sách tập N / Giới thiệu” có gạch chân; hàng tập (ảnh 42%, thời lượng, khoá, mô tả, “Miễn phí”, 3 vạch nhảy ở tập đang phát) | Thiếu ảnh tập, vạch nhảy, chip thể loại ở Giới thiệu | ✏️ |
| Lớp khoá tập (🔒): mọi nhánh khách / đăng nhập / quảng cáo / credit / VIP, chữ giống web | Có | ✅ Chép lại đúng câu chữ Android |
| Giữ màn hình sáng khi xem, trả lại độ sáng cũ khi thoát | Không | ➕ |
| Lưu vị trí xem mỗi 10 giây và khi đổi tập/thoát | Có | ✅ |
| Phát bản đã tải khi mất mạng | Có | ✅ |

## 5. Hội viên, Nhận thưởng, Danh sách, Tôi (AccountScreens.kt → AccountViews.swift)

| Phần | Cũ | Mới |
|---|---|---|
| Hội viên: tiêu đề “Xem không giới hạn”, thẻ gói (TÊN GÓI in hoa, giá credit, “/tuần”, “≈ x đ · Tiết kiệm n%”, nút Chọn/Đã chọn), 5 dòng quyền lợi (dòng đầu vương miện đỏ), nút bạc “Đổi ◈ N credit” cố định dưới | Bố cục khác, mặc định chọn gói năm | ✏️ Mặc định chọn gói tuần như Android |
| Nhận thưởng: thẻ số dư nâu–tím có 3 đồng xu; điểm danh 7 ngày (ô ngày 7 tô đỏ, ô hôm nay viền vàng, ngày đã qua có ✓ xanh); nút Xl | Thẻ đỏ, ô ngày khác | ✏️ |
| Thẻ “Đổi credit lấy tập phim” | Thiếu | ➕ |
| “Cách nhận credit miễn phí”: Đăng ký / Xem quảng cáo (x/y) / Hội viên VIP | Thiếu dòng VIP, chữ khác | ✏️ |
| Danh sách: Lịch sử xem (nút 🗑 Xoá, ảnh, “Tập n · 1:23 / 4:56”, thanh tiến độ) → Đã tải về (ngay trong trang, có xoá) → Danh sách của tôi | Tải về nằm ở trang riêng | ✏️ Gộp vào như Android |
| Tôi: ảnh đại diện chữ cái (vàng nếu VIP), “ID: 000123 · email”, hàng 3 ô (Credit, Hội viên, Danh sách), thẻ “Tham gia Hội viên”, menu 9 dòng, dòng phiên bản | Thiếu ID, thẻ VIP khác, có thêm dòng “Bản quyền” | ✏️ |
| Hộp thoại Ngôn ngữ, Cài đặt (3 công tắc), Trợ giúp (4 câu hỏi + email), Tài khoản (đổi tên, đổi mật khẩu, xoá tài khoản thu gọn ▸) | Bảng iOS, câu hỏi khác | ✏️ |
| Lịch sử credit: thẻ số dư + nút “✦ Nhận credit miễn phí”, danh sách loại giao dịch, ngày | Khác | ✏️ |

## 6. Đăng nhập (LoginScreen.kt → LoginViews.swift)

| Phần | Cũ | Mới |
|---|---|---|
| Bảng đăng nhập trượt từ dưới lên, nền đỏ đậm chuyển đen, logo 84, nút trắng “Tiếp tục với email”, “Đăng ký miễn phí · tặng N credit”, chính sách | Bảng iOS, nút đỏ | ✏️ |
| Trang email: thẻ form, gợi ý mật khẩu, báo lỗi đỏ ngay dưới, “Lịch sử xem … sẽ được chuyển vào tài khoản” | Báo lỗi bằng toast | ✏️ |
| Đăng ký xong: “Chào mừng! Bạn được tặng N credit.” | “Xin chào …” | ✏️ |

## 7. Khác có chủ ý (⚠️)

1. **Nút quay lại ‹** ở trang phim, danh sách, xếp hạng, nhận thưởng, lịch sử credit, đăng nhập. iPhone không có nút Back cứng như Android; ngoài ra vẫn vuốt từ mép trái để quay lại được.
2. **Không có “Tiếp tục với Google”.** Đăng nhập Google trên iOS cần SDK Google và một Client ID iOS riêng. Bản Android cũng tự ẩn nút này khi không có Client ID.
3. **Không có hộp thoại cập nhật APK** (iOS không cài được APK). App cài qua 3uTools.
4. **VIP chỉ đổi bằng credit**, không bán gói bằng tiền trong app (máy chủ chặn `/api/orders` với app). Bản Android cũng vậy.
5. **Thông báo tập mới:** iOS dùng BackgroundTasks và thông báo trên máy. iOS tự quyết định giờ chạy nên không đều đặn như WorkManager.

## 8. Kết quả so ảnh chụp (19 màn hình)

| Màn hình | Kết quả | Đã sửa sau khi so ảnh |
|---|---|---|
| 01 Trang chủ | ✅ | Ảnh bìa tràn khung làm mất nhãn số tập; số hạng “1” bị cắt đáy |
| 02 Hội viên | ✅ | Dòng “Tiết kiệm …%”, nút “Đổi ◈ … credit”, hạn VIP, “x2 credit” hiện sai chữ |
| 03 Danh sách · 04 Tôi · 05 Nhận thưởng | ✅ | — |
| 06 Trang phim | ✅ | Ký tự ▶ hiện thành emoji |
| 08 Xếp hạng · 09 Mới lên sóng | ✅ | Số hạng chưa nghiêng như Android (font không có bản nghiêng, nay nghiêng giả giống Android) |
| 10 Phim ngang · 11 Phim ngắn · 12 Tìm kiếm | ✅ | Nhãn “3 tập” bị đẩy lên do ảnh bìa tràn |
| 13 Đăng nhập · 14 Đăng ký · 15 Bảng đăng nhập | ✅ | — |
| 16 Cài đặt · 17 Trợ giúp · 18 Ngôn ngữ | ✅ | — |
| 19 Player tập miễn phí | ✅ khung | Tập 29 là video YouTube; máy CI bị YouTube chặn nên không có hình (không phải lỗi app) |
| 20 Player tập khoá | ✅ | Nội dung bị tràn ngang, cắt chữ bên phải; nay căn giữa như Android |

### Màn hình đã đăng nhập (tài khoản giả trên máy)

Không tạo tài khoản trên máy chủ thật. Khi chụp ảnh tự động, cả hai app được nạp một tài khoản giả "Demo" (150 credit, VIP hoặc không VIP), chỉ nằm trong máy:
- iOS: tham số `-user vip|free`, chỉ có tác dụng khi kèm `-shot`.
- Android: `AppState.mockUser`, chỉ dùng trong test ParityShots.

Dữ liệu lấy từ máy chủ (số dư ở Nhận thưởng, Lịch sử credit) vẫn là của khách, nên hai app cùng hiện số dư 0 và “Bạn cần đăng nhập”. Phần đó giống nhau ở cả hai bản.

| Màn hình | Kết quả | Đã sửa |
|---|---|---|
| 31 Hội viên (đang là VIP) | ✅ “Đang là hội viên · hết hạn 01/01/2027” | — |
| 37 Hội viên (đã đăng nhập, chưa VIP) | ✅ | — |
| 32 Tôi (VIP) | ✅ avatar vàng, nhãn VIP, ID, email, menu Lịch sử credit / Tài khoản / Đăng xuất | — |
| 33 Tôi (chưa VIP) | ✅ có banner Tham gia Hội viên | — |
| 34 Nhận thưởng (đã đăng nhập) | ✅ có “Lịch sử credit ›” | — |
| 35 Hộp thoại Tài khoản | ✅ | Hộp thoại cao cố định 560, thừa khoảng trống; nay cao vừa nội dung |
| 36 Lịch sử credit | ✅ | Nút “✦ Nhận credit miễn phí” bị xuống 2 dòng |

## 9. Chưa kiểm được

- **Thao tác thật khi đã đăng nhập** (mua VIP, đổi mật khẩu, xoá tài khoản, lịch sử credit có giao dịch): giao diện đã so bằng tài khoản giả ở trên. Phần gọi máy chủ chỉ so qua code, vì không tạo tài khoản trên máy chủ thật.
- **Phim ngang:** máy chủ hiện chưa có phim ngang nào, nên ảnh “series ngang” và “player ngang” không chụp được. Code đã chép theo Android.
