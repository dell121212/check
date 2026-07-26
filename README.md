<p align="center">
  <img src="./assets/readme/hero.svg" width="100%" alt="签到启动器按计划串行执行任务并统一记录结果">
</p>

<p align="center"><strong>一个小而稳的 Bash + Python 签到调度器：顺序执行、单日限次、并发加锁、统一日志。</strong></p>

<p align="center">
  <a href="#快速开始">快速开始</a> ·
  <a href="#任务说明">任务</a> ·
  <a href="#日志与状态">状态</a> ·
  <a href="#网络诊断">诊断</a> ·
  <a href="#添加新任务">扩展</a>
</p>

当前可用任务：

| 任务名 | 脚本 | 说明 |
|--------|------|------|
| `lingxi` | `tasks/lingxi.sh` → `lingxi_signin.py` | 灵汐签到 |
| `lingjing` | `tasks/lingjing.sh` → `lingjing_signin.py` | 京东云灵境签到 |

```bash
cp config.env.example config.env
# 编辑 config.env 与 tokens.txt
./start.sh
```

## 功能

- **统一入口**：`./start.sh` 串行执行 `ENABLED_TASKS`
- **单日限次**：`START_ONCE_PER_DAY=1` 时同一天只启动一轮
- **并发保护**：`.state/start.lock`（`flock`）
- **日志**：默认 `logs/sign.log`
- **人工节奏**：启动抖动、任务前延迟、任务间隔可配
- **桌面通知**：系统有 `notify-send` 时可弹
- **网络诊断**：`./diagnose_network.sh`

---

## 依赖

基础：`bash`、`python3`、`curl`、`flock`

```bash
python3 -m pip install requests cryptography
```

可选：

| 工具 | 用途 |
|------|------|
| `notify-send` | 通知 |
| `nslookup` / `dig` / `host` | 诊断更详细 |
| `shellcheck` | Shell 静态检查 |
| `selenium` | 仅灵境真实 Chrome 模式 |

```bash
python3 -m pip install selenium   # 灵境 browser 模式需要时
```

---

## 快速开始

### 1. 配置

```bash
cp config.env.example config.env
```

```bash
# config.env
ENABLED_TASKS="lingxi"              # 或 "lingxi lingjing"
START_ONCE_PER_DAY=1
ENABLE_NOTIFY=1
LOG_FILE="logs/sign.log"
```

若缺少 `config.env`，启动器会从示例复制一份并退出，等你填完再跑。

### 2. 凭据（集中在 tokens.txt）

**不要把真实 token 写进 `config.env`。** 统一放 `tokens.txt`（或 `TOKEN_FILE=...`）：

```bash
LINGXI_TOKEN="你的 token"
LINGJING_COOKIE="浏览器请求头里的完整 Cookie"
```

加载顺序：`config.env` → `tokens.txt`（同名变量以后者为准）。

临时换凭据文件：

```bash
TOKEN_FILE=/path/to/tokens.txt ./start.sh
```

灵境也可把原始 Cookie 放进 `.secrets/lingjing.cookie`，避免 shell 引号问题。

### 3. 运行

```bash
./start.sh
```

本机一次真实启动日志样例（token 失效时的失败形态，说明调度链路正常）：

```text
[INFO] Launcher started. tasks=lingxi
[INFO] startup jitter: sleep …
[INFO] Run task: lingxi
[ERROR] Lingxi check-in failed (http=200): 登录已失效，请重新登录
[ERROR] Task failed: lingxi (exit=1)
[INFO] Launcher done. exit=1
```

语法自检：

```bash
bash -n start.sh tasks/lingxi.sh tasks/lingjing.sh lib/common.sh diagnose_network.sh
python3 -m py_compile lingxi_signin.py lingjing_signin.py
```

---

## 启动器配置

```bash
ENABLED_TASKS="lingxi"
START_ONCE_PER_DAY=1
START_DAILY_STATE_FILE=".state/last_start_date"
GLOBAL_STARTUP_JITTER_SECONDS=15
TASK_PRE_MIN_SECONDS=3
TASK_PRE_MAX_SECONDS=15
TASK_GAP_MIN_SECONDS=3
TASK_GAP_MAX_SECONDS=12
ENABLE_NOTIFY=1
LOG_FILE="logs/sign.log"
```

