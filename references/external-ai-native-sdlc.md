# Đối chiếu: "The AI-Native SDLC" (Eldan, eldan.ai/writing/ai-native-sdlc, 11/12/2026)

Đọc bản đầy đủ (PDF) ngày 2026-12-16. Bài tổng hợp báo cáo từ Anthropic, OpenAI, SpaceXSI, Uber, Robinhood, AWS AI-DLC, Addy Osmani và LinearB. Luận điểm: AI làm việc viết code nhanh và rẻ, còn lập kế hoạch, kiểm chứng, review PR, bảo mật và deploy vẫn chạy theo tốc độ người. Số liệu ngành: PR mở nhiều hơn 23–35 %, diff lớn hơn 2,5–4 lần, PR do AI viết chờ review lâu hơn 5,3 lần (17,6 h so với 3,4 h), code sinh nhiều hơn khoảng 8 lần nhưng ship chỉ nhanh hơn khoảng 30 %.

## Nội dung chính (nguyên ý)

- **AI slop**: test xanh vẫn có thể là rác (một nhánh nhanh gấp 2, nhỏ gấp 3, test xanh vẫn bị bỏ vì kiến trúc không bảo trì được); hack cũ trong repo bị nhân vào 100 PR; comment biện minh kiểu "keep for backwards compatibility"; `CLAUDE.md` nhồi cảnh báo IN HOA làm model mới kém đi.
- **Sáu quy tắc**: (1) đảo kim tự tháp prompt: code tất định, type chặt, AST lint ở đáy, kiểm chứng tự động ở giữa, văn xuôi dưới 1 trang ở đỉnh; (2) sửa agent lần thứ hai cùng lỗi thì viết lint rule có thông báo nguyên nhân; (3) khóa test oracle: commit test tái hiện lỗi trước, chặn sửa test bằng hook `PreToolUse` trả `exit 2`; (4) khoảng 70 % token cho kiểm chứng, 2–3 lượt xem ảnh UI; (5) viết lại rẻ, agent dọn rác chạy nền mở PR vệ sinh nhỏ; (6) scorecard tự động theo giờ: memory, startup, bundle size, tỉ lệ test pass, tỉ lệ revert.
- **Phễu PR 5 lớp**: (1) hook local và proof artifact (log test, ảnh, video ngắn) trước khi mở PR; (2) PR nguyên tử khoảng 200–400 dòng, một người chịu trách nhiệm; (3) CI đồng nhất, lỗi tự trả về agent sửa trước khi gọi người; (4) review phiên mới theo `REVIEW.md` commit trong repo (bug, bảo mật, compliance; tối đa 5 nit), kèm agent kiểm chứng lại finding và agent bắt xung đột merge; (5) cổng người theo tầng: tầng 0 (đảo được: docs, copy, refactor có giới hạn) 0 người, tự merge khi CI và AI review xanh; tầng 1 một người xem `spec.md`, proof và cờ nghiêm trọng cao; tầng 2 (cửa một chiều: auth, billing, migration, secret, deploy prod) từ 2 senior trở lên cộng cổng release cứng. Người mệt chỉ bắt khoảng 14 % lệnh nguy hiểm khi bấm Approve.
- **Vòng 6 giai đoạn commit artifact vào Git**: Plan → `intent.md`; Design → `spec.md`; Build → `plan.md` + sandbox cô lập; Test → CI evals + oracle bất khả xâm phạm; Deploy → `REVIEW.md` + cổng release theo tầng rủi ro; Maintain → vòng telemetry khép kín (1σ ghi log, 2σ chẩn đoán, 3σ đề xuất PR sửa hoặc rollback). Bài chỉ nêu tên artifact, không mô tả nội dung từng file; nội dung template ở kit là thiết kế của quy trình này.
- **AWS AI-DLC**: AI khởi tạo kế hoạch, hỏi làm rõ, chỉ hiện thực sau khi người xác nhận; ba pha Inception, Construction, Operations; sprint nhiều tuần thành "Bolt" tính bằng giờ/ngày.
- **Addy Osmani**: "Divide by 30" (roadmap 3 tháng, hỏi cần gì để ship trong 3 ngày; tách ràng buộc thật như bảo mật/compliance khỏi nghi thức giả định; dựng kiểm chứng trước); build nhanh hơn họp thì bỏ họp; kill date mặc định (đặt metric thành công và ngày hết hạn từ đầu); `IMPOSSIBLE.md`; ba tín hiệu: tỉ lệ revert, thời gian từ bằng chứng đến quyết định, % thử nghiệm trượt ngưỡng bị dừng đúng hạn.
- **Kế hoạch 4 bước**: cắt `CLAUDE.md` dưới 1 trang và biến 5 góp ý PR lặp nhiều nhất thành lint; khóa oracle và đòi proof hình ảnh/runtime; chạy dài trong sandbox, chặn `.env`, secret, thao tác prod; review theo `REVIEW.md` phiên mới, CI auto-fix, cổng merge tầng 0/1/2.

