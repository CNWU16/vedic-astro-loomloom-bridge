param(
  [ValidateSet('auto', 'codex', 'claude', 'antigravity')]
  [string]$Agent = 'auto',
  [string]$SkillRoot = '',
  [string]$Ref = 'b901349876a6721e41ee03191b54d6fb3394615f',
  [switch]$SkipPython,
  [switch]$SkipPatch,
  [switch]$Force,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$repo = if ($env:VEDIC_ASTRO_REPO_URL) { $env:VEDIC_ASTRO_REPO_URL } else { 'https://github.com/CNWU16/vedic-astro-skills.git' }
$homeDir = [Environment]::GetFolderPath('UserProfile')
$skillNames = @(
  'vedic-calculator',
  'vedic-career',
  'vedic-core',
  'vedic-love',
  'vedic-prashna',
  'vedic-reader',
  'vedic-rectifier',
  'vedic-synastry'
)

function Fail([string]$Message) { throw $Message }
function Say([string]$Message) { Write-Host "INFO: $Message" }
function Warn([string]$Message) { Write-Warning $Message }

function Get-SupportedPython {
  $candidates = @()
  if ($env:VEDIC_PYTHON) {
    $candidates += [pscustomobject]@{ Command = $env:VEDIC_PYTHON; PrefixArgs = @(); Display = $env:VEDIC_PYTHON }
  }
  foreach ($name in @('python3.13', 'python3.12', 'python3.11', 'python3.10', 'python3', 'python')) {
    $command = Get-Command $name -ErrorAction SilentlyContinue
    if ($command) {
      $candidates += [pscustomobject]@{ Command = $command.Source; PrefixArgs = @(); Display = $name }
    }
  }
  $launcher = Get-Command py -ErrorAction SilentlyContinue
  if ($launcher) {
    foreach ($minor in 13, 12, 11, 10) {
      $candidates += [pscustomobject]@{ Command = $launcher.Source; PrefixArgs = @("-3.$minor"); Display = "py -3.$minor" }
    }
  }
  foreach ($candidate in $candidates) {
    try {
      $prefix = @($candidate.PrefixArgs)
      $candidateCommand = $candidate.Command
      $version = & $candidateCommand @prefix -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")' 2>$null
      if ($LASTEXITCODE -eq 0 -and $version -match '^3\.(10|11|12|13)$') {
        return $candidate
      }
    } catch { }
  }
  return $null
}

if ($Agent -eq 'auto') {
  if ($env:CODEX_HOME -or (Test-Path (Join-Path $homeDir '.codex'))) { $Agent = 'codex' }
  elseif ($env:CLAUDE_HOME -or (Test-Path (Join-Path $homeDir '.claude'))) { $Agent = 'claude' }
  else { Fail '无法自动判断 Agent，请传 -Agent codex、-Agent claude 或 -Agent antigravity' }
}

if (-not $SkillRoot) {
  if ($Agent -eq 'codex') {
    $agentHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $homeDir '.codex' }
    $SkillRoot = Join-Path $agentHome 'skills'
  } elseif ($Agent -eq 'claude') {
    $agentHome = if ($env:CLAUDE_HOME) { $env:CLAUDE_HOME } else { Join-Path $homeDir '.claude' }
    $SkillRoot = Join-Path $agentHome 'skills'
  } else {
    $SkillRoot = $env:ANTIGRAVITY_SKILL_ROOT
    if (-not $SkillRoot) { Fail 'Antigravity 必须传 -SkillRoot' }
    $agentHome = Split-Path $SkillRoot -Parent
  }
} else {
  $agentHome = Split-Path $SkillRoot -Parent
}

