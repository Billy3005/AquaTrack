# CLAUDE.md — Wafubi

## Project
```
App     : Wafubi — hydration app that feels alive
Tagline : Chụp ảnh ly nước → AI đếm ml → Sống khoẻ hơn mỗi ngày
Stage   : ĐÃ LÊN Google Play (v1.0.2, bản 08/10/2026) · backend live trên Railway
          Bản 1.1.0+5 đã gộp vào master 24/12/2026 (server tự deploy từ đó),
          app CHƯA nộp lên Play → người tải từ Play vẫn đang ở 1.0.2
          Chưa có người dùng thật → không cần vá gấp server đang chạy
Stack   : Flutter (Riverpod) · FastAPI (Python 3.11) · Postgres (prod) / SQLite (dev)
          Claude API — Vision cho Smart Scan, chat cho AI Coach
Solo    : 1 dev + researcher (sinh viên)
Repo    : monorepo → aquatrack_app/ · aquatrack_backend/ · aquatrack_admin/ · aquatrack_ml/
```

## Trạng thái thật (cập nhật 24/12/2026)
```
✅ CHẠY THẬT trên production (server deploy từ master):
- Backend Railway · rate limiting BẬT · /docs + /openapi.json tắt
  https://aquatrack-production-62b3.up.railway.app
  ⚠️ Push lên master là Railway TỰ deploy — chỉ push khi đã test xong
- Trần AI mỗi tài khoản/ngày: 30 lần quét ảnh · 50 tin nhắn coach

✅ CÓ TRONG 1.1.0 (server đã nhận, app chờ chủ dự án nộp lên Play):
- Giao diện "Mực nước" cho mọi màn · font có đủ dấu tiếng Việt đóng gói sẵn
- Một công thức mục tiêu nước cho cả app và server (ADR 0012)
- Ghi nước không mất khi rớt mạng, ngày tính theo giờ người dùng (ADR 0013)
- Khung ảnh đại diện mua bằng xu (ADR 0014) · bản đồ cơ thể trở lại
- Báo lỗi tự động qua Sentry, không gửi dữ liệu cá nhân
- Thư viện web/đăng nhập/ảnh đã nâng cấp
- Nhắc uống nước chạy thật trên bản phát hành. Bản 1.0.2 đang trên Play KHÔNG báo
  được cái nào: file âm thanh bị cắt khỏi APK khi build release
- Test: 349 backend · 308 Flutter · 0 lỗi, 0 cảnh báo analyze
- Đã đi thử bản release trên máy ảo (24/12/2026), sửa hết lỗi tìm được

⚠️ BIẾT MÀ CHƯA SỬA ĐƯỢC:
- Email KHÔNG gửi được. Brevo cần domain đã xác thực DKIM (Gmail/Yahoo bắt buộc
  từ 02/2024) mà dự án chưa mua domain. Railway chặn SMTP trên gói Hobby nên
  không thay bằng Gmail SMTP được.
  → Lưới an toàn: admin console có nút "Cấp mã đặt lại mật khẩu" (đọc mã qua
    kênh hỗ trợ). Mua domain xong email tự chạy, KHÔNG phải sửa code.
- aquatrack_ml/models/ còn rỗng (chỉ có .gitkeep). Smart Scan chạy 100% server-side
  bằng Claude Vision (settings.VISION_MODEL = claude-haiku-4-5), CHƯA có TFLite.
- Backend URL bị bake cứng vào release build (app_config.dart). Đổi host là
  phải build lại + nộp lại chợ → nên mua domain trỏ api.<domain> về Railway.
- Coach và Smart Scan mới chỉ thử được không có key thật (máy dev không có key).
```

## Quy tắc nghiệp vụ dễ quên (đã chốt, đừng sửa ngược)
```
Mục tiêu nước : 1 công thức, 2 bản (water_goal.py + water_goal.dart), khoá bằng
                docs/water-goal-vectors.json. Trần 4000 ml. Bệnh thận/tim → mức nền
                + nhắc hỏi bác sĩ. Sửa bên này PHẢI sửa bên kia.
Hệ số đồ uống : nước/trà/cà phê/thể thao 1.0 · nước ép 0.9 · sinh tố 0.85 · khác 0.9
Ghi nước      : mọi nơi đi qua HomeNotifier.logDrink → hộp chờ (outbox) → server.
                client_log_id chống ghi trùng. Ghi offline tối đa 30 ngày.
XP            : 20 XP/lần, trần 200/ngày. XP và cấp CHỈ lấy từ server, tải lỗi thì
                hiện lỗi, không bao giờ hiện "cấp 1, 0 XP".
Tiền và XP    : mọi thao tác đổi số dư phải gọi lock_user() trước khi đọc.
Bạn bè        : định danh bằng id tài khoản. username KHÔNG duy nhất.
Tên cấp       : core/utils/level_name.dart · số: core/utils/number_format.dart
Lam Hà        : mở khoá bằng chuỗi 30 ngày (trước đây trỏ tới nhiệm vụ không tồn tại)
Lời nhắc      : Android có thể báo trễ tới 1 giờ khi máy nằm yên → đừng ghi "đúng giờ".
                Âm thanh/icon thông báo phải có tên trong android res/raw/keep.xml.
Bảng, hộp     : mở bằng showAppBottomSheet (root navigator). Màn trong tab phải dùng
                tabPage() ở bottom_nav.dart, thiếu key là bấm tab khác sẽ đứng yên.
Trung bình    : chỉ tính những ngày có ghi nước, 1 hàm cho cả ô số liệu và nhận xét.
Chữ trên app  : tiếng Việt thường ngày, không "hydration/streak/Smart Scan", không
                hứa hẹn sức khoẻ. Có test chặn ở server.
```

