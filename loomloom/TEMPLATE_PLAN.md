# LoomLoom TemplatePlan：Vedic Astro Skills 开源版安装与启动助手

## 目标

让 LoomLoom 用户触达完整的 Vedic Astro Skills 开源套件，而不是要求用户上传
`structured_data.md`。模板的职责是收集最少的环境信息，并返回 GitHub 安装桥、
安装后的首个提示词和故障处理路径。

## 一行输入代表什么

一行代表一次“为一个 Agent 用户生成安装/启动指引”的请求，不代表一次命盘分析。

## 用户输入

- Agent：Codex / Claude Code / Antigravity
- 操作系统：macOS/Linux / Windows
- 用户目标：例如“我想从出生信息开始排盘”或“我已经安装，想继续分析”

## 固定处理步骤

一个文本生成步骤，固定要求：

1. 明确 LoomLoom 只提供引导，排盘在用户 Agent 环境运行；
2. 给出上游 GitHub 链接；
3. 根据 Agent 和操作系统给出对应安装方式；
4. 安装后只让用户输入出生日期、时间和地点，不要求手工创建 `structured_data.md`；
5. 保留 AGPL-3.0 与上游 prompt 商业限制提示；
6. 不声称 LoomLoom 已经执行排盘，不把出生信息发送到其他服务。

## 输出

一份中文安装与启动说明，包含：

- 适用环境；
- 一键安装命令或 GitHub 入口；
- 安装完成后的第一条提示词；
- 已安装/失败时的下一步；
- 版权与隐私边界。

## 当前平台边界

LoomLoom TemplateSpec 的公开 execution unit 只有文本、图片和视频生成；不能运行
上游 Python 排盘脚本。因此该模板是“安装桥/引导器”，不是在线命盘执行器。

## 确认门

- 本计划确认：仅确认产品结构，不创建远端模板。
- 创建模板：需要单独确认。
- 试运行：需要单独的费用预估与执行确认。
- Market 发布：需要单独确认，且必须先有一次成功运行。

## 发布前提

- 已创建公开 GitHub 仓库 `CNWU16/vedic-astro-loomloom-bridge`，README 和模板文案使用其固定入口；
- 安装桥默认固定到已审计的开源提交，并只安装 8 个标准 Skill，不包含 Pro；
- macOS/Linux 完成安装与 `SAV=337` 检查，Windows 在 PowerShell 环境完成等价测试；
- 远端 TemplateSpec 创建前再次确认；创建后试运行需先展示费用并单独确认；
- 提交收费 Market 审核前，取得上游版权方对商业使用的书面授权。
