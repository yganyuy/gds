@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion
cd /d "%~dp0"

rem ============================================================
rem   手写区：这里放默认值，运行时还能临时输入改
rem   REPO           = 仓库地址
rem   DEFAULT_BRANCH = 默认分支名
rem ============================================================
set "REPO=https://github.com/yganyuy/gds.git"
set "DEFAULT_BRANCH=简中易"
rem ============================================================

echo ============================================
echo   一键上传到 GitHub
echo   仓库：%REPO%
echo   默认分支：%DEFAULT_BRANCH%
echo ============================================
echo.

where git >nul 2>nul
if errorlevel 1 (
	echo [错误] 没找到 git，请先安装 Git for Windows 再运行
	pause
	exit /b 1
)
if not defined REPO (
	echo [错误] 手写区的 REPO（仓库地址）是空的
	pause
	exit /b 1
)

rem ===== 1. 问这次要上传到哪个分支 =====
set "BRANCH="
set /p "BRANCH=请输入这次要上传的分支名（直接回车 = %DEFAULT_BRANCH%）："
if "!BRANCH!"==" " set "BRANCH="
if not defined BRANCH set "BRANCH=%DEFAULT_BRANCH%"
if not defined BRANCH (
	echo [错误] 没拿到分支名，已取消
	pause
	exit /b 1
)
echo.
echo 本次分支：!BRANCH!
echo.

rem ===== 2. 预置配置，避免 git 每次问新参数 =====
git config --global --add safe.directory "%CD%" >nul 2>nul
git config --global pull.rebase false >nul 2>nul
git config --global core.quotepath false >nul 2>nul
git config --global core.longpaths true >nul 2>nul
git config --global advice.detachedHead false >nul 2>nul
git config --global i18n.commitEncoding utf-8 >nul 2>nul
git config --global i18n.logOutputEncoding utf-8 >nul 2>nul

set "GITNAME="
for /f "delims=" %%u in ('git config user.name 2^>nul') do set "GITNAME=%%u"
if not defined GITNAME (
	git config user.name "yganyuy"
	git config user.email "yganyuy@users.noreply.github.com"
	echo [提示] 没检测到 git 身份，已设为 yganyuy
)

rem ===== 3. 对齐远程仓库地址 =====
if not exist ".git" (
	echo [提示] 当前目录还不是 git 仓库，正在初始化...
	git init >nul
)
set "NOW_URL="
for /f "delims=" %%r in ('git remote get-url origin 2^>nul') do set "NOW_URL=%%r"
if /i "!NOW_URL!"=="%REPO%" (
	echo 远程仓库：!NOW_URL!
) else (
	git remote remove origin >nul 2>nul
	git remote add origin "%REPO%"
	echo 远程仓库已设置为：%REPO%
)

rem ===== 4. 拉取远端并清掉已失效的分支引用 =====
echo.
echo 正在同步远端分支列表（--prune 会清掉远端已删除的分支）...
git fetch origin --prune

rem ===== 5. 切到目标分支 =====
set "NOW_BRANCH="
for /f "delims=" %%b in ('git rev-parse --abbrev-ref HEAD 2^>nul') do set "NOW_BRANCH=%%b"

if "!NOW_BRANCH!"=="!BRANCH!" (
	echo 当前已在目标分支：!BRANCH!
) else (
	echo 切换分支：!NOW_BRANCH! -^> !BRANCH!
	git rev-parse --verify "refs/heads/!BRANCH!" >nul 2>nul
	if errorlevel 1 (
		git rev-parse --verify "refs/remotes/origin/!BRANCH!" >nul 2>nul
		if errorlevel 1 (
			echo 本地和远端都没有这个分支，将新建。
			git checkout -b "!BRANCH!"
		) else (
			echo 远端有同名分支，将在本地建立跟踪分支。
			git checkout -b "!BRANCH!" "origin/!BRANCH!"
		)
	) else (
		git checkout "!BRANCH!"
	)
	if errorlevel 1 (
		echo.
		echo [错误] 切换分支失败，请先手动处理工作区里的改动
		pause
		exit /b 1
	)
)

rem ===== 6. 确认 =====
echo.
echo --------------------------------------------
echo   即将：提交本地改动 -^> 推送到
echo   仓库：%REPO%
echo   分支：!BRANCH!
echo --------------------------------------------
set "CONFIRM="
set /p "CONFIRM=确认继续吗？（直接回车 = 继续，输入 n = 取消）："
if /i "!CONFIRM:~0,1!"=="n" (
	echo.
	echo 已取消：没有提交，也没有推送。
	pause
	exit /b 0
)
echo.

rem ===== 7. 暂存并提交 =====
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

rem ===== 8. 先同步远端，避免推送被拒 =====
echo.
echo 正在同步远端...
git pull --no-rebase --no-edit origin "!BRANCH!"

rem ===== 9. 推送 =====
echo.
echo 正在推送...
git push -u origin "!BRANCH!"
if errorlevel 1 (
	echo.
	echo [失败] 推送没成功，常见原因：
	echo    1. 这台机器还没登录 GitHub —— 会弹窗要登录或填 token，登录完再运行本文件
	echo    2. 没有该仓库权限 —— 确认你是 %REPO% 的拥有者
	echo    3. 分支名写错 —— 这次用的是 !BRANCH!
	echo    4. 网络不通 —— 换网络或开代理再试
	echo.
	pause
	exit /b 1
)

echo.
echo ============================================
echo   上传完成
echo   仓库：%REPO%
echo   分支：!BRANCH!
echo ============================================
pause
endlocal