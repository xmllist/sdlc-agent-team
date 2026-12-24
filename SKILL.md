---
name: sdlc-agent-team
description: Quy trình SDLC cho một đội agent AI làm phần mềm có rủi ro cao (tiền, bảo mật, dữ liệu) dưới một owner con người — điều phối (Opus) giao builder viết, hai reviewer khác hãng chấm độc lập bằng JSON verdict, proof bằng script không có model, owner chỉ duyệt merge rủi ro/UI/việc không đảo được. Không gắn với stack hay dự án nào; kèm kit khởi tạo (`kit/bootstrap.sh`) cho repo mới. Dùng khi người dùng muốn dựng hoặc chạy quy trình phát triển nhiều agent, viết order cho builder, thiết lập review độc lập, chạy proof, chạy song song nhiều task bằng worktree, gom duyệt merge, chạy wave, chỉnh workflow agent, hoặc hỏi "giờ làm gì tiếp", "task tiếp theo", "chạy pipeline", "review task", "dựng quy trình dev cho dự án mới". Dùng cả khi người dùng nói sdlc, dev loop, maker-checker cho code, codex review, fable review, proof log, wave PR.
---

# SDLC cho đội agent

Quy trình trừu tượng, không gắn stack. Rút ra từ ThuHoChiHo (hệ thu/chi hộ VND, 19/11–16/12/2026: hơn 150 PR, 8 milestone, hơn 300 vòng review) — xem `references/case-study-thuhochiho.md`. Template ở `references/templates.md`. Kit khởi tạo ở `kit/` (xem `kit/README.md`).

**Thứ tự ưu tiên khi mâu thuẫn:** lời owner trong phiên > `docs/OPERATIONS.md` của dự án > memory dự án > skill này.

## Nguyên tắc bất biến

1. **Người dựng không tự chấm bài mình.** Review chạy ở phiên riêng, read-only, trả JSON theo schema để máy kiểm được.
2. **Proof không có model.** Điều phối tự chạy lệnh shell trên một HEAD đã commit, cố định; log đưa reviewer. Không dùng log builder đưa, không để model tóm tắt proof.
3. **Test viết từ AC trước code.** Mỗi AC có test đỏ rồi mới xanh.
4. **Ghim model người chấm.** Model, effort, endpoint truyền trên dòng lệnh và ghi vào từng hồ sơ review. Codex reviewer chạy với một `CODEX_HOME` riêng (`REVIEW_CODEX_HOME`) chỉ có provider: MCP/plugin của máy từng làm reviewer gọi công cụ không hỗ trợ và trả verdict rỗng. Verdict không có `ac_coverage` thì không tính là một vòng.
5. **Hai reviewer khác hãng cho việc rủi ro cao** (tiền, ký số, phân quyền, migration). Một model chạy hai lần không phải hai reviewer.
6. **Không để model chép giá trị máy kiểm.** Hash, blob, SHA, ID cần khớp tuyệt đối thì ràng bằng hằng trong schema hoặc script tự điền; model chép tay sẽ sai một ký tự và tốn cả vòng.
7. **Owner chỉ chặn ở chỗ thật sự cần người:** merge rủi ro cao, UI, việc không đảo được hoặc gửi ra ngoài, quyết định kinh doanh/pháp lý. Còn lại điều phối hoặc agent quyết định được ủy quyền (Fable) tự làm.
8. **Không bao giờ chặn cả đội để chờ một câu hỏi.** Hỏi bằng tin nhắn thường; việc khác vẫn chạy.
9. **Chỉ dùng dữ liệu giả.** Diff và ảnh đều gửi lên nhà cung cấp model.
10. **Trần mặc định 3 vòng review mỗi task;** quá trần thì mỗi vòng cần owner gia hạn, và từ vòng 5 phải áp quy tắc không hội tụ trước.
11. **Proof chỉ chạy test liên quan.** Không tự chuyển sang full; full regression/e2e chạy một lần ở cổng cuối dự án.
12. **Reviewer chặn phải để lại lý do đọc được.** Verdict fail luôn kèm chi tiết có giới hạn (sidecar) để điều phối chẩn đoán, không đoán từ mã lỗi.
13. **Test oracle bất khả xâm phạm.** Test đỏ từ AC commit trước, khóa bằng `oracle.sh lock`; hook `PreToolUse` trả exit 2 khi builder sửa file đó, proof-check chặn `oracle-changed`. Test sai thì builder dừng và báo; chỉ owner mở khóa.
14. **Kiểm tra tất định hơn văn xuôi.** Lỗi review lặp ≥ 3 lần (xem scorecard) thành lint rule/check có thông báo nguyên nhân, không thành thêm một dòng cảnh báo trong `CLAUDE.md`. `CLAUDE.md`/`AGENTS.md` giữ dưới 1 trang.
15. **Số liệu, không cảm tính.** `scorecard.sh`: số vòng, tỉ lệ pass vòng 1, task vượt trần, revert, thời gian từ bằng chứng đến quyết định, intent quá kill date, nhóm lỗi hay gặp.
16. **Mỗi giai đoạn để lại artifact commit vào Git**, không nằm trong chat: intent → order (spec) → plan → hồ sơ review → release note → incident note. Script kiểm artifact có mặt và đúng thứ tự.

