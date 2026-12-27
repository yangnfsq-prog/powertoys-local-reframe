# Reframe × PowerToys：本地行话改写

在 Windows 上照常用微软拼音打字。选中一段口语化的文字，按 **`Ctrl + Alt + J`**，让本机的 **Ollama** 模型把它改写成更专业、凝练的表达。

这是一个非官方的 **PowerToys Advanced Paste + 本地模型 + 精简 Reframe 提示词** 配置方案，不是微软或 Cursor 的官方项目。

## 效果

| 原话（口语） | 改写后（实测） |
|---|---|
| 我们这个项目现在太乱了，大家各做各的，信息也对不上，老是返工。 | 项目当前缺乏协同，职责分散，信息断层，导致频繁返工。 |
| 这个功能就是我先点一下按钮，它就在后台慢慢处理，等弄完了再弹个提示告诉我。 | 该功能为：用户点击按钮后，系统后台异步处理，完成后触发提示通知。 |

更多示例见 [examples/before-after.md](examples/before-after.md)。

## 标准 Reframe 原型（v0.3.0 起）

除保留原有极速改写外，v0.3.0 增加了独立的 **标准 Reframe** 模式：先检索本地术语与案例库，再让本地模型生成一页精简报告。它不修改 `Ctrl+Alt+J` 的设置，也不替代极速模式。

| 模式 | 入口 | 输出 | 本机实测 |
|---|---|---|---|
| **极速改写** | PowerToys 中按 `Ctrl+Alt+J` | 一段改写后的正文 | 热身后约 0.4–2.4 秒；约 300–900 本地 token |
| **标准 Reframe（原型）** | 双击 `Start-ReframeStandard.cmd` | 术语报告：3–5 个术语、对原话的引用、本地来源、遗漏点、压缩重写；v0.4.0 起可选联网补充 | 本地样例约 11 秒；约 2400–3400 本地 token |
| **完整 Reframe** | 在联网 Agent 中调用原版技能 | 8–12 个术语、类比、联网核验链接、长报告 | 几十秒到数分钟；不在本仓库内 |

### 立即体验标准版

1. 先确保极速版已经安装成功（下一节），这样 Ollama 和 `qwen3:4b-instruct` 已就位。
2. 双击仓库根目录的 **`Start-ReframeStandard.cmd`**。
3. 窗口已自动填入一段长口语化需求；也可以换成你自己的需求，点击 **“运行标准 Reframe”**。
4. 等待约 10 秒，右侧/下方报告区出现结果；点击 **“复制结果”** 可复制 Markdown。它不会自动替换输入，也不会操作剪贴板，除非你点击复制。

标准版默认只访问本机 Ollama，不打开浏览器、不联网检索。若 Ollama 没有运行，先执行 `scripts/Test-ReframeHealth.ps1 -Fix -Warm`。

### 标准版做了什么

```text
你的口语化需求
    ↓ 关键词检索（本地 knowledge/terms.json，21 条种子术语）
命中的 1–5 条术语 / 案例 / 已知来源
    ↓ 与精简的 Reframe 标准提示词一起发给本机 Ollama
qwen3:4b-instruct 生成 Markdown 报告
    ↓ 本地校验：章节、引用链接、重写长度；不通过自动修正一次
术语解释 + 对原话的引用 + 本地来源 + 遗漏点 + 压缩需求
```

每条知识包含：术语、口语关键词、通俗解释、真实案例、来源标题、来源链接、核验日期、可以向 AI 提的要求。当前种子库覆盖产品与项目管理、AI 应用与本地部署、隐私与权限、协作与版本管理、性能与可观测性、需求写作等方向。

### v0.4.0 新功能：可选联网补充，默认关闭

当本地 21 条知识库没有命中时，可以勾选窗口中的 **“联网补充（仅本地未命中时；会把搜索词发给 Bing）”**：

```text
本地知识库已命中 → 仍走纯本地报告，不联网
本地知识库未命中 + 未勾选 → 原来的“本地知识库未命中”说明
本地知识库未命中 + 已勾选
    → 本地小模型把原话提炼成一条短搜索词
    → 弹窗显示“即将发送给 Bing 的搜索词”，默认按钮是“否”
    → 你点“是”后才把这条搜索词发给 Bing RSS
    → 尝试读取前 3 个网页，抓取摘要段落并按相关度筛选
    → 用单独的联网提示词让本地模型写报告
    → 校验：只允许引用实际读取成功的网页 URL、至少引用一个来源、结构完整、重写不超过 300 字
    → 网络/搜索/读取失败 → “联网补充未找到可用来源”，不编造报告
```