## Backend — bản đồ route
```
auth          register · login · google · me · refresh · forgot/reset-password
users         profile · preferences · stats · account (xoá/kích hoạt lại)
intake        ghi nước · today · recent · summary · sửa/xoá
vision        estimate-volume (Claude Vision) · scan-history + thống kê độ chính xác
coach         gửi tin · lịch sử · danh sách phiên · xoá phiên
stats         dashboard · insights · trends daily|hourly · streaks · goals
levels        current · achievements · leaderboard · unlocked-avatars · rewards
friends       27 route: kết bạn · leaderboard tuần · thách đấu · quà · referral
quests · shop (đóng băng chuỗi + khung ảnh) · water-profile · admin (staff-only)

Không có Alembic. Migration nhẹ bằng _ensure_user_columns() / _ensure_indexes()
trong app/core/database.py — create_all() KHÔNG sửa bảng đã tồn tại.

AI Coach có thang dự phòng 4 tầng (ai_coach_service.py):
Anthropic Claude > OpenAI > Ollama qwen2.5:3b (local) > rule-based.
→ Production có ANTHROPIC_API_KEY nên dùng Claude. Máy dev không có key sẽ rơi
  xuống Ollama hoặc rule-based — câu trả lời khác hẳn production, đừng tưởng bug.
```

## Design System
```
Theme       : Dark navy (#0D1B2A background) · Cyan accent (#00B4D8) · Purple XP (#7B5EA7)
              "Mực nước": đường mực nước là điểm nhấn duy nhất, còn lại giữ yên tĩnh
              Nguồn màu/chữ/khoảng cách: core/theme/ · widget chung: shared/widgets/ui/ui.dart
Typography  : Be Vietnam Pro (chữ) · Bricolage Grotesque (số lớn, tiêu đề), đóng gói sẵn
Drop widget : SVG water drop, fill level = hydration %, breathing animation
Language    : Tiếng Việt (UI) + English (code/comment)
Features    : 16 folder trong aquatrack_app/lib/features/ — auth · home · log_drink
              smart_scan · coach · stats · level · friends · missions · shop
              avatars · body_map · profile · reminders · onboarding · splash
```

## Admin Console (aquatrack_admin/)
```
Stack   : Vite + React 18 + TypeScript · không dùng thư viện UI/chart nào
Chạy    : cd aquatrack_admin && npm run dev  → :5173 (proxy /api → :8000)
Seed    : cd aquatrack_backend && python scripts/seed_admin_demo.py   (chỉ dev)
Login   : hung.le@aquatrack.vn / Admin@12345 (super_admin) + 3 vai trò khác
Prod    : dùng scripts/promote_admin.py --list | <email> --role super_admin

⚠️ KHÔNG deploy console. Chủ dự án tự chạy local — đừng đề xuất Vercel/Netlify
   trừ khi được yêu cầu.

✅ THẬT   : Tổng quan · Người dùng · Chi tiết người dùng · Nhật ký thao tác
⏳ SẮP CÓ : Gamification · Thử thách & nội dung · Báo cáo · Thông báo đẩy · Phân quyền
            (mỗi trang liệt kê rõ việc cần làm trước — KHÔNG dùng mock data)

Phân quyền: app/core/admin_roles.py là nguồn duy nhất. Server chặn bằng
require_cap(), console nhận map qua /admin/me để disable nút. Sửa 1 chỗ.
Kiểm toán : mọi thao tác nhạy cảm ghi vào audit_logs, commit cùng transaction.
            Mã đặt lại mật khẩu CỐ Ý không ghi vào log (mọi role đều audit.view).
Chi tiết  : aquatrack_admin/README.md
```

## Script vận hành (aquatrack_backend/scripts/)
```
promote_admin.py        nâng/hạ quyền staff trên production · không tạo tài khoản
backup_db.py            dump JSON toàn bộ bảng + rà soát tài khoản test trước launch
cleanup_test_accounts.py xoá tài khoản máy sinh & chưa từng ghi nước · dry-run mặc định
                        (--include-active: quét cả tài khoản test đã ghi nước)
eval_vision.py          đo độ chính xác Smart Scan theo eval_labels_template.csv
seed_demo.py            dữ liệu mẫu cho app
seed_admin_demo.py      dữ liệu mẫu cho console · TỪ CHỐI chạy ngoài development
```

