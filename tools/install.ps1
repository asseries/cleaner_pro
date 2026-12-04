$ErrorActionPreference = 'Stop'
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw 'Windows build failed' }
    $source = Join-Path (Get-Location) 'build\windows\x64\runner\Release'
    $destination = Join-Path $env:LOCALAPPDATA 'Programs\Cleaner Pro'
    $running = Get-Process cleaner_pro -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq (Join-Path $destination 'cleaner_pro.exe') }
    foreach ($process in $running) {
        $null = $process.CloseMainWindow()
        if (!$process.WaitForExit(10000)) { throw 'Cleaner Pro oynasini yoping va o‘rnatishni qayta ishga tushiring.' }
    }
    New-Item -ItemType Directory -Path $destination -Force | Out-Null
    Copy-Item -Path (Join-Path $source '*') -Destination $destination -Recurse -Force
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot '..\windows\runner\resources\app_icon.ico') -Destination (Join-Path $destination 'cleaner-pro.ico') -Force
    $shell = New-Object -ComObject WScript.Shell
    foreach ($folder in @([Environment]::GetFolderPath('Desktop'), (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'))) {
        $shortcut = $shell.CreateShortcut((Join-Path $folder 'Cleaner Pro.lnk'))
        $shortcut.TargetPath = Join-Path $destination 'cleaner_pro.exe'
        $shortcut.WorkingDirectory = $destination
        $shortcut.IconLocation = (Join-Path $destination 'cleaner-pro.ico') + ',0'
        $shortcut.Save()
    }
    Start-Process -FilePath (Join-Path $destination 'cleaner_pro.exe') -WorkingDirectory $destination
    Write-Output "Installed: $destination"
} finally { Pop-Location }
