@echo off
chcp 65001 >nul
setlocal

rem Go sach HeDeck Agent khoi may tinh nay. Moi viec nam trong go_cai_dat.ps1:
rem script tu xin quyen Administrator (de go quy tac tuong lua va driver man
rem hinh ao), hoi truoc khi xoa va chi xoa dung file cua HeDeck.
rem "& exit /b" o cung dong: script xoa ca file .bat nay, cmd khong doc lai
rem file sau khi PowerShell ket thuc.

rem Dung o thu muc nguoi dung, khong dung trong thu muc agent: cua so lenh
rem dang dung trong thu muc nao thi Windows khong cho xoa thu muc do.
set "AGENT_DIR=%~dp0"
set "AGENT_DIR=%AGENT_DIR:~0,-1%"
cd /d "%USERPROFILE%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0go_cai_dat.ps1" -AgentDir "%AGENT_DIR%" -UserHome "%USERPROFILE%" -AppDataDir "%APPDATA%" & exit /b