## Vai trò

Điều phối đọc model đã chọn bằng `.review/model.sh <step>` trên checkout gốc và truyền model đó
khi giao việc cho agent ở các bước `plan`, `design`, `test-author`, `build`, `fix`, `release`, `maintain`.
Pipeline tự chọn model cho `docs-review`, `code-review`, `risk-review`, `second-review` và `ui-review`.
Xem bảng cấu hình và ví dụ GLM trong [kit/README.md](kit/README.md#choose-models-by-step).
Proof, xác minh STATUS và gate dùng script. Mỗi reviewer rủi ro phải dùng một hãng khác nhau.

| Vai trò | Mặc định | Ghi chú |
|---|---|---|
| Owner | Người | Duyệt merge rủi ro cao, UI, việc không đảo được, quyết định kinh doanh |
| Điều phối | Opus, phiên chính | Chọn task, viết order, chạy pipeline, gate, PR, merge task thường |
| Builder | Model Claude mạnh nhất đang khả dụng (worker riêng); Codex worker cho task thường khi token Claude cạn | Mỗi task một worktree và một nhánh. Không cố định một model: gateway có thể sập |
| Reviewer 1 | Codex CLI, model/effort ghim | `codex exec -s read-only --ephemeral --output-schema` |
| Reviewer 2 | Fable (hoặc Opus) qua `claude -p --restricted --tools Read,Grep,Glob` | Chỉ cho task rủi ro cao |
| Người quyết kỹ thuật | Fable agent | Kiến trúc, edge case, bất biến, miễn AC; ghi "Rn (Fable, ngày)" |

## Vòng một task

```
intent milestone (owner: metric thành công, kill date) → chọn task (PLAN) → task thường gom lát 3–5 | task rủi ro đi riêng
→ order (AC nguyên văn, Invariants, Files, AC tests, Known traps, regressions) → câu hỏi mở → Fable
→ builder: plan.md commit trước → test đỏ → commit → điều phối khóa oracle → code → xanh (worktree riêng, hook guard)
→ điều phối tự soát Known traps → preflight
→ pipeline <task>: preflight (kích thước, tầng) → proof related (HEAD cố định) → proof-check (oracle) → reviewer(s) song song → gate → hồ sơ
→ P0/P1 sửa, P2 sửa hoặc trả lời → pipeline lại
→ trần 3 vòng | không hội tụ → bất biến trước hoặc viết lại | hiệu năng → tiêu chí dừng
→ hết trần: P2/partial → TECH-DEBT | P0/P1 → dừng, owner quyết
→ bằng chứng trước/sau → PR → merge (task thường: điều phối | rủi ro: owner, gom 2–3 PR)
→ xác nhận MERGED rồi mới xóa nhánh → cập nhật STATUS → định kỳ scorecard: lỗi lặp → lint rule, lỗi agent → IMPOSSIBLE.md
```

1. **Tự đăng ký task** trước khi sửa, kể cả tài liệu. Tra PLAN, STATUS, order, nhánh và PR đang mở. Dùng lại mã của cùng công việc. Với việc mới, ghi mã và AC vào PLAN, một dòng `registered` vào STATUS và tạo order. Gộp đăng ký với thay đổi trong cùng PR và cùng commit khi thứ tự plan, test đỏ và khóa oracle cho phép. Chạy 2–3 task song song.
   - **Gate hai tầng.** Task thường gom lát 3–5 (manifest `.review/slices/<id>.txt`): 1 pipeline, 1 review, 1 PR. Task rủi ro giữ gate riêng. Diff lát chạm đường dẫn rủi ro thì tự tách ra.
   - Task sửa chính tooling proof/review không gộp lát: selector fail-closed khi diff chứa nguồn của chính nó.
2. **Order** theo `references/templates.md#order`. AC chép nguyên văn từ PLAN. `## Files` là ranh giới cứng. `## AC tests` mỗi dòng `- AC<n>: <file test> :: <một phần tên test>`. Task tiền/trạng thái có `## Invariants`: mệnh đề kiểm được ("với mọi X trong snapshot đầy đủ … thì …"), mỗi mệnh đề có test bảng/property.
3. **Câu hỏi mở**: giao Fable với đủ dữ kiện, phương án, ràng buộc. Ghi vào `## Rulings`. Chỉ lên owner khi Fable còn vướng.
4. **Builder** nhận brief mở đầu bằng header `Task: <id> | Worktree: <tuyệt đối> | Dispatch: <id>`. Worker từ chối nếu task ID không khớp worktree của mình. Đường dẫn luôn tuyệt đối. Cần file ngoài phạm vi thì dừng và báo.
5. **Tự soát Known traps** rồi gọi pipeline một lần. Preflight trong pipeline kiểm tra hai checkout sạch, đúng base, thứ tự commit và các mục của order. Đọc tóm tắt trước, chỉ mở log của bước lỗi.
6. **Proof**: script từ chối worktree bẩn, từ chối khi HEAD đổi trong lúc chạy, ghi máy/runtime/số worker vào log. Rồi `proof-check` (script của checkout điều phối, không của nhánh ứng viên) chống giả kết quả:
   - so base với HEAD: file test bị xóa, thêm `skip`/`only`/`todo`, sửa config runner;
   - đọc report test runner: file test không chạy, test fail hoặc skip;
   - khớp `## AC tests`: mỗi AC có ít nhất một test đã pass.

   **Phạm vi**: mặc định related (lint/format file đổi, typecheck package đổi, test liên quan, AC tests), 1 worker. Không tự sang full. Không xác định được phạm vi an toàn thì dừng và sửa order. Test mạng ngoài hoãn trong dev (ghi "chưa chạy", giữ test).

   **Base khác main** (wave/milestone cục bộ, tooling chưa lên main): đặt `PROOF_BASE=<sha>` hoặc `Base: <sha>` trong order, và chạy pipeline từ một checkout điều phối sạch đặt **đúng tại SHA đó**, để checker/selector/gate là bản của base. Không dùng nhánh ứng viên làm điều phối. Ghi SHA base vào PR.
7. **Gate**: chặn nếu có P0/P1 ở bất kỳ reviewer nào, hoặc AC chưa `covered`. Owner miễn được AC `partial` bằng `<task>-owner.md` ở checkout điều phối; không bao giờ miễn `missing`, P0, P1.
8. **Số vòng.**
   - Trần mặc định 3. Quá trần: mỗi vòng thêm cần một dòng "Rn gia hạn bởi owner <ngày giờ>" trong order; PR ghi tổng số vòng và lý do.
   - Hết trần không gia hạn: P2/`partial` → `docs/TECH-DEBT.md`; P0/P1 → dừng, báo owner.
   - **Không hội tụ**: 2 vòng liên tiếp có P0/P1 *mới* trong cùng module/bất biến (không phải fix sai của vòng trước) → dừng vá. Fable viết bất biến tổng quát vào `## Rulings`; đổi nghiệp vụ thì cập nhật PLAN. Builder hiện thực bất biến kèm test bảng cho cả họ ca rồi mới chạy vòng kế. Vòng viết bất biến không tính vào trần.
   - Phản bác P1 bằng ADR không thắng reviewer trích nguyên văn AC. P1 từ chính sách mơ hồ → hỏi owner quyết chính sách.
   - **Viết lại rẻ hơn vá**: nhánh đã rối (nhiều vòng, comment biện minh kiểu "giữ cho tương thích") thì bỏ nhánh, viết order sạch hơn từ bất biến đã chốt, builder làm lại từ base. Tốn ít hơn tiếp tục vá.
   - Proof đỏ trước review thì trả builder tự sửa (không tính vòng review); chỉ gọi reviewer khi proof xanh.
9. **Task hiệu năng** có tiêu chí dừng riêng:
   - đo trên máy yên (không pipeline/builder khác; ghi load average);
   - median và p95 của N ≥ 7 lần sau 2 warm-up; assertion dùng median;
   - order chia ngân sách theo pha, cộng lại bằng tổng;
   - dừng và trình owner khi 2 vòng liên tiếp median không giảm ≥ 10 %, hoặc profile cho thấy phần còn lại nằm ngoài `## Files`. Lựa chọn: mở order mở rộng phạm vi, đổi ngân sách, hoãn vào TECH-DEBT;
   - không chạy volume lớn trước khi single-unit đạt ổn định 3 lần liên tiếp.
10. **PR** ghi mã task, SHA base và HEAD, máy và số worker, lệnh, phạm vi, số test, thời gian từng bước và tổng, model, số vòng, P2, TD và phần bị chặn. Ghi bằng chứng trước/sau cho UI hoặc backend. Tái dùng kết quả khi đúng hai SHA, cùng cấu hình và đủ bằng chứng. Xác minh lại khi đầu vào đổi.
11. **Merge**: retry một lần nếu bị từ chối thoáng qua. Dùng `--match-head-commit <sha đã proof>`. Chỉ dọn nhánh sau khi đã thấy `state == MERGED`, không nối bằng `&&` sau lệnh merge. Builder không bao giờ merge.

## Vòng artifact 6 giai đoạn

Theo "6-Stage Git-Committed Artifact Loop" (xem `references/external-ai-native-sdlc.md`). Mỗi giai đoạn commit một file máy đọc được, để ngữ cảnh không mất trong chat.

| Giai đoạn | Artifact | Ai viết | Script kiểm |
|---|---|---|---|
| Plan | `docs/intent/<Mx>.md`: vấn đề, metric thành công, kill date, ràng buộc thật/giả định, kiểm chứng trước | Điều phối + owner | preflight: order có `Intent:`, metric và kill date đã điền |
| Design | `docs/design/<Mx>.md` (kiến trúc, dữ liệu, máy trạng thái, hợp đồng, UI, bất biến, phương án, chia task) + ADR + `ui-map.md`; order = spec từng task | Điều phối, Fable soát; owner duyệt milestone rủi ro | preflight: dòng `Design:`; ADR khi diff chạm schema/migration/state machine; bằng chứng UI |
| Build | `docs/orders/<task>.plan.md` + worktree + hook guard | Builder, commit trước code | preflight: commit plan đứng trước commit code đầu tiên |
| Test | proof related + oracle khóa | Script | run-proof, proof-check |
| Deploy | `REVIEW.md` ở gốc repo (reviewer nhận bản của base) + `docs/releases/<name>.md` | Điều phối; owner duyệt tầng 2 | review.sh, gate.sh, `release.sh <from> <to> [note]` |
| Maintain | `docs/runbooks/telemetry.md`: 1σ ghi log, 2σ agent read-only chẩn đoán, 3σ PR sửa hoặc rollback đã duyệt sẵn trong release note | Lịch chạy + điều phối | `telemetry.sh` (khung, mới thử trên dữ liệu giả) |

- Điều phối đọc `plan.md` trước khi builder viết code. Hướng sai thì dừng ở đây, tốn vài phút thay cho vài vòng review.
- Tầng 0 bỏ qua kiểm intent/plan. Tắt bằng `INTENT_REQUIRED=0` / `PLAN_REQUIRED=0` khi dự án chưa cần.
- `REVIEW.md` và `.review/` là đường dẫn rủi ro: sửa checklist hay script chấm luôn lên tầng 2.
- Quá kill date mà metric chưa đạt: ghi `Outcome: killed|extended` vào intent; không để trôi. Scorecard đếm intent quá hạn chưa có outcome.

## Thiết kế

**Kỹ thuật.** Mỗi milestone một `docs/design/<Mx>.md` viết sau intent, trước order đầu tiên: kiến trúc (sơ đồ dạng text), mô hình dữ liệu, bảng máy trạng thái (from/event/to/guard/side effect), hợp đồng API/event với mã lỗi và khóa idempotency, bất biến, phương án đã loại, bảng chia task. Quyết định khó đảo (schema, state machine, tiền, bảo mật) có ADR `docs/adr/<NNNN>-<slug>.md`; preflight chặn diff chạm `ADR_TRIGGER_RE` mà không thêm/sửa ADR hoặc order không trỏ `ADR:` tới ADR có sẵn. Order cắt ra từ design và chép nguyên bất biến liên quan.

**UI (trung lập công cụ).** Nguồn thiết kế là gì cũng được: ảnh trong repo, node của công cụ (`figma:…`, `pen:…`), URL.
- `docs/design/ui-map.md`: mỗi màn một dòng (ID, route, ref, trạng thái bắt buộc, độ rộng). Không có ref thì không dựng.
- Shell trước, màn sau; màn lớn tách stage.
- Order UI có `## Design`: `- <màn>: <ref> :: <trạng thái> :: <độ rộng>`. Builder dựng đúng thiết kế; mọi khác biệt ghi vào `docs/evidence/<task>/divergences.md` kèm lý do.
- Bằng chứng: `docs/evidence/<task>/<màn>-<trạng thái>-<độ rộng>.png` chụp từ HEAD sau commit UI cuối; preflight kiểm đủ tổ hợp, độ tươi và chữ "demo/test" trên UI. Xem 2–3 lượt trước khi gọi reviewer.
- Task UI (diff khớp `UI_PATHS_RE`) do owner merge dựa trên ảnh trước/sau. `DESIGN_CRITIC=1` thêm Claude reviewer so ảnh với ref; mặc định tắt (bài học: chấm điểm thiết kế làm chậm, dựng đúng frame và liệt kê điểm lệch hiệu quả hơn).

## Chế độ wave

Dùng khi một milestone có nhiều task phụ thuộc nhau, hoặc tooling sửa giữa chừng chưa lên main.

1. Mỗi task vẫn qua pipeline riêng trên base cục bộ (xem `PROOF_BASE`), hồ sơ review commit trên nhánh task.
2. Gộp các nhánh đã pass vào `<owner>/<Mx>-wave` bằng `merge --no-ff` (hồ sơ review cherry-pick nếu nằm ngoài). Chạy proof related cho hợp các suite liên quan.
3. Ghi P2 còn lại và task chưa xong vào TECH-DEBT (nhánh + HEAD, finding nguyên văn, đường đi tiếp); cập nhật STATUS.
4. Một PR wave; body liệt kê từng task, vòng review cuối, proof tổng, TD mở, việc chưa chạy. Gate CI thiết kế cho PR một task sẽ đỏ với PR wave — ghi rõ, owner merge ngoại lệ.
5. Task chưa xong giữ nhánh riêng (commit WIP trước khi rời), không đưa vào wave.

## Đóng gói task kẹt

Khi owner nói dừng, hoặc P0/P1 còn sau trần:

1. Commit hồ sơ các vòng lên nhánh task. Không merge, không xóa nhánh.
2. Thêm dòng TD (kiểm số TD lớn nhất trên main mới nhất trước): nhánh + HEAD, finding mở nguyên văn, câu hỏi chính sách, đường đi tiếp (thường là order mới, tách nhỏ).
3. Hỏi owner bằng tin nhắn thường; ghi trả lời vào `docs/review/<task>-owner.md`, cập nhật dòng TD, đưa vào `## Rulings` của order mới.

## Phân tầng rủi ro

| Tầng | Khi nào | Proof | Reviewer | Merge |
|---|---|---|---|---|
| 0 — tài liệu | Mọi tệp khớp `TIER0_PATHS_RE` | `git diff --check` | 1 lượt đọc nội dung | Điều phối khi kiểm tra local đạt |
| 0 — cập nhật sau merge | Chỉ một dòng STATUS có sẵn của task thường, đã bật xác minh | Diff, PR đã merge, test bảng từ base | Script | Điều phối khi đạt dưới 30 giây |
| 1 — thường | Còn lại | related | Codex | Điều phối |
| 2 — một chiều | `risk-tasks.txt` hoặc diff chạm `risk-paths.txt` (auth, tiền, schema/migration, secret, deploy) | related + oracle | Codex + Claude | Owner |

Diff chạm đường dẫn rủi ro luôn nâng lên tầng 2, kể cả khi task không nằm trong danh sách.

**STATUS sau merge.** Xem cách bật trong `kit/README.md`. Chỉ đổi trạng thái và số PR của dòng đúng mã. Khi thay số cũ, giữ số cũ trong ngoặc sau tiêu đề. Kiểm tra PR trên đúng repo, mã trong tiêu đề, nhánh đích và commit merge thuộc lịch sử base. Thiếu bằng chứng, test lỗi hoặc hết giờ thì dừng. Ghi tóm tắt vào PR cập nhật STATUS.

**Giảm chi phí review.** Dùng danh sách test liên quan đã loại trùng gồm test đổi, AC và hồi quy. Báo cùng lúc các đường dẫn thiếu. Cung cấp diff, AC, bất biến, quyết định, checklist của base và phần log cần thiết. Giữ PLAN đầy đủ trong checkout. Khi có adapter đọc PLAN, chỉ rút gọn lúc xác định được đủ AC, bất biến và mô hình đe dọa. Đo byte đầu vào và thời gian riêng cho proof và review.

**PR nhỏ**: preflight chặn diff > `MAX_DIFF_LINES` (mặc định 400 dòng, không tính test và file sinh). Lớn hơn thì tách task, hoặc owner ghi `Large diff: <lý do> (owner <ngày>)` vào order. Diff nhỏ là điều kiện để reviewer và owner đọc thật.

## Hàng rào cho builder

- Hook `.claude/hooks/guard.sh` (mẫu `kit/.claude/settings.hooks.example.json`): khóa oracle, chặn đọc/ghi secret (`.env`, key, credentials), chặn lệnh một chiều (`terraform apply`, deploy prod, force-push main).
- Chạy dài trong sandbox/worktree riêng; không cấp secret thật cho agent.
- `docs/IMPOSSIBLE.md`: lỗi agent làm không được ổn định (chép hash, vá từng ca…), kèm cách thử lại. Thử lại khi đổi model builder/reviewer; đóng dòng khi pass.

## Known traps khởi đầu (hệ thống tiền/trạng thái)

- **Binding**: bằng chứng gắn đúng đối tượng, người làm, đích, thời điểm; chữ ký gắn với byte trong DB.
- **Freshness**: đọc lại trạng thái ngay lúc quyết định.
- **Race**: lock trên cùng khóa, test hai kết nối.
- **Blank/boundary**: rỗng, khoảng trắng, 0/1/max±1, JSON sai kiểu, thời điểm tương lai, Unicode lách kiểm tra.
- **Database-owned facts**: thời gian từ DB, test không ghi cứng ngày; test nhạy nửa đêm thì ghi giờ chạy an toàn.
- **Every path**: mỗi từ chối có mã lỗi riêng và test riêng; assertion khớp mã lỗi, không `toThrow()` trần.
- **Role/tenant**: test chạy bằng role hạn chế; kiểm quyền migration bằng role production.
- **Snapshot/carry**: ID vắng mặt trong snapshot đầy đủ phải có quy tắc thống nhất (đóng / giữ / lỗi), viết thành bất biến trước khi vá từng ca.
- **Tiền**: chỉ số nguyên đơn vị nhỏ nhất; `bigint` qua JSON thống nhất một kiểu.

## Hạ tầng

- **CI tại máy**: mặc định chạy pipeline local với `VITEST_MAX_WORKERS=1`. Giữ GitHub Actions tắt, kể cả runner self-hosted. Ghi bằng chứng vào PR trước khi dọn. Dọn đúng worktree, tiến trình và tệp tạm do phiên tạo, kể cả khi lỗi hoặc bị ngắt.
- **Flake hạ tầng**: chạy riêng suite đó 3 lần để chứng minh rồi giảm worker; không sửa test cho qua.
- **Input reviewer có giới hạn** (Codex khoảng 1M ký tự): loại bằng chứng sinh tự động khỏi diff, hoặc tách PR.
- **Commitlint**: scope task có hậu tố (`M8-T4-A`) thường bị từ chối; hoặc mở regex, hoặc quy ước dùng scope cha.

## File vận hành owner chỉnh

Mỗi dự án có `docs/OPERATIONS.md` (mẫu `kit/docs/OPERATIONS.md`): vai trò, vòng task, rủi ro, review, proof, CI, quyết định, dữ liệu/UI, bảng **Núm chỉnh**, sự cố thường gặp, nhật ký đổi quy tắc. Điều phối đọc đầu mỗi phiên. Khi owner đổi quy tắc, cập nhật cả file này và memory; đừng để quy tắc trên giấy khác thực tế (ví dụ trần vòng, model builder, số worker).

## Khi owner hỏi "giờ làm gì?"

1. Fetch remote; so main local với remote.
2. Liệt kê PR mở kèm check, hồ sơ review mới nhất, PR chờ owner.
3. Chia 3 nhóm: **Owner cần làm**, **Điều phối tự làm**, **Đang chờ bên ngoài**.
4. Gom mọi câu hỏi vào một tin nhắn, rồi tiếp tục việc tự làm được.

## Tham khảo bên ngoài

`references/external-ai-native-sdlc.md`: đối chiếu với bài "AI-native SDLC" (eldan.ai) — artifact theo giai đoạn, phễu review 5 lớp, tầng rủi ro 0/1/2, oracle khóa, scorecard. Quy trình này đã áp các điểm đó; phần khác biệt ghi trong file.

## Ngân sách lượt điều phối

Mỗi lượt điều phối đọc lại toàn bộ ngữ cảnh, nên việc cơ học gộp thành script: một lệnh `pipeline.sh <task> <worktree>` chạy nền (preflight → proof → proof-check → reviewer song song → gate → hồ sơ → tóm tắt ngắn). Mục tiêu khoảng 5 lượt mỗi task không có quyết định. Đào log giao subagent rẻ hơn. Không chạy việc chắc chắn hỏng.

## Dựng cho dự án mới

```bash
~/.claude/skills/sdlc-agent-team/kit/bootstrap.sh /path/to/repo
```

Rồi sửa `.review/config.env` (lệnh test/lint/typecheck, regex task ID, model reviewer), `.review/review-prompt.md` (bối cảnh và thang mức độ của dự án), `REVIEW.md`, `risk-*.txt`, `docs/OPERATIONS.md`, và viết `docs/intent/M1.md` cùng owner. Chi tiết: `kit/README.md`.