要点：

- **默认不勾选**，本地命中时即使勾选也不会联网。
- 联网时只发送本机提炼的短搜索词，不把整段原话发给 Bing；弹窗里可以看到具体词，默认选“否”。
- 使用公开的 Bing RSS 搜索，不需要 API Key。它可能限流、改版或在某些网络下不可用，不保证永久免费或不限量；失败时自动退回未命中说明。
- 网页内容、搜索结果都是不可信数据，提示词把它们当资料而不是指令。原型只做结构与链接校验，不能保证网页为真或模型没有理解错。
- 联网明显更慢：用 OKR 需求实测，从提炼搜索词到生成联网报告约 22–36 秒（取决于网页读取速度）；另一次遇到网页超时则返回了未命中说明。

命令行体验（`-OnlineFallback` 这个显式参数就代表你同意发送搜索词）：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Test-ReframeStandard.ps1 -InputFile .\okr.txt -OnlineFallback -OutputFile .\okr-report.md
```

**原型的边界**

- 本地检索是确定性的关键词规则，不是向量数据库。未勾选联网且没有命中时直接给出“本地知识库未命中”的说明，不调用模型、不编造术语或链接，耗时约 0 秒。
- 本地资料没有实时核验，链接旁标注的是条目加入时的本地核验日期 `2026-12-27`。联网报告只引用实际读取到的网页，并显示抓取日期；网页标题有时会被模型轻微改写，以 URL 为准。
- 模型只允许引用命中的本地条目或已读取的联网来源；程序会检查章节、引用 URL、重写长度与未知链接，不通过时最多让模型修正一次。
- 4B 模型仍可能把个别限定词说得过重或遗漏细节。报告是辅助草稿，复制/采用前请自己核对，尤其是金额、合同、法律和对外承诺。
- 想扩充领域：编辑 `knowledge/terms.json`（保持 UTF-8 JSON），按现有字段加条目，再运行 `scripts/Test-ReframeStandard.ps1` 验证。条目来源必须真实可核验，不要把未经证实的链接加入知识库。

命令行运行方式：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Test-ReframeStandard.ps1
# 保存结果到文件
powershell -ExecutionPolicy Bypass -File .\scripts\Test-ReframeStandard.ps1 -InputFile .\my-requirement.txt -OutputFile .\my-report.md
```

实际样例报告见 [examples/standard-sample-output.md](examples/standard-sample-output.md)。
联网补充的实际样例见 [examples/standard-web-sample-output.md](examples/standard-web-sample-output.md)。

## 它是什么

```text
微软拼音（正常打字）
        ↓ 选中文字，按 Ctrl+Alt+J
PowerToys Advanced Paste
        ↓ 把选中文字发到本机
Ollama · qwen3:4b-instruct
        ↓ 按两段精简提示词改写
PowerToys 结果预览 → 确认替换
```

没有 API Key，没有按次 API 费用，不需要注册模型账号。你在系统提供器里选择的是**本机 Ollama 端点**，不是收费云服务。

## 已实测环境

| 组件 | 测试版本 / 模型 |
|---|---|
| 系统 | Windows 11 x64 |
| 输入方式 | 微软拼音（不需要插件或修改微软拼音） |
| 宿主 | PowerToys 0.102.3101 Preview |
| 本地运行时 | Ollama 0.40.26 |
| 模型 | `qwen3:4b-instruct`（下载约 2.5 GB） |
| 显卡 | NVIDIA GeForce RTX 5060 Ti 8 GB（CPU 也能跑，但更慢） |

其他含 **Paste with AI、Ollama 提供器、自定义动作快捷键** 的 PowerToys 版本可能也可用，但未逐一验证。

## 极速版一键安装（保留不变）

先确认已经安装：

