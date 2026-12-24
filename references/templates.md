# Templates

Bản file thật nằm trong `kit/` (order: `kit/docs/orders/_TEMPLATE.md`, OPERATIONS, TECH-DEBT, script `.review/`). Phần dưới là bản rút gọn để viết nhanh.

## Artifact theo giai đoạn

File thật: `kit/docs/intent/_TEMPLATE.md` (Plan), `kit/docs/design/_TEMPLATE.md`, `kit/docs/adr/_TEMPLATE.md`, `kit/docs/design/ui-map.md` (Design), `kit/docs/orders/_TEMPLATE.md` (spec từng task, có `## Design` cho UI), `kit/docs/evidence/_DIVERGENCES_TEMPLATE.md` (bằng chứng UI), `kit/docs/orders/_PLAN_TEMPLATE.md` (Build, builder commit trước code), `kit/REVIEW.md` và `kit/docs/releases/_TEMPLATE.md` (Deploy), `kit/docs/runbooks/telemetry.md` (Maintain).

Intent rút gọn:

```markdown
# Intent <Mx> — <kết quả một dòng>
Owner: <người chịu trách nhiệm>
Success metric: <một con số và ngưỡng>
Kill date: <YYYY-MM-DD>
Outcome: <để trống tới khi quyết: met | killed | extended to <ngày> by owner>
## Problem / ## Users and moments / ## Constraints (thật vs giả định) / ## Non-goals / ## Verification first / ## Open questions
```

## order

```markdown
# Order <Mx-Ty> — <một dòng>

Kind: normal | risk
Base: main
Intent: docs/intent/<Mx>.md
Design: docs/design/<Mx>.md
ADR: <chỉ khi diff chạm schema/state machine và ADR đã có>
Network: no
Slice: <Mx-Sn> | none

## Goal
<2–5 câu: hành vi cần có, không phải cách làm.>

## AC
<Chép nguyên văn mọi dòng AC của task trong PLAN.>

## Invariants
<Task tiền/trạng thái. Mỗi dòng một mệnh đề kiểm được cho cả họ ca, kèm test bảng/property trong AC tests.>
- INV1: <với mọi X … thì …>

## Design
<Chỉ task UI. Một dòng mỗi màn; ID từ docs/design/ui-map.md; ref ở dạng bất kỳ công cụ.>
- S01: <ref> :: default, empty, error, loading :: 390, 1440

## Files
- <đường dẫn chính xác; kết thúc bằng / nghĩa là cả thư mục>

## Don't
- Không sửa ngoài Files. Không thêm dependency trừ khi liệt kê ở đây.
- Không sửa PLAN, .review/, test của task khác. Không tự commit (luồng Codex).

## AC tests
- AC1: <đường dẫn file test> :: <một phần tên test>
- AC2: <đường dẫn file test> :: <một phần tên test>

## Migration regressions
<Chỉ khi diff có migration. Mỗi dòng đúng một đường dẫn test tồn tại ở HEAD; không văn xuôi.>
- <đường dẫn file test>

## Bootstrap regressions
<Chỉ khi diff chạm file bootstrap (vd apps/api/src/app.module.ts). Cùng kỷ luật dòng như trên.>
- <đường dẫn file test>

## Known traps
<Danh sách trap của dự án; builder viết test cho mỗi trap áp dụng được.>

## Proof
PROOF_SCOPE=related (mặc định). Không ghi `pnpm verify`, không yêu cầu full.
Phạm vi = file đổi + test liên quan + AC tests + các mục regression ở trên.
Không chọn được phạm vi an toàn thì proof bị chặn: sửa order hoặc đổi tên file, không nới rộng.

## Performance budget
<Task hiệu năng: ngân sách từng pha cộng bằng tổng; N ≥ 7 lần, 2 warm-up, median; máy yên; luật dừng.>

## Rulings
- R<n> extended by owner <ngày giờ>: <lý do>   (một dòng mỗi vòng vượt trần)
- **R1. <tiêu đề> (Fable, <ngày>).** <phán quyết và lý do>
- **O1. <tiêu đề> (owner, <ngày giờ>).** <quyết định chính sách của owner>
```

