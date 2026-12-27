# Reframe × PowerToys：本地行话改写

在 Windows 上照常用微软拼音打字。选中一段口语化的文字，按 **`Ctrl + Alt + J`**，让本机的 **Ollama** 模型把它改写成更专业、凝练的表达。

这是一个非官方的 **PowerToys Advanced Paste + 本地模型 + 精简 Reframe 提示词** 配置方案，不是微软或 Cursor 的官方项目。

## 效果

| 原话（口语） | 改写后（实测） |
|---|---|
| 我们这个项目现在太乱了，大家各做各的，信息也对不上，老是返工。 | 项目当前缺乏协同，职责分散，信息断层，导致频繁返工。 |
| 这个功能就是我先点一下按钮，它就在后台慢慢处理，等弄完了再弹个提示告诉我。 | 该功能为：用户点击按钮后，系统后台异步处理，完成后触发提示通知。 |

更多示例见 [examples/before-after.md](examples/before-after.md)。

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

## 快速开始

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

4. 设为默认提供器。完成下一步的自定义动作后，可运行 [scripts/Test-Reframe.ps1](scripts/Test-Reframe.ps1) 验证配置。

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

### 4. 使用

1. 正常用微软拼音打字，选中想改写的文字。
2. 按 **`Ctrl + Alt + J`**。
3. 等预览出现，点 **Paste** 确认替换；不满意可关闭预览或替换后按 `Ctrl + Z`。

测试机上冷启动第一次约 19 秒，模型热起来后约 0.7–0.8 秒。其他显卡、显存是否充足、是否首次加载模型都会影响时间。

也可以按 `Win + Shift + V` 打开 Advanced Paste 窗口，然后点 **Reframe 行话改写**。

## 仓库内容

```text
.
├── README.md
├── LICENSE
├── THIRD_PARTY_NOTICES.md
├── prompts/
│   ├── action.zh-CN.txt       # PowerToys 自定义动作提示词
│   └── system.zh-CN.txt       # 本地提供器的系统提示词
├── examples/
│   ├── sample-input.txt       # 一段较长的口语化测试输入
│   └── before-after.md        # 实际改写示例
└── scripts/
    └── Test-Reframe.ps1       # 通过 PowerToys CLI 验证配置
```

### 测试 PowerToys 配置

先完成上面的提供器和自定义动作配置。然后在 PowerShell 中运行：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Test-Reframe.ps1
```

它会用仓库里的长测试文本调用 **PowerToys 自己的 Advanced Paste CLI**，打印耗时与改写结果，不改动你的剪贴板。若你的动作 ID 不是 1，可传入 `-Action`，或在终端运行 `PowerToys.AdvancedPaste.CLI.exe actions list` 查看。

## 提示词设计

提示词故意保持很短：

- **保留原意**：不增加原文没有的事实、数字、承诺或结论；
- **用准确术语替代口语冗余**，但不为显得高级而堆砌黑话；
- **只输出正文**，这样预览结果可直接替换原文；
- 原文已经很专业时只做必要精炼。

完整的可复制文本在 `prompts/` 中。想调整风格（例如“更像邮件”“更口语”“输出英文”），只需编辑 PowerToys 自定义动作里的提示词，不用改代码。

## 故障排查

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
- 本地 4B 模型不是专业编辑，可能改错、漏信息或产生不准确的措辞；请保留预览确认步骤，别盲目替换重要合同、法律或财务文本。
- 本项目仅针对 Windows；不是微软拼音的内核插件，也不修改微软拼音。
- `Reframe` 在上游是一种长报告式技能（8–12 个术语、类比、来源链接）。本仓库只借用其“把口语描述升级为专业表述”的思路，把它压缩成适合输入后即时替换的短提示词，不执行原版完整研究流程，也不联网查证引用。

## 许可证与致谢

本仓库原创的文档、提示词和脚本采用 [MIT License](LICENSE)。
第三方项目与上游灵感来源见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。PowerToys 和 Ollama 等程序没有被打包进本仓库；`Reframe` 原版技能文件也没有被复制进本仓库。
