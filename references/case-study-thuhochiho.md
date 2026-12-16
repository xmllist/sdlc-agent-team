# Case study: ThuHoChiHo (19/11–02/12/2026)

Hệ thống thu hộ/chi hộ VND cho ví điện tử, chạy trên NestJS, PostgreSQL 18 và React; có ledger hash-chain, ký HSM qua sidecar Java, maker-checker 3 lớp. Repo: `~/Documents/prjs/MBP-Prjs/ThuHoChiHo`. File vận hành: `docs/OPERATIONS.md`. Script: `.review/`. Tính đến 02/12: 141 PR đã merge (#1–#142), 80 dòng nợ kỹ thuật (TD-01..TD-80).

## Dòng thời gian

| Ngày | Việc chính | PR merge |
|---|---|---|
| 19/11 | Từ spec ra PLAN v2: 46 tuần, 21 vector STRIDE, 35 security AC. Dựng `.review/` (prompt, schema, codex-work, fable-review, review-gate). Scaffold M0-T1, nhập kernel M0-T2 | 3 |
| 20/11 | Mô hình Opus điều phối. i18n, mock bank, supply-chain gate, WebAuthn, sidecar ký. Thiết kế 35 màn hình rồi đưa lên Figma (485 frame) | 9 |
| 21/11 | Ledger hash-chain, Tier 1 lock, state machine chi, 4-eyes routing (1.653 test). Áp dụng 4 cách tăng tốc | 11 |
| 22/11 | Onboarding/whitelist, VA, sao kê, SFTP/PGP, AML. Bắt đầu cho Fable quyết thay owner | 16 |
| 23/11 | Routing/lịch, Tier 2, break sao kê. Dựng demo khách hàng bằng 3 builder song song | 19 |
| 24/11 | M3-T3 file lô, M0-T15. CI hosted bị chặn vì hết billing nên chuyển sang CI local | 3 |
| 25/11 | Demo khách hàng; bản i18n EN; video luồng demo | — |
| 26/11 | Ghim model reviewer, chuyển 9router sang local, bật lại Fable, viết OPERATIONS.md và skill này | 13 |
| 27/11 | Màn hình Admin theo lát UI (A02 tách 4 stage, A03, A07, A17, A23, A24). Bỏ chấm điểm giao diện; dựng đúng frame Figma. Owner miễn AC chỉ theo từng mệnh đề | 22 |
| 28/11 | A04, A06, A08 (stage A/B), A12. Fable ghim alias `cc-fable`. **Trần cứng 3 vòng review** | 7 |
| 29/11 | Lưu mã từ chối deferral routing; A05 đọc tiền vào chưa khớp | 2 |
| 30/11 | **Proof chỉ chạy test liên quan, cấm tự fallback full** (M0-T16). Hoãn test mạng/HTTPS giai đoạn dev. CI local self-hosted (#67) | 8 |
| 01/12 | Simulator ngân hàng, vá recon/liquidity, demo e2e đầy đủ, hướng dẫn người dùng. `## Migration regressions` (M0-T18) | 11 |
| 02/12 | Bootstrap regressions (M0-T23), id có hậu tố (M0-T25/T26), **lát `Mx-Sn` + gate 2 tầng** (M0-T27), owner miễn test qua support-review (M0-T31), status board (M0-T28). Owner dừng M3-T33 kill-switch và đóng gói thành TD-80 | 17 |

## Số vòng review (nhiều nhất)

Trước trần 3 vòng: M2-T4 SFTP/PGP: 17 vòng · M2-T3 sao kê: 14 · M1-T3 state machine: 11 · M2-T7, M2-T15, M1-T5, M0-T13: 10 · M3-T1: 9. Task tiền khó gần như không bao giờ xong trong 2 vòng.

Owner chốt trần cứng 3 vòng ngày 28/11 vì các vòng đuôi chủ yếu ra P2 lặp lại. Sau đó: P2 còn lại chuyển thành TD (ví dụ TD-76, TD-77, TD-79), còn P0/P1 thì dừng và owner quyết. M3-T33 kill-switch ra P0 + 3 P1 ở vòng 2, đều do chính sách chưa rõ (áp cho chiều nào, bank nào, mấy người bật, từ chối hay giữ lệnh). Owner nói "nếu vậy sẽ mãi không ra" và cho đóng gói. Khi review xoay quanh một chính sách chưa ai chốt, hỏi owner sớm, đừng sửa thêm vòng.

## Lỗi nghiêm trọng mà review bắt được (đều trước merge)

- SQL injection trong đường post-receipt (M2-T3, do CI review bắt).
- Temp table che bảng thật, mở ra khả năng chi đúp (M1-T4, P0).
- Chữ ký file lô không gắn với byte trong DB (M3-T3, P0). Cách sửa: so khớp từng byte, từ chối dòng thừa.
- Tên chỉ có khoảng trắng lọt qua kiểm tra; chữ ký gắn sai đối tượng (M2-T1, P0).
- Lách kiểm tra bằng Unicode UTF-16/32 (M2-T4, 9 biến thể).
- Lock giữa các tenant, đọc trước khi giữ ngân sách, race trên khóa tài khoản.
- UUID khác hoa/thường giữa payload và `uuid::text`.
- Gate kill-switch chỉ khớp `status='active'`, bỏ sót trạng thái khác (M3-T33, P0, chưa merge).
- So sánh waiver bằng `JSON.stringify` phụ thuộc thứ tự thuộc tính (M0-T31, P1). Cách sửa: so từng trường, đúng 3 khóa.

## Bài học vận hành

1. **Hộp thoại hỏi chặn cả đội.** AskUserQuestion lúc 09:00 ngày 22/11 khiến 3 builder xong từ 09:14 phải ngồi chờ tới 12:47.
2. **Dọn dẹp sau merge phải nối bằng `&&` và kiểm `MERGED`.** Merge bị từ chối trong khi cleanup vẫn chạy, nên PR #22 bị đóng.
3. **Đường dẫn tương đối khiến builder lặp quanh EnterWorktree** hơn 360 lần gọi. Luôn giao đường dẫn tuyệt đối.
4. **Flake hạ tầng khi máy quá tải** (load 35–110 trên 12 nhân). Verify thường hỏng 7/9 lần; với `VITEST_MAX_WORKERS=4` thì pass 3/3. Pipeline từng task dùng 1 worker.
5. **`tail -c` cắt giữa ký tự UTF-8** làm `codex exec` từ chối prompt. Đã sửa bằng `iconv -c`.
6. **Diff vượt 1M ký tự** (gallery thiết kế) làm Codex từ chối. Loại bằng chứng sinh tự động khỏi diff.
7. **Ngày ghi cứng trong test** làm test hỏng khi qua ngày. Dùng đồng hồ của DB và ngày nghiệp vụ theo múi giờ.
8. **Hết billing GitHub** khiến mọi `checks` đỏ. Không chạy lại liên tục; chuyển sang runner self-hosted và ghi rõ điểm lệch.
9. **Model reviewer không ghim** thì đổi config chung là reviewer đổi theo mà không ai biết. Đã ghim ngày 26/11.
10. **Proof dạng văn xuôi trong order cũ** không tự động chạy được. Từ 30/11 order dùng `## AC tests` và các mục regression để selector chọn test.
11. **Chỉ một reviewer cho task tiền trong 6 ngày** (chế độ codex-only). Fable chỉ review 1 task. Đã bật lại ngày 26/11.
12. **Khoảng 30 lượt Opus cho việc cơ học** ở M3-T8. Gộp thành `pipeline.sh`, mục tiêu ~5 lượt mỗi task.
13. **Full proof ở mỗi PR quá chậm và hay flake.** Từ 30/11 chỉ chạy test liên quan; không xác định được phạm vi thì chặn, không fallback. Full chỉ chạy cuối dự án.
14. **Selector proof có bẫy tên file.** `kill-switch.config.ts` bị coi là không an toàn nên phải đổi tên. Log `.log` dưới `docs/` fail-closed. Bằng chứng để ở `/tmp` thì reviewer không thấy.
15. **Hồ sơ review fail đã commit làm vòng sau mất phạm vi.** Chỉ commit hồ sơ sau lần pass cuối.
16. **Push main khi pipeline đang chạy** làm checkout điều phối lệch base, pipeline hỏng. Waiver untracked cũng vậy: commit waiver lên main trước, rồi detach checkout tại main mới.
17. **Ref main local cũ làm reviewer ra P1 ảo.** Luôn review so với `origin/main` đã fetch.
18. **Hai nhánh merge song song dùng trùng số TD** (TD-76) nên mất một dòng; phải khôi phục thành TD-79. Kiểm số TD trên main mới nhất trước khi đặt.
19. **Phản bác P1 bằng ADR không thuyết phục được reviewer** đang trích nguyên văn AC. Khi P1 thật ra là câu hỏi chính sách, đưa owner quyết.
20. **Task sửa chính selector proof không gộp lát được**, vì selector fail-closed khi diff chứa nguồn của chính nó (M0-T16/M0-T18). Những task này đi riêng.

21. **Không hội tụ ở M8-T2** (R5–R12): mỗi vòng lộ một edge case mới trong cùng vùng carry/clearing (lô Float, phân loại phí, tuổi clearing, đảo clearing, ID thấy lần đầu, vắng mặt rồi xuất hiện lại…). Vá từng ca tốn khoảng 7 vòng pipeline. R12 chốt một quy tắc thống nhất ("ID vắng mặt trong snapshot đầy đủ của ngày thì đóng; xuất hiện lại bị từ chối") và pass. Bài học: sau 2 vòng có P0/P1 mới cùng vùng, viết bất biến trước.
22. **Reviewer chép sai hash** (blob 39 thay vì 40 ký tự) hai vòng liền ở M8-T1, gate chặn source acceptance. Sửa bằng cách ràng path/mode/blob thành hằng trong schema; model không bao giờ chép hash.
23. **Fable chặn chỉ với mã lý do** (M8-T2 R5–R6), điều phối phải đoán. Thêm sidecar chi tiết có giới hạn (5 KB/finding, 16 KB/file, không commit).
24. **`PROOF_BASE` hoạt động** khi checkout điều phối sạch đặt đúng tại SHA base (M8-T1 R6, M8-T2 R7–R12); để mặc định `origin/main` thì file tooling cục bộ lọt vào phạm vi và proof bị chặn. Ghi chú cũ "PROOF_BASE trick dead" là sai.
25. **Task hiệu năng không có điểm dừng** (M8-T4-B): 3.314 → 2.856 → … → 309/377 ms, chưa lần nào dưới 250 ms; dao động do tải máy (342 rồi 698 ms cùng code) lớn hơn mức cải thiện. Profile đã chỉ ra 5.000/5.011 lệnh gọi nằm trong state machine ngoài phạm vi. Bài học: máy yên, median N ≥ 7, ngân sách theo pha, dừng khi 2 vòng không giảm ≥ 10 % hoặc phần còn lại ngoài `## Files`.
26. **Quy tắc trên giấy khác thực tế**: trần "cứng" 3 vòng nhưng T2 tới R12, T1 R6, T4-A R4 nhờ owner gia hạn từng vòng; OPERATIONS ghi builder Sonnet trong khi thực tế là Opus từ 28/11; số worker 1 và 4 mâu thuẫn. Bài học: sửa tài liệu theo thực tế, ghi gia hạn vào order.
27. **Commitlint từ chối scope có hậu tố** (`M8-T4-A`), làm T4-A và T4-B chung scope. Quyết một quy ước ngay từ đầu.
28. **Output cũ cùng HEAD làm pipeline fail** ("existing output"); phải dời tay. Pipeline nên tự lưu trữ, không xóa im lặng.
29. **Tin nhắn gửi nhầm worker** khiến worker hỏi lại có đổi task không. Mọi brief mở đầu `Task | Worktree | Dispatch`.
30. **Gate CI một task làm đỏ PR wave** (#146, #151, #152) cộng quota artifact hết; owner merge ngoại lệ, PR ghi rõ.

## Lời owner định hình quy trình (nguyên văn)

- "dev bằng sonnet và khó review code bằng opus. Khi hết 70% sẽ chuyển sang codex code và verify" (19/11)
- "Bạn dùng opus điều phối nhé tôi chỉ duyệt những vấn đề quan trọng và UI nếu có" (20/11)
- "các phần quan trọng giao cho claude code" (20/11)
- "nếu có gì cần quyết định, dùng fable quyết, nếu fable vẫn còn khúc mắc mới đến tôi quyết" (22/11)
- "sao hold lại thế… chậm hơn tôi suy nghĩ" (22/11)
- Chạy CI local, không có ngân sách cho billing GitHub Actions (24/11)
- "Giữ reviewer dùng fable cho task tiền" (26/11)
- Trần cứng 3 vòng review mỗi task; P2 sau đó chuyển TECH-DEBT (28/11)
- Chỉ chạy test liên quan ở mỗi PR; full regression/e2e chỉ chạy cuối dự án, trước production (30/11 14:58)
- "Phần test network đề nghị bỏ qua trong giai đoạn dev nha." (30/11)
- Task thường đi theo lát 3–5, task tiền giữ gate từng task (02/12)
- "nếu vậy sẽ mãi không ra. đóng gói task này lại và ghi nhận thành tech debt" (02/12, M3-T33)
- Duyệt từng vòng gia hạn: "Duyệt T2 vòng 11 rồi chạy tiếp nhé", "Duyệt T2 vòng 12 rồi chạy tiếp nhé" (16/12)
- T4-B: "ghi vào ghi chú" — không nới 250 ms, không scale khi chưa đạt (15–16/12)
- "Làm bước 1 và 2 rồi push mở PR wave nhé" → PR #152, rồi "Merge đi" (16/12)

## Số liệu M7–M8 (14–16/12)

- M7: một PR wave #151, 349/349 test liên quan; 5 phán quyết Fable cho T3; D-49 giữ fail-closed.
- M8: PR wave #152 gồm T1 (6 vòng), T2 (12 vòng), T3 (1 vòng), T4-A (4 vòng), 182/182 test liên quan; 9 dòng TD (TD-172–180); T4, T4-B, T5 giữ nhánh mở.