Tránh khi đặt tên file: `*config.ts` (selector xếp loại không an toàn), file không phải `.md` dưới `docs/` (fail-closed). Bằng chứng commit dạng `.md`, không để ở `/tmp`.

## slice manifest

`.review/slices/<Mx-Sn>.txt`, mỗi dòng một id task thường. Commit lên main trước khi chạy pipeline, để manifest giống hệt bản trên main và không lọt vào diff proof:

```
M0-T29
M0-T30
M0-T32
```

Không đưa vào lát: task tiền, task sửa `scripts/*.mjs`/`.sh`/selector proof-review. Diff lát chạm đường dẫn tiền thì pipeline tự tách.

## owner file

`docs/review/<task>-owner.md` nằm trong checkout điều phối; checker không đọc bản trên nhánh ứng viên. Commit lên main trước khi chạy pipeline, vì file untracked làm hỏng kiểm tra sạch:

```markdown
# <task> owner decisions

Waived AC: AC3 "<đoạn chữ trong dòng AC partial>"
Proof waiver: apps/api/test/int/<file>.int.test.ts
Proof waiver: AC tests

## Owner policy decisions (<ngày giờ +07>)
1. <câu hỏi>: <trả lời nguyên văn>
```

Không miễn được AC `missing`, P0 hay P1.

## tech-debt row

`docs/TECH-DEBT.md`, kiểm số TD lớn nhất trên `origin/main` mới nhất trước khi đặt số:

```markdown
| TD-nn | <task> review round <N> (<lý do: P2 sau cap | owner waiver | owner dừng>, <ngày>) | <finding nguyên văn, file:line> | <hạn: task nào phải trả> | Open |
```

Task bị đóng gói thì dòng TD ghi thêm nhánh + HEAD, các P0/P1 còn mở, câu hỏi chính sách và đường đi tiếp.

## verdict schema (rút gọn)

```json
{
  "summary": "string",
  "findings": [{"severity": "P0|P1|P2|nit", "category": "", "file": "", "line": 0,
                 "title": "", "failure_scenario": "", "fix": ""}],
  "ac_coverage": [{"ac": "AC1: ...", "status": "covered|partial|missing", "evidence": ""}],
  "not_checked": ["string"]
}
```

Định nghĩa mức độ: P0 = mất tiền, chi đúp, chi sai, phá bất biến, lỗ bảo mật. P1 = sai nghiệp vụ, thiếu AC, thiếu audit hoặc maker-checker, race, nuốt lỗi. P2 = lỗi nhỏ có kịch bản cụ thể. nit = chỉ là phong cách.

## Lệnh reviewer (ghim model)

```bash
codex exec -C "$root" -s read-only --ephemeral \
  -m "${CODEX_REVIEW_MODEL}" -c model_provider='"<provider>"' \
  -c model_reasoning_effort="\"${CODEX_REVIEW_EFFORT:-high}\"" \
  -c model_providers.<provider>.base_url="\"${ENDPOINT}\"" \
  --output-schema verdict.schema.json -o "$json" "$prompt" < diff.txt

claude -p --model claude-fable-5-2 --restricted --tools "Read,Grep,Glob" \
  --no-session-persistence --output-format json --json-schema "$(jq -c . verdict.schema.json)" < input.txt
```

Header của hồ sơ review: `Base · HEAD · Reviewer: <tool> <model> (effort, endpoint)`.

## run-proof (cốt lõi)

```bash
[[ -z "$(git status --porcelain --untracked-files=no)" ]] || exit 2   # HEAD phải sạch
head=$(git rev-parse HEAD)
{ echo "# Proof $task on $head"; echo "# Host $(uname -sm) Node $(node -v) workers=$VITEST_MAX_WORKERS"; } > "$log"
bash -euo pipefail -c "$proof" >>"$log" 2>&1 || rc=$?
[[ "$(git rev-parse HEAD)" == "$head" ]] || exit 2                    # HEAD không được đổi
```