| 变量 | 含义 |
|------|------|
| `ENABLED_TASKS` | 空格分隔的任务名，对应 `tasks/<名>.sh` |
| `START_ONCE_PER_DAY` | `1` = 按本地日期只跑一轮 |
| `LOG_FILE` | 相对或绝对路径 |
| `*_SECONDS` | 模拟人工间隔 |

---

## 任务说明

### 灵汐 `lingxi`

```bash
LINGXI_CHECKIN_URL="https://www.lingxisuxie.com/api/check-in"
LINGXI_METHOD="POST"
LINGXI_TIMEOUT_SECONDS=10
LINGXI_BYPASS_PROXY=1
LINGXI_ENCRYPT_REQUEST=1
LINGXI_UUID=""
LINGXI_PAYLOAD_JSON=""
LINGXI_PYTHON_BIN="python3"
```

- 支持 GET / POST；`LINGXI_PAYLOAD_JSON` 可带 body
- `LINGXI_ENCRYPT_REQUEST=1` 时按脚本逻辑加密请求；响应头 `x-encrypted: true` 时自动解密
- 文案含「已签到 / 今日已签到 / already」等按成功处理
- `LINGXI_BYPASS_PROXY=1` 绕过系统代理直连

### 京东云灵境 `lingjing`

1. 登录 <https://lingjing.jdcloud.com/>
2. DevTools → Network → 任意同域请求 → 复制完整 `Cookie`
3. 写入 `tokens.txt` 的 `LINGJING_COOKIE`，或 `.secrets/lingjing.cookie`

```bash
LINGJING_BASE_URL="https://lingjing.jdcloud.com"
LINGJING_ACTIVITY_NO="ACT2026062314020044"   # 活动变更时改这里
LINGJING_COOKIE_FILE=".secrets/lingjing.cookie"
LINGJING_TIMEOUT_SECONDS=15
LINGJING_READ_RETRY_MAX=2
LINGJING_BYPASS_PROXY=1
LINGJING_DRY_RUN=0
LINGJING_MODE="requests"                     # 或 browser
LINGJING_CHROME_DEBUG_ADDRESS="127.0.0.1:9222"
LINGJING_RISK_STATE_FILE=".state/lingjing_risk_block_date"
```

- 先读进度，已签则成功退出；未签再提交（POST 固定只发一次）
- 首次验 Cookie 可设 `LINGJING_DRY_RUN=1`（只读不签）
- 接口遇风控可切浏览器模式：先起调试 Chrome 并人工登录，再：

```bash
# 可用 start_lingjing_chrome.sh 辅助起 Chrome
LINGJING_MODE="browser"
./tasks/lingjing.sh
```

浏览器模式连本机调试端口，在页面上下文发同源请求；成功后可解除当日熔断。恢复接口模式改回 `requests`。

---

## 日志与状态

| 路径 | 用途 |
|------|------|
| `logs/sign.log` | 默认运行日志 |
| `.state/start.lock` | 互斥锁 |
| `.state/last_start_date` | 单日限次标记 |
| `.state/lingjing_risk_block_date` | 灵境风控熔断 |

异常时先看日志里的 `ERROR` / `WARN`。

---

## 网络诊断

```bash
./diagnose_network.sh
./diagnose_network.sh https://www.lingxisuxie.com/api/check-in
```

默认会探测配置里的灵汐等签到 URL，帮助区分 DNS / 代理 / 直连问题。

---

## 添加新任务

1. 新增可执行脚本 `tasks/foo.sh`（成功退出 0）
2. `ENABLED_TASKS="lingxi foo"`
3. 脚本内自行读配置；建议 `source` `lib/common.sh` 复用日志与延迟

---

## 目录

```text
.
├── start.sh                 # 启动器
├── tasks/
│   ├── lingxi.sh
│   └── lingjing.sh
├── lingxi_signin.py
├── lingjing_signin.py
├── start_lingjing_chrome.sh # 灵境 Chrome 调试辅助
├── config.env.example
├── config.env               # 本地配置（勿提交密钥）
├── tokens.txt               # 凭据（勿提交）
├── lib/common.sh
├── diagnose_network.sh
├── logs/
└── .state/ / .secrets/
```

---

## 兼容性说明

`config.env.example` 里可能仍保留 `Duck` / `Sakura` 等历史字段，但当前仓库 **没有** `tasks/duck.sh` / `tasks/sakura.sh`。写进 `ENABLED_TASKS` 会报找不到脚本。

---

## 使用边界

仅用于你本人账号的合法签到；妥善保管 Cookie / Token；勿在不可信环境明文分发凭据。
