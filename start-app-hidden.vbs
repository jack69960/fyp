Set fso = CreateObject("Scripting.FileSystemObject")
appDir = fso.GetParentFolderName(WScript.ScriptFullName)
Set sh = CreateObject("WScript.Shell")
sh.CurrentDirectory = appDir
sh.Run "powershell -NoProfile -ExecutionPolicy Bypass -File """ & appDir & "\start-app.ps1"" -Quiet", 0, False
