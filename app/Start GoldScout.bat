@echo off
cd /d "%~dp0"
where pyw >nul 2>nul && (start "" pyw -3 goldscout.py & exit /b)
where pythonw >nul 2>nul && (start "" pythonw goldscout.py & exit /b)
echo Python 3 is not installed. Get it from python.org, then run this file again.
pause
