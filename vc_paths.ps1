# 도구 위치 찾기 — vc.ps1 · vc_setup.ps1 이 점 소싱(. "$PSScriptRoot\vc_paths.ps1")으로 함께 쓴다

function Get-ToolsRoots {
    # 설치·검색 자리: 환경변수 → 이 PC 만의 지정(profiles\local\tools_dir.txt 첫 줄, 깃에 안 올라감) → 사용자 앱 데이터
    # 스킬 폴더 밖 다른 곳(작업 폴더 등)을 짐작해 만들지 않는다 — 다른 PC 에서 없는 폴더를 새로 만들었다 (11-30)
    $roots = @()
    if ($env:VC_TOOLS_DIR) { $roots += $env:VC_TOOLS_DIR }
    $pin = Join-Path $PSScriptRoot 'profiles\local\tools_dir.txt'
    if (Test-Path -LiteralPath $pin) { $roots += (Get-Content -LiteralPath $pin -Encoding UTF8 -TotalCount 1).Trim() }
    $roots += (Join-Path $env:LOCALAPPDATA 'editnado\tools')
    return $roots
}

# @() 필수: 자리가 하나뿐이면(일반 사용자 PC) 함수 결과가 글자열로 풀려 [0] 이 첫 글자 「C」가 된다 (11-14 실측)
function Get-InstallRoot { return @(Get-ToolsRoots)[0] }

function Get-CraftPath {
    param([string]$Name)
    $exe = "$Name-cli.exe"
    $dirs = @()
    if ($env:VC_CRAFT_DIR) { $dirs += $env:VC_CRAFT_DIR }
    $dirs += @(Get-ToolsRoots | ForEach-Object { Join-Path $_ 'craft' })
    foreach ($d in $dirs) {
        foreach ($p in @((Join-Path $d "$Name\$exe"), (Join-Path $d $exe))) {
            if (Test-Path -LiteralPath $p) { return (Resolve-Path -LiteralPath $p).Path }
        }
    }
    $found = Get-Command "$Name-cli" -ErrorAction SilentlyContinue
    if ($found) { return $found.Source }
    return $null
}

function Get-ToolPath {
    param([string]$Name)
    foreach ($root in Get-ToolsRoots) {
        foreach ($c in @("$Name\$Name.exe", "$Name\bin\$Name.exe", "$Name\$Name.cmd")) {
            $p = Join-Path $root $c
            if (Test-Path -LiteralPath $p) { return $p }
        }
    }
    $found = Get-Command $Name -ErrorAction SilentlyContinue
    if ($found) { return $found.Source }
    return $null
}

function Get-TemplatesDir { return (Join-Path $PSScriptRoot 'templates') }

# 내 목소리 복제 (setup -Voice): 받는 모델 판을 고정해 결과가 판마다 달라지지 않게 한다
$script:VoiceModelRepo = 'Qwen/Qwen3-TTS-12Hz-0.6B-Base'
$script:VoiceModelRev = '5d83992436eae1d760afd27aff78a71d676296fc'

function Get-VoiceClone {
    foreach ($root in Get-ToolsRoots) {
        $dir = Join-Path $root 'voiceclone'
        $py = Join-Path $dir '.venv\Scripts\python.exe'
        $model = Join-Path $dir ('hf\hub\models--' + $script:VoiceModelRepo.Replace('/', '--') + '\snapshots\' + $script:VoiceModelRev)
        if ((Test-Path -LiteralPath $py) -and (Test-Path -LiteralPath (Join-Path $model 'config.json'))) {
            return [pscustomobject]@{ Dir = $dir; Python = $py; Model = $model }
        }
    }
    return $null
}
