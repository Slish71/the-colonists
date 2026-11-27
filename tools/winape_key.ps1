# Hold a key down in WinAPE for a moment, sent as a hardware scancode:
#   powershell -File tools\winape_key.ps1 -sc 0x39 [-ms 250]
# (sc = PC scancode: 0x39 space, 0x0F tab, 0x30 B, 0x21 F, 0x13 R, 0x01 Esc,
#  0x48 up, 0x50 down, 0x4B left, 0x4D right - arrows also need -ext)
param([int]$sc = 0x39, [int]$ms = 250, [switch]$ext)
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class Key {
  [StructLayout(LayoutKind.Sequential)] struct KEYBDINPUT { public ushort vk, scan; public uint flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Explicit, Size = 40)] struct INPUT { [FieldOffset(0)] public uint type; [FieldOffset(8)] public KEYBDINPUT ki; }
  [DllImport("user32.dll")] static extern uint SendInput(uint n, INPUT[] i, int size);
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  static void Send(ushort sc, uint flags) {
    var i = new INPUT[1]; i[0].type = 1; i[0].ki.scan = sc; i[0].ki.flags = flags | 8;
    SendInput(1, i, Marshal.SizeOf(typeof(INPUT)));
  }
  public static void Press(uint pid, int sc, int ms, bool ext) {
    IntPtr best = IntPtr.Zero; int area = 0;
    EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p);
      if (p == pid && IsWindowVisible(h)) { RECT r; GetWindowRect(h, out r);
        int a = (r.R - r.L) * (r.B - r.T); if (a > area) { area = a; best = h; } }
      return true; }, IntPtr.Zero);
    SetForegroundWindow(best);
    System.Threading.Thread.Sleep(300);
    uint e = ext ? 1u : 0u;
    Send((ushort)sc, e);
    System.Threading.Thread.Sleep(ms);
    Send((ushort)sc, e | 2);
  }
}
"@
$p = Get-Process WinApe -ErrorAction Stop | Select-Object -First 1
[Key]::Press([uint32]$p.Id, $sc, $ms, $ext.IsPresent)