## Ánh xạ sang quy trình này

| Bài viết | Quy trình này | Trạng thái |
|---|---|---|
| Plan → `intent.md` | `docs/intent/<Mx>.md`: metric thành công, kill date, ràng buộc thật/giả định, kiểm chứng trước; preflight đòi `Intent:` trong order | Có (12-16) |
| Design → `spec.md` | `docs/design/<Mx>.md` + ADR + `ui-map.md` cho milestone; order = spec từng task; bằng chứng UI theo màn × trạng thái × độ rộng | Có (12-16) |
| Build → `plan.md` + sandbox | `docs/orders/<task>.plan.md`, preflight chặn nếu code commit trước plan; worktree + `guard.sh` | Có (12-16) |
| Test → CI evals + oracle | run-proof + proof-check + `oracle.sh` + hook exit 2 | Có |
| Deploy → `REVIEW.md` + cổng release theo tầng | `REVIEW.md` gốc repo, reviewer nhận bản của base; `release.sh` chặn P0/P1/AC missing, tầng 2 đòi release note (rollback, full regression, telemetry watch, owner duyệt) | Có (12-16) |
| Maintain → 1σ/2σ/3σ | `docs/runbooks/telemetry.md` + `telemetry.sh` phân mức từ CSV | Khung; mới thử trên dữ liệu giả |
| Đảo kim tự tháp prompt, lỗi lặp → lint | Nguyên tắc 14; scorecard liệt kê nhóm lỗi hay gặp | Có |
| ~70 % token cho kiểm chứng, 2–3 lượt ảnh UI | Proof script, 2 reviewer tầng 2, ảnh trước/sau trong PR | Có (một lượt ảnh) |
| Viết lại rẻ | Quy tắc "viết lại rẻ hơn vá" | Có |
| Scorecard tự động | `scorecard.sh`: vòng, pass vòng 1, revert, bằng chứng → quyết định, kill date | Có; theo milestone, không theo giờ |
| Phễu lớp 1–2: hook local, PR 200–400 dòng | preflight; `MAX_DIFF_LINES` = 400 (không tính test, order, intent, plan) | Có |
| Lớp 3: CI auto-fix | Proof đỏ trả builder, không tính vòng review | Có (thủ công qua điều phối) |
| Lớp 4: phiên mới theo `REVIEW.md`, ≤ 5 nit, agent kiểm chứng finding | review.sh + `REVIEW.md` + reviewer khác hãng + gate | Có; chưa có agent kiểm chứng finding riêng |
| Lớp 5: tầng 0/1/2 | `risk_kind`: tier0 / normal / risk | Có |
| Sandbox, chặn `.env`/secret/prod | `guard.sh` | Có |
| `IMPOSSIBLE.md` | `docs/IMPOSSIBLE.md` | Có |
| Tín hiệu: revert, bằng chứng → quyết định, dừng đúng hạn | scorecard | Có (12-16) |

## Khác biệt có chủ đích

- **Tầng 0** có một lượt review nội dung. Riêng cập nhật một dòng STATUS sau merge có thể dùng script đối chiếu PR và test bảng khi dự án đã cấu hình. Đường dẫn rủi ro luôn lên tầng 2.
- **Hai reviewer khác hãng thay cho "2+ senior"**: owner là người duy nhất, nên độc lập về model thay cho số người; owner vẫn duyệt merge và release tầng 2.
- **Order thay cho `spec.md`**: đã có kiểm tra máy trên order (AC tests, Files); đổi tên không thêm giá trị.
- **Trần vòng và quy tắc không hội tụ** không có trong bài; đến từ kinh nghiệm thật (một task 12 vòng).
- **Proof chỉ chạy test liên quan** trong dev, full chỉ ở cổng cuối, bù bằng regression list trong order; release tầng 2 đòi log full regression.

## Còn mở

- Agent kiểm chứng finding (verifier) trước khi tính P0/P1, và agent bắt xung đột merge.
- Agent dọn rác chạy nền mở PR vệ sinh nhỏ theo lịch.
- Scorecard theo giờ cho chỉ số runtime (memory, startup, bundle) khi có hệ thống thật.
- Nối `telemetry.sh` với nguồn metric production; thử runbook trên một sự cố giả.
- "Divide by 30": lập kế hoạch milestone theo ngày khi builder ổn định.
