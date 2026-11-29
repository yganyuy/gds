@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion
cd /d "%~dp0"

echo ============================================
echo   一键上传到 GitHub  yganyuy/gds
echo ============================================
echo.

where git >nul 2>nul
if errorlevel 1 (
	echo [错误] 没找到 git，请先安装 Git for Windows 再运行
	pause
	exit /b 1
)

rem ===== 1. 预置配置，避免 git 每次问新参数 =====
git config --global --add safe.directory "%CD%" >nul 2>nul
git config --global pull.rebase false >nul 2>nul
git config --global core.quotepath false >nul 2>nul
git config --global core.longpaths true >nul 2>nul
git config --global advice.detachedHead false >nul 2>nul
git config --global i18n.commitEncoding utf-8 >nul 2>nul
git config --global i18n.logOutputEncoding utf-8 >nul 2>nul

set "GITNAME="
for /f "delims=" %%u in ('git config user.name 2^>nul') do set "GITNAME=%%u"
if "!GITNAME!"=="" (
	git config user.name "yganyuy"
	git config user.email "yganyuy@users.noreply.github.com"
	echo [提示] 没检测到 git 身份，已设为 yganyuy
)

rem ===== 2. 确认当前分支 =====
set "BRANCH="
for /f "delims=" %%b in ('git rev-parse --abbrev-ref HEAD 2^>nul') do set "BRANCH=%%b"
if "!BRANCH!"=="" (
	echo [错误] 当前目录不是 git 仓库，或读不到分支
	pause
	exit /b 1
)
echo 当前分支：!BRANCH!
echo.

rem ===== 3. 暂存并提交 =====
git add -A
git diff --cached --quiet
if errorlevel 1 (
	set "DT=!DATE:/=-! !TIME:~0,8!"
	git commit -m "自动上传 !DT!" >nul
	if errorlevel 1 (
		echo [错误] 提交失败，请看上面的输出
		pause
		exit /b 1
	)
	echo 已提交：自动上传 !DT!
) else (
	echo 没有新的改动，跳过提交
)

rem ===== 4. 先同步远端，避免推送被拒 =====
echo.
echo 正在同步远端...
git fetch origin
git pull --no-rebase --no-edit origin "!BRANCH!"

rem ===== 5. 推送 =====
echo.
echo 正在推送...
git push origin "!BRANCH!"
if errorlevel 1 (
	echo.
	echo [失败] 推送没成功，常见原因：
	echo    1. 这台机器还没登录 GitHub —— 会弹窗要登录或填 token，登录完再运行本文件
	echo    2. 没有该仓库权限 —— 确认你是 yganyuy/gds 的拥有者
	echo    3. 网络不通 —— 换网络或开代理再试
	echo.
	pause
	exit /b 1
)

echo.
echo ============================================
echo   上传完成
echo ============================================
pause
endlocal