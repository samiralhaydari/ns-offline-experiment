param([Parameter(Mandatory=$true)][string]$Directory)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class GameWindow {
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hgt, bool repaint);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint data, UIntPtr extra);
}
'@
function Get-GameRect {
  $point = [GameWindow+POINT]::new()
  $rect = [GameWindow+RECT]::new()
  [void][GameWindow]::ClientToScreen($script:window, [ref]$point)
  [void][GameWindow]::GetClientRect($script:window, [ref]$rect)
  [System.Drawing.Rectangle]::new($point.X,$point.Y,$rect.Right,$rect.Bottom)
}
function Save-GameFrame([string]$name) {
  $rect = Get-GameRect
  $image = [System.Drawing.Bitmap]::new($rect.Width, $rect.Height)
  $capture = [System.Drawing.Graphics]::FromImage($image)
  try {
    $capture.CopyFromScreen($rect.Location,[System.Drawing.Point]::Empty,$rect.Size)
    $image.Save((Join-Path $PWD "frames/$name.png"),[System.Drawing.Imaging.ImageFormat]::Png)
  } finally {
    $capture.Dispose()
    $image.Dispose()
  }
}
function Click-Game([double]$x,[double]$y) {
  $rect = Get-GameRect
  [void][GameWindow]::SetForegroundWindow($script:window)
  [void][GameWindow]::SetCursorPos(($rect.X + [int]($rect.Width * $x)), ($rect.Y + [int]($rect.Height * $y)))
  Start-Sleep -Milliseconds 150
  [GameWindow]::mouse_event(2,0,0,0,[UIntPtr]::Zero)
  [GameWindow]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
  Start-Sleep -Milliseconds 600
}
function Start-Game {
  $script:process = Start-Process -FilePath $exe -WorkingDirectory $Directory -PassThru
  foreach ($attempt in 1..30) {
    Start-Sleep -Seconds 1
    $process.Refresh()
    if ($process.HasExited) { throw "AIR launched and exited with code $($process.ExitCode)." }
    if ($process.MainWindowHandle -ne 0) { break }
  }
  $script:window = $process.MainWindowHandle
  if ($window -eq 0) { throw 'AIR did not open a window.' }
  [void][GameWindow]::MoveWindow($window,2,2,1014,597,$true)
  [void][GameWindow]::SetForegroundWindow($window)
  Start-Sleep -Seconds 7
}
function Stop-Game {
  if ($script:process -and !$script:process.HasExited) {
    Stop-Process -Id $script:process.Id
    $script:process.WaitForExit()
  }
}
New-Item -ItemType Directory -Path frames -Force | Out-Null
$exe = Join-Path $Directory 'NSCUSTOM.exe'
New-NetFirewallRule -DisplayName 'Block offline game outbound traffic' -Direction Outbound -Program $exe -Action Block | Out-Null
try {
  Start-Game
  Save-GameFrame '01-baseline-selection'
  Click-Game .455 .348
  Save-GameFrame '02-character-editor'
  Click-Game .452 .291
  [System.Windows.Forms.SendKeys]::SendWait('OfflineQA')
  Click-Game .767 .829
  Start-Sleep -Seconds 2
  Save-GameFrame '03-after-create'
  Click-Game .455 .33
  Save-GameFrame '04-character-selected'
  Click-Game .847 .840
  Start-Sleep -Seconds 3
  Save-GameFrame '05-baseline-after-play'
  Stop-Game
  Copy-Item -LiteralPath (Join-Path $PWD 'play-fix.swf') -Destination (Join-Path $Directory 'NinjaSage.swf') -Force
  Start-Game
  Save-GameFrame '06-restored-character'
  Click-Game .455 .33
  Click-Game .847 .840
  Start-Sleep -Seconds 3
  Save-GameFrame '07-patched-after-play'
  Click-Game .145 .44
  Start-Sleep -Seconds 3
  Save-GameFrame '08-patched-mission-room'
  Click-Game .727 .818
  Start-Sleep -Seconds 2
  Save-GameFrame '09-grade-c-list'
  Click-Game .741 .324
  Save-GameFrame '10-first-mission-detail'
  Click-Game .913 .771
  Start-Sleep -Seconds 5
  Save-GameFrame '11-mission-start'
} finally {
  Stop-Game
}
