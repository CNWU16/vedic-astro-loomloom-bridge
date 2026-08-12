#!/usr/bin/env bash
set -Eeuo pipefail

# Vedic Astro Skills × LoomLoom onboarding bridge
#
# This installer fetches the upstream open-source repository and installs the
# complete Agent-facing Skill suite. It intentionally does not copy the
# repository into a LoomLoom template or ask a text model to calculate charts.

repo_url="${VEDIC_ASTRO_REPO_URL:-https://github.com/CNWU16/vedic-astro-skills.git}"
ref_name="${VEDIC_ASTRO_REF:-b901349876a6721e41ee03191b54d6fb3394615f}"
agent_name="${VEDIC_AGENT:-auto}"
skill_root="${VEDIC_SKILL_ROOT:-}"
dry_run=0
skip_python=0
skip_patch=0
force=0
temp_root=""
skill_names=(
  vedic-calculator
  vedic-career
  vedic-core
  vedic-love
  vedic-prashna
  vedic-reader
  vedic-rectifier
  vedic-synastry
)

usage() {
  cat <<'EOF'
Vedic Astro Skills × LoomLoom onboarding bridge

Usage:
  install-loomloom-bridge.sh [options]

Options:
  --agent <codex|claude|antigravity|auto>
                            Target Agent (default: auto)
  --skill-root <path>      Parent skills directory for antigravity or a custom Agent
  --ref <branch-tag-sha>   Upstream git ref (default: audited open-source commit)
  --skip-python            Install Skill files only; do not create/check the calculator venv
  --skip-patch             For Codex, do not install the codex-patch execution rules
  --force                  Replace existing Vedic Skill directories after confirmation
  --dry-run                Show the planned paths without writing or installing packages
  -h, --help               Show this help

Environment overrides:
  VEDIC_ASTRO_REPO_URL, VEDIC_ASTRO_REF, VEDIC_AGENT, VEDIC_SKILL_ROOT,
  VEDIC_PYTHON (Python 3.10~3.13 command or absolute path)
EOF
}

die() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 1
}

note() { printf 'INFO: %s\n' "$1"; }
warn() { printf 'WARN: %s\n' "$1" >&2; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --agent)
      agent_name="${2:-}"
      [[ -n "$agent_name" ]] || die "--agent requires a value"
      shift 2
      ;;
    --skill-root)
      skill_root="${2:-}"
      [[ -n "$skill_root" ]] || die "--skill-root requires a value"
      shift 2
      ;;
    --ref)
      ref_name="${2:-}"
      [[ -n "$ref_name" ]] || die "--ref requires a value"
      shift 2
      ;;
    --skip-python)
      skip_python=1
      shift
      ;;
    --skip-patch)
      skip_patch=1
      shift
      ;;
    --force)
      force=1
      shift
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
done

home_dir="${HOME:-}"
[[ -n "$home_dir" ]] || die 'HOME is not set'

path_exists() { [[ -e "$1" || -L "$1" ]]; }

cleanup_temp() {
  if [[ -n "${temp_root:-}" && -d "$temp_root" ]]; then
    rm -rf -- "$temp_root"
  fi
}

resolve_agent() {
  case "$agent_name" in
    codex|claude|antigravity) return 0 ;;
    auto)
      if [[ -n "${CODEX_HOME:-}" || -d "$home_dir/.codex" ]]; then
        agent_name=codex
      elif [[ -n "${CLAUDE_HOME:-}" || -d "$home_dir/.claude" ]]; then
        agent_name=claude
      else
        die '无法自动判断 Agent。请显式传 --agent codex、--agent claude 或 --agent antigravity'
      fi
      ;;
    *) die "unsupported agent: $agent_name" ;;
  esac
}

resolve_paths() {
  case "$agent_name" in
    codex)
      if [[ -n "$skill_root" ]]; then
        agent_home="$(dirname -- "$skill_root")"
      else
        agent_home="${CODEX_HOME:-$home_dir/.codex}"
      fi
      skill_root="${skill_root:-$agent_home/skills}"
      ;;
    claude)
      if [[ -n "$skill_root" ]]; then
        agent_home="$(dirname -- "$skill_root")"
      else
        agent_home="${CLAUDE_HOME:-$home_dir/.claude}"
      fi
      skill_root="${skill_root:-$agent_home/skills}"
      ;;
    antigravity)
      skill_root="${skill_root:-${ANTIGRAVITY_SKILL_ROOT:-}}"
      [[ -n "$skill_root" ]] || die 'Antigravity 必须显式传 --skill-root，避免猜错 Agent 配置目录'
      agent_home="$(dirname "$skill_root")"
      ;;
  esac
  [[ "$(basename -- "$skill_root")" == skills ]] || warn "Skill 根目录通常以 /skills 结尾：$skill_root"
}