$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ("vedic-astro-skills-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot | Out-Null
try {
  $archive = Join-Path $tempRoot 'repo.zip'
  $encodedRef = [Uri]::EscapeDataString($Ref)
  Say "获取上游仓库：$repo @ $Ref"
  if ($repo -notmatch '^https://github\.com/[^/]+/[^/]+(?:\.git)?$') {
    Fail 'PowerShell 安装器目前要求 GitHub 仓库 URL'
  }
  $repoSlug = ($repo -replace '^https://github\.com/', '') -replace '\.git$', ''
  Invoke-WebRequest -Uri "https://github.com/$repoSlug/archive/$encodedRef.zip" -OutFile $archive
  Expand-Archive -LiteralPath $archive -DestinationPath $tempRoot -Force
  $sourceRoot = Get-ChildItem -Path $tempRoot -Directory | Where-Object { $_.Name -ne 'repo.zip' } | Select-Object -First 1
  if (-not $sourceRoot) { Fail '无法解压上游仓库' }
  $surface = if ($Agent -eq 'codex') { 'codex' } elseif ($Agent -eq 'claude') { 'claude-code' } else { 'antigravity' }
  $sourceSkills = Join-Path $sourceRoot.FullName "$surface\skills"
  if (-not (Test-Path $sourceSkills)) { Fail "上游仓库缺少 $surface/skills" }

  $python = $null
  if (-not $SkipPython) {
    $python = Get-SupportedPython
    if (-not $python) { Fail '未找到 Python 3.10~3.13；当前 dashaflow 分发要求 Python >=3.10。请先安装兼容版本，或加 -SkipPython' }
  }

  foreach ($skillName in $skillNames) {
    $sourceSkill = Join-Path $sourceSkills $skillName
    if (-not (Test-Path $sourceSkill -PathType Container)) { Fail "已审计的开源 Skill 缺失：$surface/skills/$skillName" }
    $dest = Join-Path $SkillRoot $skillName
    if ((Test-Path $dest) -and -not $Force) { Fail "目标已存在：$dest；如确认更新请加 -Force" }
  }
  if ($Agent -eq 'codex' -and -not $SkipPatch) {
    $patchRoot = Join-Path $sourceRoot.FullName 'codex-patch'
    if (-not (Test-Path $patchRoot -PathType Container)) { Fail '上游仓库缺少 codex-patch' }
  }

  foreach ($skillName in $skillNames) {
    $sourceSkill = Join-Path $sourceSkills $skillName
    $dest = Join-Path $SkillRoot $skillName
    if ($DryRun) { Say "将安装：$sourceSkill -> $dest" }
    else {
      New-Item -ItemType Directory -Path $SkillRoot -Force | Out-Null
      if (Test-Path $dest) { Remove-Item -LiteralPath $dest -Recurse -Force }
      Copy-Item -LiteralPath $sourceSkill -Destination $dest -Recurse
    }
  }

  if ($Agent -eq 'codex' -and -not $SkipPatch) {
    $patchRoot = Join-Path $sourceRoot.FullName 'codex-patch'
    $agentsPath = Join-Path $agentHome 'AGENTS.md'
    $start = '# >>> VEDIC ASTRO SKILLS CODEX PATCH >>>'
    if (-not (Test-Path $agentsPath)) {
      if ($DryRun) { Say "将创建：$agentsPath" }
      else {
        New-Item -ItemType Directory -Path $agentHome -Force | Out-Null
        $patchBody = Get-Content (Join-Path $patchRoot 'AGENTS.md') -Raw
        Set-Content -LiteralPath $agentsPath -Encoding utf8 -Value "$start`n$patchBody`n# <<< VEDIC ASTRO SKILLS CODEX PATCH <<<`n"
      }
    } elseif (-not (Select-String -LiteralPath $agentsPath -SimpleMatch $start -Quiet)) {
      if ($DryRun) { Say "将把 Vedic 路由区块追加到：$agentsPath" }
      else { Add-Content -LiteralPath $agentsPath -Value "`n$start`n$(Get-Content (Join-Path $patchRoot 'AGENTS.md') -Raw)`n# <<< VEDIC ASTRO SKILLS CODEX PATCH <<<`n" }
    }
    Get-ChildItem -Path $patchRoot -File -Filter 'vedic_*.md' | ForEach-Object {
      $dest = Join-Path $agentHome $_.Name
      if ($DryRun) { Say "将复制：$($_.FullName) -> $dest" }
      elseif ((Test-Path $dest) -and -not $Force) { Warn "已存在且未覆盖：$dest（需要 -Force）" }
      else { New-Item -ItemType Directory -Path $agentHome -Force | Out-Null; Copy-Item $_.FullName $dest -Force }
    }
  } elseif ($Agent -eq 'codex' -and $SkipPatch) { Warn '已跳过 Codex 补丁安装' }

  if ($SkipPython) { Warn '已跳过 Python 环境安装' }
  else {
    $calcSkill = Join-Path $SkillRoot 'vedic-calculator'
    $pythonPrefix = @($python.PrefixArgs)
    if ($DryRun) { Say "将运行：$($python.Display) $calcSkill\scripts\setup_env.py --target $calcSkill\venv" }
    else {
      $pythonCommand = $python.Command
      & $pythonCommand @pythonPrefix (Join-Path $calcSkill 'scripts\setup_env.py') --target (Join-Path $calcSkill 'venv')
      if ($LASTEXITCODE -ne 0) { Fail 'Python 依赖安装或 SAV=337 校验失败' }
      & $pythonCommand @pythonPrefix (Join-Path $calcSkill 'scripts\check_env.py')
      if ($LASTEXITCODE -ne 0) { Fail 'vedic-calculator 环境诊断失败' }
    }
  }
  if ($DryRun) { Say '预览完成：未写入文件，也未安装 Python 依赖' }
  else {
    Write-Host "`n安装完成。新建 Agent 任务后直接说：帮我排盘，YYYY-MM-DD HH:MM，出生地"
  }
} finally {
  Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