## Cách làm việc (từ 24/12/2026)
```
Claude Code : điều phối · viết spec · review diff · tự chạy lại test · kiểm duyệt
Neon 4      : thợ code, chạy qua Orca (--agent antigravity --model gemini-4-neon)
⚠️ Repo PUBLIC: không ghi lỗ hổng đang mở vào file sẽ commit
Quy tắc     : mỗi việc 1 worktree riêng; việc song song không được sửa chung file
              Worker KHÔNG commit, push, deploy hay đổi version
              Không tin báo cáo của worker — Claude đọc diff và chạy lại kiểm tra
              Merge / push / deploy / nộp chợ: chờ chủ dự án đồng ý
```

## Agents
| Làm việc về | Agent |
|---|---|
| Flutter UI / animation / widget | `.claude/agents/flutter.md` (⚠️ nhiều chỗ cũ: tab, màu, firebase) |
| ML model / TFLite / Smart Scan | `.claude/agents/ml.md` |
| FastAPI / DB / AI Coach API | `.claude/agents/backend.md` |
| README / report / commit | `.claude/agents/docs.md` |

## Skills
| Skill | File | Khi nào dùng |
|---|---|---|
| **TDD** | `.claude/skills/engineering/tdd.md` | Trước khi code feature mới · unit/widget testing |
| **Grill-Me** | `.claude/skills/productivity/grill-me.md` | Trước implementation lớn · design review |
| **Diagnose** | `.claude/skills/engineering/diagnose.md` | Debug phức tạp · performance |
| **Improve Architecture** | `.claude/skills/engineering/improve-aquatrack-architecture.md` | Review sau feature · coupling analysis |
| **FastAPI endpoint** | `.claude/skills/backend/fastapi_endpoint.md` | Thêm route mới |
| **Riverpod provider** | `.claude/skills/flutter/riverpod_provider.md` | Thêm state mới |
| **TFLite convert** | `.claude/skills/ml/tflite_convert.md` | Khi bắt đầu làm on-device |

## Rules — luôn áp dụng
```
NGÔN NGỮ  : Trả lời tiếng Việt
OUTPUT    : Code chạy được ngay · ít giải thích · không scaffold thừa
COMMENT   : Tiếng Anh trong code · tiếng Việt nếu cần giải thích dài
DESIGN    : Luôn dùng AppColors/AppTextStyles · không hardcode màu
KHI MƠ HỒ: Hỏi 1 câu ngắn trước · không tự đoán
REVIEW    : Đưa Codex review feature lớn trước khi commit
BẢO MẬT   : /aquatrack/ (bản thiết kế) và aquatrack_backend/backups/ (chứa
            email + hash mật khẩu) PHẢI giữ untracked
```

## Conventions
```
Git branch : feature/<ten-tieng-anh>   (master là nhánh chính)
Git commit : feat|fix|refactor|docs|chore: <mô tả ngắn>
Flutter    : Riverpod · feature-based folder · snake_case file · PascalCase class
Python     : black + isort (setup.cfg đặt profile=black để 2 tool không đánh nhau)
             type hints · .env cho secrets
Test       : pytest -q trong aquatrack_backend · flutter test + flutter analyze trong
             aquatrack_app (chạy LẦN LƯỢT, chạy cùng lúc trong 1 thư mục sẽ crash)
             emulator + thiết bị thật cho app
Chạy local : app debug gọi backend cổng 8001 · admin proxy mặc định cổng 8000
Quyết định : ghi thành ADR trong docs/adr/ (đang có 14 bản)
```

## Lộ trình bản 1.1.0 (phát hành MỘT lần, không có 1.0.3)
```
[x] Công thức nước · giao diện mọi màn · ghi nước tin cậy · khung ảnh · Sentry
[x] Codex soát server và phần dữ liệu của app (24/12/2026)
[x] Chạy thử bản release trên máy ảo
[ ] Chạy thử trên máy thật
[x] Chủ dự án: đặt biến SENTRY_DSN trên Railway (DSN backend không ghi vào repo)
[ ] Chủ dự án: khai báo Data safety trên Play (có thu thập nhật ký sự cố)
[x] Merge release/1.1 → master (24/12/2026)
[ ] Chủ dự án: nộp AAB 1.1.0+5 lên Play (chỉ sau khi /health của server mới ổn)
[ ] Mua domain (~250-350k/năm) → DKIM cho Brevo + api.<domain> trỏ về Railway
[ ] Điền email hỗ trợ trên trang Google Play (màn hình Quên mật khẩu có nhắc tới)
[ ] Cân nhắc claude-haiku-5-5 (rẻ hơn 10 lần): đổi biến môi trường, cần thử key thật
```

## Reference
```
📐 ADR         : docs/adr/  — 14 quyết định kiến trúc, đọc trước khi sửa vùng liên quan
📖 Backend     : aquatrack_backend/README.md
📖 Admin       : aquatrack_admin/README.md
🗂️ Memory      : ~/.claude/projects/.../memory/MEMORY.md
```

## Checklist — paste đầu mỗi chat
```
- Đang làm: ___
- Block ở: ___
- Code liên quan: [paste nếu có]
```