require_commands() {
  command -v git >/dev/null 2>&1 || die '需要 git 才能获取固定版本的上游仓库'
  command -v find >/dev/null 2>&1 || die '需要 find'
  if [[ "$dry_run" -eq 0 ]]; then
    command -v cp >/dev/null 2>&1 || die '需要 cp'
    command -v mkdir >/dev/null 2>&1 || die '需要 mkdir'
  fi
}

find_supported_python() {
  local candidate major minor
  local candidates=()
  if [[ -n "${VEDIC_PYTHON:-}" ]]; then
    candidates+=("$VEDIC_PYTHON")
  fi
  candidates+=(python3.13 python3.12 python3.11 python3.10 python3 python)
  for candidate in "${candidates[@]}"; do
    command -v "$candidate" >/dev/null 2>&1 || continue
    major="$($candidate -c 'import sys; print(sys.version_info.major)' 2>/dev/null || true)"
    minor="$($candidate -c 'import sys; print(sys.version_info.minor)' 2>/dev/null || true)"
    if [[ "$major" == 3 ]] && [[ "$minor" =~ ^[0-9]+$ ]] && (( minor >= 10 && minor <= 13 )); then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

copy_skill_tree() {
  local source_dir="$1" destination_dir="$2"
  if path_exists "$destination_dir" && [[ "$force" -ne 1 ]]; then
    die "目标已存在：$destination_dir。若确认更新，请重跑并加 --force"
  fi
  if [[ "$dry_run" -eq 1 ]]; then
    note "将安装：$source_dir -> $destination_dir"
    return 0
  fi
  mkdir -p "$(dirname -- "$destination_dir")"
  if path_exists "$destination_dir"; then
    rm -rf -- "$destination_dir"
  fi
  cp -R "$source_dir" "$destination_dir"
}

copy_patch_file() {
  local source_file="$1" destination_file="$2"
  if path_exists "$destination_file"; then
    if cmp -s "$source_file" "$destination_file"; then
      note "已存在且一致：$destination_file"
    elif [[ "$force" -eq 1 ]]; then
      cp "$source_file" "$destination_file"
      note "已更新：$destination_file"
    else
      warn "已存在且内容不同，未覆盖：$destination_file（需要 --force 才会替换）"
    fi
    return 0
  fi
  if [[ "$dry_run" -eq 1 ]]; then
    note "将复制：$source_file -> $destination_file"
    return 0
  fi
  mkdir -p "$(dirname -- "$destination_file")"
  cp "$source_file" "$destination_file"
}

merge_codex_agents() {
  local source_file="$1" destination_file="$2"
  local start_marker='# >>> VEDIC ASTRO SKILLS CODEX PATCH >>>'
  local end_marker='# <<< VEDIC ASTRO SKILLS CODEX PATCH <<<'

  if path_exists "$destination_file" && grep -Fq "$start_marker" "$destination_file" 2>/dev/null; then
    note "Codex AGENTS.md 已包含 Vedic 补丁区块：$destination_file"
    return 0
  fi
  if [[ "$dry_run" -eq 1 ]]; then
    if path_exists "$destination_file"; then
      note "将把 Vedic 路由区块追加到：$destination_file"
    else
      note "将创建：$destination_file"
    fi
    return 0
  fi
  mkdir -p "$(dirname -- "$destination_file")"
  if ! path_exists "$destination_file"; then
    {
      printf '%s\n' "$start_marker"
      cat "$source_file"
      printf '\n%s\n' "$end_marker"
    } > "$destination_file"
    return 0
  fi
  {
    printf '\n%s\n' "$start_marker"
    cat "$source_file"
    printf '\n%s\n' "$end_marker"
  } >> "$destination_file"
  note "已追加 Vedic 路由区块；未覆盖原有 AGENTS.md：$destination_file"
}

install_codex_patch() {
  local source_root="$1"
  [[ "$skip_patch" -eq 1 ]] && { warn '已跳过 Codex 补丁安装（--skip-patch）'; return 0; }
  local patch_root="$source_root/codex-patch"
  [[ -d "$patch_root" ]] || die '上游仓库缺少 codex-patch，无法提供完整 Codex 执行护栏'
  merge_codex_agents "$patch_root/AGENTS.md" "$agent_home/AGENTS.md"
  local patch_file
  for patch_file in "$patch_root"/vedic_*.md; do
    [[ -f "$patch_file" ]] || continue
    copy_patch_file "$patch_file" "$agent_home/$(basename -- "$patch_file")"
  done
  if path_exists "$agent_home/AGENTS.override.md"; then
    warn "检测到 AGENTS.override.md；它可能覆盖全局路由，请按上游说明合并到实际生效文件"
  fi
}

main() {
  resolve_agent
  resolve_paths
  require_commands

  printf '%s\n' 'Vedic Astro Skills × LoomLoom onboarding bridge'
  printf '  upstream: %s @ %s\n' "$repo_url" "$ref_name"
  printf '  agent:    %s\n' "$agent_name"
  printf '  skills:   %s\n' "$skill_root"
  printf '  dry-run:  %s\n' "$([[ "$dry_run" -eq 1 ]] && printf yes || printf no)"

  local source_root
  temp_root="$(mktemp -d "${TMPDIR:-/tmp}/vedic-astro-skills.XXXXXX")"
  trap cleanup_temp EXIT
  note "获取上游仓库（不会把 .git 写入 Agent Skill 目录）"
  git init -q "$temp_root/repo"
  git -C "$temp_root/repo" remote add origin "$repo_url"
  git -C "$temp_root/repo" fetch -q --depth 1 origin "$ref_name"
  git -C "$temp_root/repo" checkout -q --detach FETCH_HEAD
  source_root="$temp_root/repo"

  local surface
  case "$agent_name" in
    codex) surface=codex ;;
    claude) surface=claude-code ;;
    antigravity) surface=antigravity ;;
  esac
  local source_skills="$source_root/$surface/skills"
  [[ -d "$source_skills" ]] || die "上游仓库缺少 $surface/skills"

  local python_cmd=""
  if [[ "$skip_python" -ne 1 ]]; then
    python_cmd="$(find_supported_python || true)"
    [[ -n "$python_cmd" ]] || die '未找到 Python 3.10~3.13；当前 dashaflow 分发要求 Python >=3.10。请先安装兼容版本，或使用 --skip-python 只安装 Skill 文件'
  fi

  local skill_name skill_dir destination_dir
  for skill_name in "${skill_names[@]}"; do
    skill_dir="$source_skills/$skill_name"
    [[ -d "$skill_dir" ]] || die "已审计的开源 Skill 缺失：$surface/skills/$skill_name"
    destination_dir="$skill_root/$skill_name"
    if path_exists "$destination_dir" && [[ "$force" -ne 1 ]]; then
      die "目标已存在：$destination_dir。若确认更新，请重跑并加 --force"
    fi
  done
  if [[ "$agent_name" == codex && "$skip_patch" -ne 1 ]]; then
    [[ -d "$source_root/codex-patch" ]] || die '上游仓库缺少 codex-patch，无法提供完整 Codex 执行护栏'
  fi

  for skill_name in "${skill_names[@]}"; do
    skill_dir="$source_skills/$skill_name"
    copy_skill_tree "$skill_dir" "$skill_root/$skill_name"
  done

  if [[ "$agent_name" == codex ]]; then
    install_codex_patch "$source_root"
  fi

  if [[ "$skip_python" -eq 1 ]]; then
    warn '已跳过 Python 环境安装（--skip-python）'
  else
    local calc_skill
    calc_skill="$skill_root/vedic-calculator"
    if [[ "$dry_run" -eq 1 ]]; then
      note "将用 $python_cmd 运行：$calc_skill/scripts/setup_env.py --target $calc_skill/venv"
      note "将运行环境检查：$calc_skill/scripts/check_env.py"
    else
      "$python_cmd" "$calc_skill/scripts/setup_env.py" --target "$calc_skill/venv"
      "$python_cmd" "$calc_skill/scripts/check_env.py"
    fi
  fi

  if [[ "$dry_run" -eq 1 ]]; then
    note '预览完成：未写入文件，也未安装 Python 依赖'
  else
    printf '\n%s\n' '安装完成。下一步：'
    printf '  1. 新建一个 Agent 任务（Codex/Claude/Antigravity）\n'
    printf '  2. 直接说：帮我排盘，YYYY-MM-DD HH:MM，出生地\n'
    printf '  3. 如需完整报告，再说：开始分析\n'
  fi
}

main "$@"
