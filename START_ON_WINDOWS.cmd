@echo off
setlocal
cd /d "%~dp0"
echo Starting TaskFlow in the Windows Subsystem for Linux...
echo This will install and launch the official local OpenAI Codex CLI if needed.
echo Sign in with ChatGPT and review any requested privileged actions.
wsl.exe --cd "%~dp0." --exec bash -lc "exec bash ./scripts/start-local-agent.sh"
if errorlevel 1 (
    echo.
    echo Launcher stopped. If the default WSL distro is not Ubuntu, open Ubuntu,
    echo change to this extracted TaskFlow directory, and run:
    echo bash scripts/start-local-agent.sh
)
pause