Reviewer nhận phần đầu, các dòng kết quả và phần cuối log. Giữ toàn bộ log ở máy đến khi ghi bằng chứng.

## pipeline (một lệnh)

```bash
# từ checkout điều phối: HEAD == base, cây sạch; chạy nền
VITEST_MAX_WORKERS=1 PROOF_SCOPE=related .review/pipeline.sh "$task" "$worktree"
```

Kết quả ở `.review/tmp/proof-<task>-<head7>.{log,check.json,scope.json}`. Pipeline commit hồ sơ `docs/review/<task>-r<N>.{json,md}` (tắt bằng `PIPELINE_COMMIT=0`). Không push main khi pipeline đang chạy. Pipeline bị kill thì xóa `r<N>.json` dở trong worktree ứng viên trước khi chạy lại.

## PR body

```markdown
## Tóm tắt
## AC → bằng chứng (test/file:line)
## Kiểm tra local (base SHA, HEAD SHA, OS, worker, lệnh, phạm vi, số test đạt và miễn)
## Thời gian (preflight, proof hoặc STATUS, review, gate, tổng)
## STATUS sau merge (nếu có, ghi số PR, commit merge, test bảng và kết quả dưới 30 giây)
## Review (số vòng, gia hạn owner nếu > 3, model; P2 đã xử lý thế nào; TD-nn nếu chuyển nợ)
## Ảnh trước/sau
## Phần bị chặn, lý do và phần chưa chạy
```

## operations

Cấu trúc `docs/OPERATIONS.md`: 1 Vai trò · 2 Vòng đời task · 3 Phân loại rủi ro · 4 Review (tiêu chí, bật/tắt reviewer 2, miễn AC) · 5 Proof · 6 CI · 7 Quyết định và hỏi owner · 8 Dữ liệu và UI · 9 **Núm chỉnh** (bảng: núm, mặc định, sửa ở đâu, tác dụng) · 10 Sự cố thường gặp · 11 Nhật ký thay đổi quy tắc. Bản thật: `ThuHoChiHo/docs/OPERATIONS.md`.

## Brief giao builder

```
Task: <id> | Worktree: <đường dẫn tuyệt đối> | Dispatch: <id>
Nhánh <branch>, base <sha>. Task ID không khớp worktree của bạn thì từ chối và báo lại.
Đọc order <đường dẫn tuyệt đối> trước. Commit docs/orders/<id>.plan.md (theo _PLAN_TEMPLATE.md) trước mọi code,
báo điều phối, rồi viết test đỏ từ AC, rồi implement.
Chỉ sửa file trong ## Files; cần file khác thì dừng lại và báo.
Chỉ chạy test liên quan với VITEST_MAX_WORKERS=1; không chạy pnpm verify hay full.
Không push, không merge. Commit nhỏ theo dạng conventional: feat(<id>): ...
Không thêm dòng Co-Authored-By. Không để file untracked trong worktree khi báo xong.
Cuối cùng báo (≤15 dòng): file đã sửa, lệnh đã chạy và kết quả, AC chưa làm được và lý do.
```

## PR wave

```markdown
## What this is            (từng task: một dòng hành vi; tooling; task KHÔNG có trong wave)
## Proof at HEAD           (bảng suite → số test; tổng; base SHA; số worker)
## Independent review state (bảng task → hồ sơ cuối → verdict → còn lại/TD)
## Open items              (TD-nn: nhánh + HEAD, lý do mở, bước tiếp)
## Owner decision          (merge cần owner; check CI nào sẽ đỏ và vì sao)
## Not run                 (mạng ngoài, full regression, CI hosted)
```

## Câu hỏi owner khi vượt trần

```
<task> vòng <n> còn <P0/P1: tiêu đề ngắn>. Lựa chọn:
1. Gia hạn 1 vòng: <fix dự kiến>.
2. Không hội tụ → giao Fable viết bất biến <mệnh đề> rồi chạy lại.
3. Dừng, ghi TD-nn, nhánh giữ ở <sha>.
Khuyến nghị: <số> vì <lý do>.
```
