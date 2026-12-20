# Go sach HeDeck Agent. Chay qua GO_CAI_DAT.bat.
#
# Xoa: tien trinh agent, loi tat tu chay cung Windows, quy tac tuong lua,
# du lieu %USERPROFILE%\.hedeck, file cua agent (chi dung cac file trong goi
# cai, thu muc trong thi xoa luon thu muc). Hoi rieng truoc khi go driver man
# hinh ao (Parsec VDD) va truoc khi xoa file cua ban (Tai lieu\HeDeck,
# Anh\HeDeck). Khong dung toi thiet lap bat may tu xa (Wake-on-LAN, Fast
# Startup): de nguyen khong hai gi.

param(
    [Parameter(Mandatory = $true)][string]$AgentDir,
    [Parameter(Mandatory = $true)][string]$UserHome,
    [Parameter(Mandatory = $true)][string]$AppDataDir,
    [switch]$Elevated
)

$ErrorActionPreference = "Continue"
$AgentDir = $AgentDir.TrimEnd('\')
$UserHome = $UserHome.TrimEnd('\')
$AppDataDir = $AppDataDir.TrimEnd('\')

function Ok($msg)   { Write-Host "  [OK] $msg" -ForegroundColor Green }
function Warn($msg) { Write-Host "  [!]  $msg" -ForegroundColor Yellow }
function Info($msg) { Write-Host "       $msg" }
function Ask($msg, $default) {
    $hint = if ($default) { "(C/k)" } else { "(c/K)" }
    $a = Read-Host "$msg $hint"
    if (-not $a) { return $default }
    return $a -in @("c", "C", "y", "Y")
}
function Done {
    Write-Host ""
    Read-Host "Nhan Enter de dong" | Out-Null
    exit 0
}

$isAdmin = ([Security.Principal.WindowsPrincipal] `
    [Security.Principal.WindowsIdentity]::GetCurrent()
).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

# Ban chay tu ma nguon (co agent.py): khong xoa file nao trong thu muc ma nguon.
$fromSource = Test-Path (Join-Path $AgentDir "agent.py")

if (-not $Elevated) {
    Write-Host ""
    Write-Host "== Go cai dat HeDeck Agent ==" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  Se lam:"
    Info "- Tat HeDeck Agent dang chay"
    Info "- Bo tu chay cung Windows"
    Info "- Xoa quy tac tuong lua cua HeDeck"
    Info "- Xoa du lieu: $UserHome\.hedeck"
    Info "  (dien thoai da ghep, danh muc app, bo cuc, plugin, mat khau OBS)"
    if ($fromSource) {
        Info "- Thu muc ma nguon giu nguyen, tu xoa neu muon"
    } else {
        Info "- Xoa HeDeckAgent.exe va cac file di kem trong:"
        Info "  $AgentDir"
    }
    Info "Se hoi rieng: driver man hinh ao, file cua ban (Tai lieu\HeDeck, Anh\HeDeck)."
    Write-Host ""
    if (-not (Ask "Go cai dat HeDeck Agent?" $false)) {
        Write-Host "Da huy, chua xoa gi."
        Done
    }

    if (-not $isAdmin) {
        # Can quyen Admin de xoa quy tac tuong lua va go driver. Truyen nguyen
        # duong dan cua tai khoan dang dung: cua so Admin co the la tai khoan khac.
        $argsList = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -AgentDir "{1}" -UserHome "{2}" -AppDataDir "{3}" -Elevated' -f `
            $PSCommandPath, $AgentDir, $UserHome, $AppDataDir
        try {
            Write-Host "Dang xin quyen Administrator (Windows se hoi)..."
            Start-Process powershell -ArgumentList $argsList -Verb RunAs -Wait -ErrorAction Stop
            exit 0
        } catch {
            Warn "Khong co quyen Administrator: van go phan con lai, bo qua tuong lua va driver."
        }
    }
}

Write-Host ""

# --- 1. Tat agent ----------------------------------------------------------
$procs = @(Get-Process -Name HeDeckAgent -ErrorAction SilentlyContinue)
# Ban ma nguon: python trong moi truong ao cua chinh thu muc nay.
$venv = [Management.Automation.WildcardPattern]::Escape((Join-Path $AgentDir ".venv")) + "\*"
$procs += @(Get-CimInstance Win32_Process -Filter "Name LIKE 'python%'" -ErrorAction SilentlyContinue |
    Where-Object { $_.ExecutablePath -like $venv -and $_.CommandLine -match 'agent\.py' } |
    ForEach-Object { Get-Process -Id $_.ProcessId -ErrorAction SilentlyContinue })
if ($procs) {
    $procs | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    Ok "Da tat HeDeck Agent"
} else {
    Ok "HeDeck Agent khong chay"
}

# --- 2. Tu chay cung Windows -------------------------------------------------
$lnk = Join-Path $AppDataDir "Microsoft\Windows\Start Menu\Programs\Startup\HeDeck Agent.lnk"
if (Test-Path -LiteralPath $lnk) {
    Remove-Item -LiteralPath $lnk -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $lnk) { Warn "Khong xoa duoc loi tat tu chay: $lnk" }
    else { Ok "Da bo tu chay cung Windows" }
} else {
    Ok "Khong bat tu chay cung Windows"
}

# --- 3. Tuong lua -----------------------------------------------------------
if ($isAdmin) {
    # Quy tac HeDeck-Tailscale, va quy tac Windows tao khi ban bam "Cho phep"
    # luc mo agent lan dau (gan voi HeDeckAgent.exe hoac python cua ban ma nguon).
    $agentFiles = [Management.Automation.WildcardPattern]::Escape($AgentDir) + "\*"
    $rules = @(Get-NetFirewallRule -DisplayName "*hedeck*" -ErrorAction SilentlyContinue)
    $rules += @(Get-NetFirewallApplicationFilter -ErrorAction SilentlyContinue |
        Where-Object { $_.Program -like "*\HeDeckAgent.exe" -or $_.Program -like $agentFiles } |
        Get-NetFirewallRule -ErrorAction SilentlyContinue)
    $rules = @($rules | Where-Object { $_ } | Sort-Object Name -Unique)
    if ($rules) {
        $rules | Remove-NetFirewallRule -ErrorAction SilentlyContinue
        Ok "Da xoa $($rules.Count) quy tac tuong lua"
    } else {
        Ok "Khong co quy tac tuong lua nao cua HeDeck"
    }
} else {
    Warn "Bo qua tuong lua (can quyen Administrator)"
}

# --- 4. Driver man hinh ao (Parsec VDD) --------------------------------------
$uninstallKeys = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*")
$installed = @(Get-ItemProperty $uninstallKeys -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName })
$vdd = $installed | Where-Object { $_.DisplayName -match "Parsec.*(Virtual Display|VDD)" } |
    Select-Object -First 1
