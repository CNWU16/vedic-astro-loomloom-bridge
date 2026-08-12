# Vedic Astro Skills × LoomLoom 引导桥

这个项目不是把 Vedic Astro Skills 的 Python 排盘引擎伪装成 LoomLoom 的文本模板。
它解决的是一个更实际的问题：让 LoomLoom 用户从发现入口跳到 GitHub，安装完整的
开源印占 Skill 套件，然后直接用出生信息开始排盘。

## 真实用户路径

```text
LoomLoom 引导模板
  → GitHub 安装桥
  → 本地安装 8 个 Vedic Skill + Codex 补丁
  → 自动搭建 Python 3.10~3.13 计算环境
  → check_env.py 验证 SAV=337
  → 用户说“帮我排盘，出生日期、时间、地点”
  → calculator 生成 structured_data.md
  → reader / core / career / love 等 Skill 继续工作
```

LoomLoom 只负责入口和引导；排盘、星历、Dasha、SAV、分盘和报告文件仍在用户的
Agent 环境中运行。这避免让模型凭空计算星盘，也避免要求普通用户先手工准备
`structured_data.md`。

## 安装桥

### macOS / Linux

本项目的公开 GitHub 仓库是
[CNWU16/vedic-astro-loomloom-bridge](https://github.com/CNWU16/vedic-astro-loomloom-bridge)。
LoomLoom 描述中可以使用下面的入口：

```bash
curl -fsSL https://raw.githubusercontent.com/CNWU16/vedic-astro-loomloom-bridge/main/scripts/install-loomloom-bridge.sh \
  | bash -s -- --agent codex
```

该仓库是 Public，目的是让其他用户能够读取安装桥；安装桥本身不会读取或发送
用户的出生资料。执行前建议先打开仓库审阅脚本，并确认本机使用的是自己的 Agent
目录。

本地测试：

```bash
bash scripts/install-loomloom-bridge.sh --agent codex --dry-run
```

### Windows PowerShell

```powershell
irm https://raw.githubusercontent.com/CNWU16/vedic-astro-loomloom-bridge/main/scripts/install-loomloom-bridge.ps1 \
  | iex
```

更安全的审阅方式是先下载脚本，再执行：

```powershell
irm https://raw.githubusercontent.com/CNWU16/vedic-astro-loomloom-bridge/main/scripts/install-loomloom-bridge.ps1 \
  -OutFile .\install-loomloom-bridge.ps1
.\install-loomloom-bridge.ps1 -Agent codex -DryRun
```

安装器默认从 [CNWU16/vedic-astro-skills](https://github.com/CNWU16/vedic-astro-skills)
的已审计开源提交 `b901349876a6721e41ee03191b54d6fb3394615f` 获取源码；可以用
`--ref` / `-Ref` 切换到其他 branch、tag 或 commit。安装器只安装上游开源版的 8 个
Skill，不包含 `vedic-core-pro`。Codex 安装会额外
安装 `codex-patch`，如果目标已有 `AGENTS.md`，只追加带标记的 Vedic 路由区块，不覆盖
原文件。

当前依赖分发需要 Python 3.10~3.13。若兼容解释器没有加入 `PATH`，macOS/Linux 可通过
`VEDIC_PYTHON=/absolute/path/to/python3.12` 指定；Windows 可设置同名环境变量后执行安装器。

## LoomLoom 引导模板

本地草案在 [`loomloom/vedic-astro-onboarding.json`](loomloom/vedic-astro-onboarding.json)。
它接受 Agent、操作系统和用户目标，生成一份明确的安装/启动指引。它不执行排盘，
也不要求用户上传中间数据。

这个公开仓库只承载安装桥和引导草案；创建远端 LoomLoom 模板、试运行和提交 Market
审核仍是独立的确认点，本项目当前不自动执行。

## 版权和商用边界

安装桥只拉取上游仓库，不复制上游 Skill 内容。上游仓库的代码采用 AGPL-3.0，
`SKILL.md`、prompt 和 resources 另有商业使用限制。若在 LoomLoom Market 上提供
收费服务，需要先取得版权方书面授权，并在公开描述中保留上游项目链接和许可证说明。
