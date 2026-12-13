@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"

set "VENV=.venv"
set "VPY=%VENV%\Scripts\python.exe"

if not exist "%VPY%" (
    echo [X] Chua co moi truong ao. Chay run_agent.bat mot lan truoc.
    pause & exit /b 1
)

echo [1/2] Cai pyinstaller...
"%VPY%" -m pip install pyinstaller --quiet
if errorlevel 1 (echo [X] Cai pyinstaller that bai & pause & exit /b 1)

rem Ban web (iPhone, iPad, trinh duyet) dong goi vao .exe neu da build bang
rem BUILD_WEB.bat. Chua co thi .exe van chay, chi la chua co ban web.
set "WEBDATA="
if exist web\index.html set "WEBDATA=--add-data web;web"
if not defined WEBDATA echo [!] Chua co ban web: chay BUILD_WEB.bat truoc neu muon dung tren iPhone.

echo [2/2] Dong goi...
rem --windowed: khong co cua so lenh, agent dung cua so rieng va icon o khay.
"%VPY%" -m PyInstaller --onefile --windowed --name HeDeckAgent ^
    --icon ..\flutter_app\assets\icon\icon.png ^
    --add-data "..\flutter_app\assets\icon\icon.png;." ^
    %WEBDATA% ^
    --add-data "editor;editor" ^
    --add-data "plugins;plugins" ^
    --hidden-import win32timezone ^
    --hidden-import PIL.ImageGrab ^
    --hidden-import pystray._win32 ^
    --collect-submodules qrcode ^
    --collect-all zeroconf ^
    --collect-all pycaw ^
    --collect-all comtypes ^
    --collect-all winrt ^
    agent.py
if errorlevel 1 (echo [X] Dong goi that bai & pause & exit /b 1)

echo.
echo File nam o: dist\HeDeckAgent.exe
echo.
pause
