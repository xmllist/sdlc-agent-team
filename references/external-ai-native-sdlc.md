# Đối chiếu: "AI-native SDLC" (eldan.ai/writing/ai-native-sdlc)

Đọc ngày 2026-12-16. Bài tổng hợp ba khung (AWS AI-DLC, vòng 6 giai đoạn có artifact commit vào Git, và "ambition reset" của Addy Osmani) cùng số liệu ngành. Luận điểm chính: tốc độ sinh code tăng rất nhanh, nhưng lập kế hoạch, kiểm chứng, review, bảo mật và deploy vẫn chạy theo tốc độ người, nên khoảng 8 lần code chỉ ra sản phẩm nhanh hơn khoảng 30 %. Muốn đi nhanh thì phải đầu tư vào kiểm chứng tất định, không vào văn xuôi.

## Ánh xạ sang quy trình này

| Bài viết | Quy trình này | Trạng thái |
|---|---|---|
| Artifact theo giai đoạn: `intent.md` → `spec.md` → `plan.md` → `REVIEW.md` | PLAN (AC, bất biến, D-xx) → order (`## AC`, `## Invariants`, `## Files`, `## AC tests`) → hồ sơ `docs/review/*.json` | Có; order gộp spec + plan cho từng task |
| Đảo kim tự tháp prompt: code tất định / type / lint ở đáy, kiểm chứng tự động ở giữa, văn xuôi < 1 trang ở đỉnh | `CLAUDE.md` < 1 trang; Known traps lặp lại thành lint/check | Mới thêm (nguyên tắc 14, scorecard) |
| Biến góp ý PR lặp lại thành lint rule có thông báo nguyên nhân | Scorecard liệt kê nhóm lỗi hay gặp → order tooling tạo rule | Mới thêm |
| Khóa test oracle: commit test đỏ trước, chặn agent sửa test bằng `PreToolUse` exit 2 | `oracle.sh lock` + `guard.sh` + proof-check `oracle-changed` | Mới thêm (nguyên tắc 13) |
| ~70 % token cho kiểm chứng | Proof script + 2 reviewer cho tầng 2; bằng chứng ảnh cho UI | Có |
| Viết lại rẻ, dọn rác | Quy tắc "viết lại rẻ hơn vá" khi nhánh rối | Mới thêm |
| Scorecard tự động, không cảm tính | `scorecard.sh` | Mới thêm |
| Phễu review lớp 1: hook local + proof artifact | preflight + run-proof + proof-check | Có |
| Lớp 2: PR nguyên tử ~200–400 dòng, một người chịu trách nhiệm | `MAX_DIFF_LINES` = 400 trong preflight; owner/điều phối là người chịu trách nhiệm | Mới thêm trần kích thước |
| Lớp 3: CI đồng nhất, lỗi tự trả về agent sửa trước khi người xem | Proof đỏ trả builder, không tính vòng review | Có, ghi rõ hơn |
| Lớp 4: review phiên mới theo `REVIEW.md` commit trong repo; tối đa 5 nit; agent kiểm chứng lại | `review-prompt.md` (tối đa 5 nit) + reviewer khác hãng + gate script | Có |
| Lớp 5: tầng rủi ro 0/1/2 (0 người cho thay đổi đảo được; 2+ người cho auth, billing, migration, secret, deploy prod) | `tier0 / normal / risk` trong `risk_kind` | Mới thêm tầng 0 |
| Sandbox, chặn `.env`/secret/prod ops | `guard.sh` (`SECRET_PATH_RE`, `DENY_CMD_RE`) | Mới thêm |
| `IMPOSSIBLE.md`: lỗi agent, thử lại mỗi model mới | `docs/IMPOSSIBLE.md` | Mới thêm |
| Vòng telemetry sau deploy (1σ ghi log, 2σ chẩn đoán, 3σ đề xuất fix) | Chưa có; dự án mẫu chưa lên production | Chưa áp |
| Tín hiệu: tỉ lệ revert, thời gian từ bằng chứng đến quyết định | Scorecard có revert; thời gian quyết định chưa đo | Một phần |
| Mệt mỏi duyệt: người chỉ bắt khoảng 14 % lệnh nguy hiểm khi mệt | Owner chỉ duyệt tầng 2, gom 2–3 PR; hook chặn tất định thay cho duyệt tay | Có |

## Khác biệt có chủ đích

- **Tầng 0 vẫn có một model review.** Bài cho phép tự merge khi CI và AI review xanh; ở đây giữ đúng như vậy, nhưng tầng 0 không bao giờ áp khi diff chạm đường dẫn rủi ro.
- **Hai reviewer khác hãng cho tầng 2** thay vì "2+ senior reviewer": owner là người duy nhất, nên độc lập về model thay cho số người.
- **Trần vòng và quy tắc không hội tụ** không có trong bài; đến từ kinh nghiệm thật (một task 12 vòng).
- **Proof chỉ chạy test liên quan** trong dev, full chỉ ở cổng cuối: đánh đổi tốc độ lấy rủi ro hồi quy, bù bằng regression list trong order.

## Ý nên cân nhắc tiếp

- Đo "thời gian từ bằng chứng đến quyết định" (từ lúc pipeline pass đến lúc merge) trong scorecard.
- Vòng telemetry sau deploy khi dự án lên production.
- "Divide by 30": thử lập kế hoạch milestone theo ngày thay vì tuần khi builder ổn định.
