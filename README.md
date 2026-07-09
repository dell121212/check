# 签到启动器

这个仓库是一个基于 `bash + python` 的签到任务启动器。`start.sh` 负责串行调度 `tasks/` 目录下的任务脚本，并统一处理日志、随机延迟、单日限次和桌面通知。

当前仓库里实际存在的任务只有：

- `lingxi` -> [tasks/lingxi.sh](/home/chenkai/文档/签到/tasks/lingxi.sh)

## 功能概览

- 统一入口：通过 [start.sh](/home/chenkai/文档/签到/start.sh) 顺序执行签到任务
- 单日限次：`START_ONCE_PER_DAY=1` 时，同一天只会启动一次
- 并发保护：使用 `.state/start.lock` 防止重复运行
- 日志落盘：默认写入 `logs/sign.log`
- 可配置随机等待：支持启动抖动、任务前延迟、任务间隔
- 可选桌面通知：系统存在 `notify-send` 时可弹出通知
- 网络诊断：提供 [diagnose_network.sh](/home/chenkai/文档/签到/diagnose_network.sh)

## 目录结构

```text
.
├── start.sh                # 启动器入口
├── tasks/
│   └── lingxi.sh           # 灵汐签到任务包装脚本
├── lingxi_signin.py        # 灵汐签到实现
├── config.env.example      # 配置示例
├── config.env              # 本地实际配置
├── tokens.txt              # 签到 token 集中管理
├── lib/common.sh           # 日志、通知、延迟等公共函数
├── logs/                   # 运行日志
└── .state/                 # 锁文件和每日状态
```

## 依赖

基础依赖：

- `bash`
- `python3`
- `curl`
- `flock`

Python 依赖：

```bash
python3 -m pip install requests cryptography
```

可选依赖：

- `notify-send`：桌面通知
- `nslookup` / `dig` / `host`：网络诊断时提供更多信息
- `shellcheck`：Shell 脚本静态检查工具

## 快速开始

1. 准备配置文件：

```bash
cp config.env.example config.env
```

2. 编辑 `config.env`，至少确认以下字段：

```bash
ENABLED_TASKS="lingxi"
```

3. 编辑 `tokens.txt`，填写灵汐签到 token：

```bash
LINGXI_TOKEN="你的 token"
```

4. 运行：

```bash
./start.sh
```

如果 `config.env` 不存在，启动器会先复制 `config.env.example`，然后退出，等你补完配置后再运行一次。

## 凭据集中管理

真实 token、cookie 统一放在 [tokens.txt](/home/chenkai/文档/签到/tokens.txt)，不要再写进 [config.env](/home/chenkai/文档/签到/config.env)。

当前文件里集中管理这些字段：

```bash
DUCK_COOKIE="你的 cookie"
LINGXI_TOKEN="你的 token"
SAKURA_TOKEN="你的 token"
```

当前实际启用的任务只有 `lingxi`，所以日常只需要维护 `LINGXI_TOKEN`。

[start.sh](/home/chenkai/文档/签到/start.sh) 和 [tasks/lingxi.sh](/home/chenkai/文档/签到/tasks/lingxi.sh) 都会先读取 `config.env`，再读取 `tokens.txt`。如果两个文件里出现同名变量，`tokens.txt` 会覆盖前面的值。

默认凭据文件路径是：

```bash
tokens.txt
```

需要临时指定其他凭据文件时，可以使用：

```bash
TOKEN_FILE=/path/to/tokens.txt ./start.sh
```

## 启动器配置

常用启动器配置项：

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

说明：

- `ENABLED_TASKS`：按顺序执行的任务列表，空格分隔
- `START_ONCE_PER_DAY=1`：按本地日期限制每日只启动一次
- `LOG_FILE`：支持相对路径和绝对路径
- 各类 `*_SECONDS`：用于模拟人工操作节奏

## 灵汐任务

灵汐任务由 [tasks/lingxi.sh](/home/chenkai/文档/签到/tasks/lingxi.sh) 调用 [lingxi_signin.py](/home/chenkai/文档/签到/lingxi_signin.py) 完成。

核心配置项：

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

灵汐 token 单独放在 [tokens.txt](/home/chenkai/文档/签到/tokens.txt)：

```bash
LINGXI_TOKEN="你的 token"
```

行为说明：

- 支持 `GET` / `POST`
- `LINGXI_PAYLOAD_JSON` 可用于传入请求体
- `LINGXI_ENCRYPT_REQUEST=1` 时，会按脚本内逻辑加密请求体
- 响应头带 `x-encrypted: true` 时，会自动解密响应内容
- 返回包含 `已签到`、`今日已签到`、`already` 等内容时，会按成功处理
- `LINGXI_BYPASS_PROXY=1` 时，任务会绕过系统代理直连

## 日志与状态文件

- 日志文件默认在 [logs/sign.log](/home/chenkai/文档/签到/logs/sign.log)
- 启动锁文件在 `.state/start.lock`
- 每日运行状态默认记录在 `.state/last_start_date`

如果任务没有按预期执行，优先查看日志里的 `ERROR` 和 `WARN` 行。

## 网络诊断

排查 DNS、代理和直连问题：

```bash
./diagnose_network.sh
```

默认会探测：

- `DUCK_CHECKIN_URL`
- `LINGXI_CHECKIN_URL`

也可以手动传入目标地址：

```bash
./diagnose_network.sh https://www.lingxisuxie.com/api/check-in
```

## 脚本检查

基础语法检查：

```bash
bash -n start.sh
bash -n tasks/lingxi.sh
bash -n diagnose_network.sh
bash -n lib/common.sh
python3 -m py_compile lingxi_signin.py
```

如果系统已安装 `shellcheck`，可以进一步检查 Shell 脚本的潜在问题：

```bash
shellcheck start.sh tasks/lingxi.sh diagnose_network.sh lib/common.sh
```

## 添加新任务

1. 在 `tasks/` 下新增可执行脚本，例如 `tasks/foo.sh`
2. 在 `config.env` 中加入：

```bash
ENABLED_TASKS="lingxi foo"
```

3. 启动器会按配置顺序依次执行

任务脚本约定：

- 成功返回 `0`
- 失败返回非 `0`
- 自己负责读取必要配置
- 建议复用 [lib/common.sh](/home/chenkai/文档/签到/lib/common.sh) 中的日志和延迟函数

## 兼容性说明

[config.env.example](/home/chenkai/文档/签到/config.env.example) 里还保留了一些 `Duck` / `Sakura` 历史配置字段，但当前仓库并没有对应的 `tasks/duck.sh` 或 `tasks/sakura.sh`。如果直接启用这些任务名，启动器会报找不到脚本。
