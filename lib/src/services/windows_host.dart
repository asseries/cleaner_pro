import 'dart:convert';
import 'dart:io';

/// Run fixed PowerShell code. Paths are passed as environment data, never code.
class WindowsHost {
  static Future<String> run(
    String script, {
    Map<String, String>? values,
  }) async {
    final bytes = <int>[];
    final code =
        '[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding(\$false)\n$script';
    for (final unit in code.codeUnits) {
      bytes.addAll([unit & 255, unit >> 8]);
    }
    final result = await Process.run('powershell.exe', [
      '-NoLogo',
      '-NoProfile',
      '-NonInteractive',
      '-EncodedCommand',
      base64Encode(bytes),
    ], environment: values);
    if (result.exitCode != 0) {
      throw ProcessException(
        'powershell.exe',
        [],
        '${result.stderr}',
        result.exitCode,
      );
    }
    return '${result.stdout}'.trim();
  }

  static Future<List<Map<String, dynamic>>> processes() async {
    final raw = await run(r'''
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Security.Principal;
public static class CleanerProcessOwner {
  [DllImport("advapi32.dll", SetLastError=true)]
  static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);
  [DllImport("kernel32.dll")]
  static extern bool CloseHandle(IntPtr handle);
  public static string Get(int id) {
    IntPtr token = IntPtr.Zero;
    try {
      using (var p = Process.GetProcessById(id)) {
        if (!OpenProcessToken(p.Handle, 8, out token)) return "";
        using (var identity = new WindowsIdentity(token)) {
          var name = identity.Name;
          return name.Substring(name.LastIndexOf('\\') + 1);
        }
      }
    } catch { return ""; }
    finally { if (token != IntPtr.Zero) CloseHandle(token); }
  }
}
'@
$appIds = @{}
Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | ForEach-Object { $appIds[$_.Id] = $true }
$rows = @(Get-CimInstance Win32_Process | ForEach-Object {
  $p = $_
  [pscustomobject]@{
    pid = [int]$p.ProcessId; ppid = [int]$p.ParentProcessId
    user = [CleanerProcessOwner]::Get([int]$p.ProcessId)
    name = $p.Name; exe = $p.ExecutablePath; command = $p.CommandLine
    memory = [long]$p.WorkingSetSize
    cpu = ([double]$p.KernelModeTime + [double]$p.UserModeTime) / 10000000
    identity = [string]$p.CreationDate
    app = [bool]$appIds[[int]$p.ProcessId]
  }
})
ConvertTo-Json -InputObject $rows -Compress
''');
    return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
  }

  static Future<int> diskBytes({required bool free}) async {
    final raw = await run(
      r'''
$d = Get-CimInstance Win32_LogicalDisk | Where-Object { $env:USERPROFILE.StartsWith($_.DeviceID, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
if ($env:CLEANER_DISK_FIELD -eq 'free') { $d.FreeSpace } else { $d.Size }
''',
      values: {'CLEANER_DISK_FIELD': free ? 'free' : 'size'},
    );
    return int.tryParse(raw) ?? 0;
  }

  static Future<void> recycle(String path) async {
    await run(
      r'''
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName Microsoft.VisualBasic
$p = $env:CLEANER_ITEM_PATH
if (Test-Path -LiteralPath $p -PathType Container) {
  [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($p, 'OnlyErrorDialogs', 'SendToRecycleBin', 'ThrowException')
} else {
  [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($p, 'OnlyErrorDialogs', 'SendToRecycleBin', 'ThrowException')
}
''',
      values: {'CLEANER_ITEM_PATH': path},
    );
  }
}