if ($vdd) {
    # Ung dung Parsec (dieu khien may tu xa) cung dung driver nay.
    $parsecApp = $installed | Where-Object { $_.DisplayName -eq "Parsec" }
    Write-Host ""
    Info "Driver man hinh ao '$($vdd.DisplayName)' (cho Man hinh mo rong cua HeDeck)."
    if ($parsecApp) { Warn "May co ung dung Parsec, no cung dung driver nay." }
    if (-not $isAdmin) {
        Warn "Bo qua driver (can quyen Administrator)"
    } elseif (Ask "Go driver man hinh ao?" (-not $parsecApp)) {
        $cmd = "$($vdd.UninstallString)".Trim()
        $exe = if ($cmd -match '^"([^"]+)"') { $Matches[1] } else { ($cmd -split ' ')[0] }
        try {
            Start-Process -FilePath $exe -ArgumentList "/S" -Wait -ErrorAction Stop
            if (-not $parsecApp) {
                Remove-Item "HKLM:\SOFTWARE\Parsec\vdd" -Recurse -Force -ErrorAction SilentlyContinue
            }
            Ok "Da go driver man hinh ao"
        } catch {
            Warn "Khong go duoc driver: $($_.Exception.Message)"
            Info "Go tay: Settings -> Apps -> $($vdd.DisplayName) -> Uninstall."
        }
    } else {
        Info "Giu driver man hinh ao."
    }
} elseif (Get-PnpDevice -FriendlyName "*Parsec Virtual*" -ErrorAction SilentlyContinue) {
    Write-Host ""
    Warn "Con driver man hinh ao cua Parsec nhung khong thay muc go cai dat."
    Info "Go tay neu muon: Device Manager -> Display adapters ->"
    Info "Parsec Virtual Display Adapter -> Uninstall device."
}

