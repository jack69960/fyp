@echo off
REM Register the app to start silently every time you log in (no admin needed).
REM Portable: the shortcut points at this folder, wherever it is.
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$dir = '%~dp0'.TrimEnd('\');" ^
  "$startup = [Environment]::GetFolderPath('Startup'); $lnk = Join-Path $startup 'FYP-App.lnk';" ^
  "$ws = New-Object -ComObject WScript.Shell; $s = $ws.CreateShortcut($lnk);" ^
  "$q = [char]34;" ^
  "$s.TargetPath = 'C:\Windows\System32\wscript.exe';" ^
  "$s.Arguments = $q + $dir + '\start-app-hidden.vbs' + $q;" ^
  "$s.WorkingDirectory = $dir;" ^
  "$s.Description = 'Start FYP Streamlit app';" ^
  "$s.Save(); Write-Host ('Created: ' + $lnk)"
echo.
echo Done. The app will start silently next time you log in.
pause