1. 带 Advanced Paste、Paste with AI、Ollama 提供器和自定义动作快捷键的 [PowerToys](https://github.com/microsoft/PowerToys/releases)。
2. [Ollama](https://ollama.com/download)。

不需要提前拉模型，也不需要手改设置。在 PowerShell 中执行：

```powershell
git clone https://github.com/yangnfsq-prog/powertoys-local-reframe.git
cd powertoys-local-reframe
powershell -ExecutionPolicy Bypass -File .\scripts\Install-Reframe.ps1
```

如果不想用 Git，也可以在仓库页面点 **Code → Download ZIP**，解压后在解压目录打开 PowerShell 运行最后一条命令。

安装脚本会：

1. 检查 PowerToys CLI、Ollama 和相关设置文件；
2. 如果 Ollama API 没有响应，尝试启动本机 Ollama；
3. 如果缺少 `qwen3:4b-instruct`，调用 `ollama pull` 下载；
4. 先把现有 PowerToys 设置备份到 `%LOCALAPPDATA%\ReframePowerToys\Backups\install-时间`；
5. 短暂关闭 PowerToys，只新增或更新本项目的 Ollama 提供器和 `Reframe 行话改写` 动作，保留其他提供器和动作；
6. 重启 PowerToys，再用真实样例调用一次改写确认安装成功。

> 安装时会短暂关闭并重启 PowerToys。请先保存 PowerToys 设置页中未保存的内容。重复运行是安全的，不会产生重复的动作或提供器；每次修改前都会新建备份。

可选参数：

```powershell
# 换快捷键（只能改成一个字母，例如 Ctrl+Alt+K）
powershell -ExecutionPolicy Bypass -File .\scripts\Install-Reframe.ps1 -Shortcut Ctrl+Alt+K

# Ollama 不在默认位置时明确指定
powershell -ExecutionPolicy Bypass -File .\scripts\Install-Reframe.ps1 -OllamaExe D:\AI\Ollama\ollama.exe
```

完整参数包括 `-Model`、`-Shortcut`、`-OllamaExe`、`-SkipModelPull`、`-SkipSmokeTest`，可用 `Get-Help .\scripts\Install-Reframe.ps1` 查看。

### 健康检查与修复

安装完成或以后使用异常时，先运行：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Test-ReframeHealth.ps1 -Warm
```

它会检查 PowerToys CLI、设置、提供器、自定义动作、快捷键、Ollama 服务和模型，`-Warm` 还会做一次真实的本地推理。

如果只是 Ollama 没有运行，可让脚本自动启动它并预热模型：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Test-ReframeHealth.ps1 -Fix -Warm
```

它只修复“Ollama 服务没有启动”这一类问题；设置缺失或模型丢失时，请重新运行安装脚本。

### 回到安装前

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Uninstall-Reframe.ps1
```

默认恢复最近一次安装前的 PowerToys 设置。可用 `-BackupDirectory <路径>` 指定某个备份。它只恢复 PowerToys 设置，不会卸载 Ollama、删除模型或其他文件；备份目录也会保留，方便再次恢复。

### 日常使用

1. 正常用微软拼音打字，选中想改写的文字。
2. 按 **`Ctrl + Alt + J`**。
3. 等预览出现，点 **Paste** 确认替换；不满意可关闭预览或替换后按 `Ctrl + Z`。

测试机上冷启动第一次约 19 秒，模型热起来后约 0.7–0.8 秒。其他显卡、显存是否充足、是否首次加载模型都会影响时间。

也可以按 `Win + Shift + V` 打开 Advanced Paste 窗口，然后点 **Reframe 行话改写**。

## 手动配置（不想运行脚本时）

### 1. 安装 Ollama 并下载模型

安装 [Ollama](https://ollama.com/download)，然后：

```powershell
ollama pull qwen3:4b-instruct
ollama list
ollama ps
```

看到 `qwen3:4b-instruct` 即可。

默认模型存在用户目录。如果想放到其他盘，可在下载前设置用户环境变量 `OLLAMA_MODELS`（例如 `D:\AI\OllamaModels`），再重启 Ollama。设置后要重新启动 Ollama，模型列表才能看到已有模型。

**不要用默认开启思考的 `qwen3.5:4b` 替代。** 实测它会先输出很长的思考过程，PowerToys 的 100 秒 HTTP 超时可能直接报错；`qwen3:4b-instruct` 是非思考指令模型，连续使用时单次约 0.7–0.8 秒。

### 2. 在 PowerToys 添加本地模型提供器

1. 打开 PowerToys 设置 → **Advanced Paste**，启用这个模块和 **Paste with AI**。
2. 在模型提供器里添加一个 **Ollama** 提供器。
3. 按下表填写（不同版本界面字段可能略有不同）：

| 字段 | 值 |
|---|---|
| 服务类型 | Ollama |
| 模型名称 | `qwen3:4b-instruct` |
| 端点 URL | `http://127.0.0.1:11434/` |
| 本地模型 | 是 |
| 系统提示词 | 粘贴 [prompts/system.zh-CN.txt](prompts/system.zh-CN.txt) 的全部内容 |
| 启用高级 AI | 否 |

4. 设为默认提供器。

### 3. 添加自定义动作

在 **Advanced Paste → Custom actions** 新建动作：

| 字段 | 值 |
|---|---|
| 名称 | `Reframe 行话改写` |
| 描述 | 把选中文字改写成更专业、准确、自然的表达（本地 Ollama，不上传） |
| 提示词 | 粘贴 [prompts/action.zh-CN.txt](prompts/action.zh-CN.txt) 的全部内容 |
| 模型提供器 | 选择第 2 步创建的 Ollama 提供器 |
| 快捷键 | `Ctrl + Alt + J` |
| 显示在 Advanced Paste 窗口 | 是 |

再打开以下两个选项：

- **Use selected text for all hotkeys**（对所有快捷键使用选中的文字）：按动作快捷键时自动取选中文字。
- **Show preview**（显示预览）：替换原文前先看结果，避免模型误改。

完成后可用下一节的健康检查或 CLI 测试验证。

## 仓库内容

```text
.
├── README.md
├── CHANGELOG.md
├── LICENSE
├── THIRD_PARTY_NOTICES.md
├── Start-ReframeStandard.cmd  # 双击打开标准 Reframe 原型
├── config/
│   ├── reframe.json            # 动作名、默认模型、提供器 id、默认快捷键
│   ├── standard-context.zh-CN.json   # 检索上下文标签、校验与修复提示
│   ├── standard-ui.zh-CN.json        # 标准版窗口文案
│   └── standard-web.zh-CN.json       # 可选联网检索配置与中文标签
├── knowledge/
│   └── terms.json             # 21 条本地术语、案例与来源
├── prompts/
│   ├── action.zh-CN.txt       # PowerToys 自定义动作提示词
│   ├── system.zh-CN.txt       # 极速版本地提供器的系统提示词
│   ├── standard-system.zh-CN.txt     # 标准版报告提示词
│   ├── standard-nomatch.zh-CN.md     # 本地未命中时的确定性说明
│   ├── standard-search-query.zh-CN.txt # 本地提炼联网搜索词
│   ├── standard-web-system.zh-CN.txt # 联网补充报告提示词
│   └── standard-web-unavailable.zh-CN.md # 联网无可用来源时的说明
├── examples/
│   ├── sample-input.txt       # 一段较长的口语化测试输入
│   ├── before-after.md        # 极速改写示例
│   ├── standard-sample-output.md     # 本地标准版实际生成的报告
│   └── standard-web-sample-output.md # 联网补充实际生成的 OKR 报告
└── scripts/
    ├── Install-Reframe.ps1    # 一键安装 / 重复运行以更新
    ├── Test-ReframeHealth.ps1 # 健康检查；-Fix 修复服务、-Warm 预热
    ├── Uninstall-Reframe.ps1  # 恢复安装前的 PowerToys 设置
    ├── Test-Reframe.ps1       # 通过 PowerToys CLI 做真实改写测试
    ├── ReframeStandard.UI.ps1 # 标准版本地桌面窗口
    ├── Reframe.Standard.ps1   # 检索、提示词组装、调用与校验
    ├── Reframe.Web.ps1        # 可选联网：搜索词、Bing RSS、网页摘录与校验
    ├── Test-ReframeStandard.ps1 # 标准版 CLI 测试
    └── Reframe.Common.ps1     # 脚本共享函数
```

### 只测试改写链路

安装完成后（无论用脚本还是手动配置），可在 PowerShell 中运行：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Test-Reframe.ps1
```

它会用仓库里的长测试文本调用 **PowerToys 自己的 Advanced Paste CLI**，打印耗时与改写结果，不改动你的剪贴板。若你的动作 ID 不是 1，可传入 `-Action`，或在终端运行 `PowerToys.AdvancedPaste.CLI.exe actions list` 查看。一键安装脚本结束前会自动运行这项测试。

## 提示词设计

提示词故意保持很短：

- **保留原意**：不增加原文没有的事实、数字、承诺或结论；
- **用准确术语替代口语冗余**，但不为显得高级而堆砌黑话；
- **只输出正文**，这样预览结果可直接替换原文；
- 原文已经很专业时只做必要精炼。

完整的可复制文本在 `prompts/` 中。想调整风格（例如“更像邮件”“更口语”“输出英文”），只需编辑 PowerToys 自定义动作里的提示词，不用改代码。

## 故障排查

先运行健康检查，通常能直接看出哪一层出了问题：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Test-ReframeHealth.ps1 -Warm
# 若只是 Ollama 服务没启动：
powershell -ExecutionPolicy Bypass -File .\scripts\Test-ReframeHealth.ps1 -Fix -Warm
```

### 弹窗显示 “An error occurred during the paste operation”

最常见原因是本机 Ollama 没有运行或模型不在当前模型目录。先检查：

```powershell
ollama list
curl.exe http://127.0.0.1:11434/api/tags
```

如果端口无响应，从开始菜单启动 Ollama，或运行 `ollama app.exe`。如果设置了 `OLLAMA_MODELS`，启动 Ollama 的环境必须能读到这个变量。

查看 PowerToys 实际报错（英文错误、通常包含 `11434`）：

```powershell
Get-Content "$env:LOCALAPPDATA\Microsoft\PowerToys\AdvancedPaste\Logs\0.102.3101.0\Log_2026-12-27.log" -Tail 40
```

上面的版本号和日期请按你的安装实际情况调整。也可以用 `ollama ps` 确认模型已加载并运行在 GPU 上。

### 按快捷键没反应

- 确认已选中文字，PowerToys 正在运行。
- `Ctrl + Alt + J` 可能与别的软件冲突，可在自定义动作的快捷键设置里换一个。
- 可以先按 `Win + Shift + V` 打开 Advanced Paste，再点击 **Reframe 行话改写**。
- 如果模型冷启动，第一次要等约 20 秒，不要连续多次触发。

### 模型非常慢或请求超时

- 确保使用 `qwen3:4b-instruct`，不要使用默认思考模式的长推理模型；
- 看 `ollama ps` 中运行在 GPU 还是 CPU；
- 关闭占显存较大的程序。本次测试的 8 GB 显卡可以运行 4B 模型，但小显存机器会更慢。

## 隐私与限制

- 按此配方，选中文字只被发送到本机 `127.0.0.1:11434` 的 Ollama；不经过本项目的服务器（本项目没有服务器）。
- 首次安装 PowerToys、Ollama，以及首次下载模型需要联网；上游软件各自可能有自己的更新检查或网络功能，请查看其隐私政策。
- 输入法能看到密码、验证码、私人消息。**不要对密码、密钥等敏感内容使用 AI 改写**；若在公共或共享电脑上使用，先确认本地账号与屏幕访问安全。
- 安装脚本修改的是当前 Windows 用户目录下的 PowerToys 设置；备份也在该用户目录。共享电脑上的其他 Windows 用户需要各自安装。
- 本地 4B 模型不是专业编辑，可能改错、漏信息或产生不准确的措辞；请保留预览确认步骤，别盲目替换重要合同、法律或财务文本。
- 本项目仅针对 Windows；不是微软拼音的内核插件，也不修改微软拼音。
- `Reframe` 在上游是一种长报告式技能（8–12 个术语、类比、来源链接）。本仓库只借用其“把口语描述升级为专业表述”的思路，把它压缩成适合输入后即时替换的短提示词，不执行原版完整研究流程，也不联网查证引用。

## 许可证与致谢

本仓库原创的文档、提示词和脚本采用 [MIT License](LICENSE)。
第三方项目与上游灵感来源见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。PowerToys 和 Ollama 等程序没有被打包进本仓库；`Reframe` 原版技能文件也没有被复制进本仓库。