# --- 5. Du lieu cua agent -----------------------------------------------------
$data = Join-Path $UserHome ".hedeck"
if (Test-Path -LiteralPath $data) {
    for ($i = 0; $i -lt 5 -and (Test-Path -LiteralPath $data); $i++) {
        Remove-Item -LiteralPath $data -Recurse -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $data) { Start-Sleep -Seconds 1 }
    }
    if (Test-Path -LiteralPath $data) { Warn "Con sot file trong $data (dang bi mo?), xoa tay giup." }
    else { Ok "Da xoa du lieu $data" }
} else {
    Ok "Khong co du lieu $data"
}
Remove-Item -LiteralPath (Join-Path $UserHome "AppData\Local\Temp\hedeck_cai_man_hinh.ps1") `
    -Force -ErrorAction SilentlyContinue

# --- 6. File cua ban ----------------------------------------------------------
$mine = @("Documents\HeDeck", "Pictures\HeDeck") |
    ForEach-Object { Join-Path $UserHome $_ } |
    Where-Object { Test-Path -LiteralPath $_ }
if ($mine) {
    Write-Host ""
    Info "File ban tao bang HeDeck (bo cuc da luu, anh chup man hinh):"
    $mine | ForEach-Object { Info "  $_" }
    if (Ask "Xoa luon cac thu muc nay?" $false) {
        $mine | ForEach-Object { Remove-Item -LiteralPath $_ -Recurse -Force -ErrorAction SilentlyContinue }
        Ok "Da xoa file cua ban"
    } else {
        Info "Giu lai file cua ban."
    }
}

# --- 7. File cua agent ----------------------------------------------------------
Write-Host ""
if ($fromSource) {
    Ok "Xong. Day la ban chay tu ma nguon: muon xoa han thi tu xoa thu muc"
    Info (Split-Path $AgentDir -Parent)
    Done
}
# Chi xoa dung cac file trong goi cai: thu muc co the la Downloads hay Desktop.
$files = @("HeDeckAgent.exe", "HeDeckAgent.exe.old", "HeDeckAgent.exe.new",
           "HUONG_DAN.txt", "TU_CHAY_CUNG_WINDOWS.bat", "MO_TAILSCALE.bat",
           "CAI_BAT_MAY_TU_XA.bat", "cau_hinh_wol.ps1",
           "GO_CAI_DAT.bat", "go_cai_dat.ps1")
$left = @()
foreach ($f in $files) {
    $p = Join-Path $AgentDir $f
    if (-not (Test-Path -LiteralPath $p)) { continue }
    Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $p) { $left += $p }
}
if ($left) {
    Warn "Chua xoa duoc (dang bi mo?), xoa tay giup:"
    $left | ForEach-Object { Info $_ }
} else {
    Ok "Da xoa file cua agent"
}
if (-not (Get-ChildItem -LiteralPath $AgentDir -Force -ErrorAction SilentlyContinue)) {
    Set-Location $UserHome
    Remove-Item -LiteralPath $AgentDir -Force -ErrorAction SilentlyContinue
    if (-not (Test-Path -LiteralPath $AgentDir)) { Ok "Da xoa thu muc $AgentDir" }
    else { Info "Thu muc trong $AgentDir chua xoa duoc, dong cua so roi xoa tay." }
} else {
    Info "Thu muc $AgentDir con file khac nen giu nguyen."
}

Write-Host ""
Write-Host "Da go xong HeDeck Agent." -ForegroundColor Cyan
Info "Tren dien thoai: go app HeDeck nhu moi app khac (neu khong dung nua)."
Info "Thiet lap bat may tu xa (Wake-on-LAN, tat Fast Startup) van giu nguyen,"
Info "khong anh huong gi; muon bat lai Fast Startup: Control Panel -> Power Options."
Done
