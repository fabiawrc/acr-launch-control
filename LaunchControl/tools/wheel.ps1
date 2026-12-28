# Reads buttons of wheels, button boxes, handbrakes and gamepads. Read only, nothing is sent to the devices.
# Main way: HID reports of the device (every button, also above 32, and every pulse of a rotary).
# Fallback: Windows winmm (first 32 buttons) for devices that cannot be opened through HID.
$source = @'
using System; using System.Collections.Generic; using System.Collections.Concurrent; using System.Runtime.InteropServices; using System.Text; using System.Threading; using Microsoft.Win32.SafeHandles;
namespace LC {
public static class Wheel {
  [StructLayout(LayoutKind.Sequential)] public struct RawDevice { public IntPtr handle; public uint type; }
  [StructLayout(LayoutKind.Sequential)] public struct JoyInfo { public uint size, flags, x, y, z, r, u, v, buttons, number, pov, res1, res2; }
  [DllImport("user32.dll", SetLastError = true)] static extern uint GetRawInputDeviceList([In, Out] RawDevice[] list, ref uint count, uint size);
  [DllImport("user32.dll", EntryPoint = "GetRawInputDeviceInfoW")] static extern uint GetRawInputDeviceInfo(IntPtr device, uint command, byte[] data, ref uint size);
  [DllImport("kernel32.dll", EntryPoint = "CreateFileW", CharSet = CharSet.Unicode, SetLastError = true)] static extern SafeFileHandle CreateFile(string name, uint access, uint share, IntPtr security, uint creation, uint flags, IntPtr template);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool ReadFile(SafeFileHandle file, byte[] buffer, uint size, out uint read, IntPtr overlapped);
  [DllImport("hid.dll")] [return: MarshalAs(UnmanagedType.U1)] static extern bool HidD_GetPreparsedData(SafeFileHandle device, out IntPtr data);
  [DllImport("hid.dll")] [return: MarshalAs(UnmanagedType.U1)] static extern bool HidD_FreePreparsedData(IntPtr data);
  [DllImport("hid.dll")] [return: MarshalAs(UnmanagedType.U1)] static extern bool HidD_GetProductString(SafeFileHandle device, byte[] text, uint size);
  [DllImport("hid.dll")] static extern int HidP_GetCaps(IntPtr data, [Out] ushort[] caps);
  [DllImport("hid.dll")] static extern uint HidP_MaxUsageListLength(int type, ushort page, IntPtr data);
  [DllImport("hid.dll")] static extern int HidP_GetUsages(int type, ushort page, ushort link, [Out] ushort[] usages, ref uint count, IntPtr data, byte[] report, uint length);
  [DllImport("winmm.dll")] static extern uint joyGetPosEx(uint id, ref JoyInfo info);
  [DllImport("winmm.dll")] static extern uint joyGetDevCapsW(UIntPtr id, byte[] caps, uint size);

  // presses as "VID:PID;number" (counted from 0)
  public static readonly ConcurrentQueue<string> Presses = new ConcurrentQueue<string>();
  static readonly Dictionary<string, string> open = new Dictionary<string, string>(); // path -> VID:PID
  static readonly Dictionary<int, uint> old = new Dictionary<int, uint>(); // winmm device -> button state
  static readonly Dictionary<int, string> oldId = new Dictionary<int, string>();
  static readonly Dictionary<string, KeyValuePair<string, bool[]>> held = new Dictionary<string, KeyValuePair<string, bool[]>>(); // path|report -> VID:PID and button state
  public static bool ReadNames = false; // product names are read only by Setup
  static readonly Dictionary<string, string> names = new Dictionary<string, string>(); // VID:PID -> product name
  static readonly Dictionary<string, uint> counts = new Dictionary<string, uint>(); // VID:PID -> number of buttons
  static readonly Dictionary<string, string> failed = new Dictionary<string, string>(); // path -> why it could not be opened
  const int Success = 0x00110000;

  public static void Scan() {
    uint count = 0, item = (uint)Marshal.SizeOf(typeof(RawDevice));
    GetRawInputDeviceList(null, ref count, item);
    if (count > 0) {
      RawDevice[] list = new RawDevice[count];
      uint got = GetRawInputDeviceList(list, ref count, item);
      if (got != 0xFFFFFFFF) for (int i = 0; i < got; i++) if (list[i].type == 2) TryOpen(list[i].handle);
    }
    for (int i = 0; i < 16; i++) {
      byte[] caps = new byte[728]; JoyInfo info = NewInfo();
      if (joyGetPosEx((uint)i, ref info) != 0 || joyGetDevCapsW((UIntPtr)(uint)i, caps, 728) != 0) { old.Remove(i); oldId.Remove(i); continue; }
      oldId[i] = BitConverter.ToUInt16(caps, 0).ToString("X4") + ":" + BitConverter.ToUInt16(caps, 2).ToString("X4");
      if (!old.ContainsKey(i)) old[i] = info.buttons;
    }
  }
  static JoyInfo NewInfo() { JoyInfo i = new JoyInfo(); i.size = 52; i.flags = 0x80; return i; }

  static void TryOpen(IntPtr device) {
    byte[] info = new byte[32]; info[0] = 32; uint size = 32;
    uint r = GetRawInputDeviceInfo(device, 0x2000000b, info, ref size);
    if (r == 0xFFFFFFFF || r == 0) return;
    int page = BitConverter.ToUInt16(info, 20), usage = BitConverter.ToUInt16(info, 22);
    if (page != 1 || (usage != 4 && usage != 5 && usage != 8)) return; // joystick, gamepad and multi-axis controller only
    string id = ((ushort)BitConverter.ToUInt32(info, 8)).ToString("X4") + ":" + ((ushort)BitConverter.ToUInt32(info, 12)).ToString("X4");
    uint chars = 0; GetRawInputDeviceInfo(device, 0x20000007, null, ref chars);
    if (chars == 0) return;
    byte[] raw = new byte[(chars + 1) * 2]; GetRawInputDeviceInfo(device, 0x20000007, raw, ref chars);
    string path = Encoding.Unicode.GetString(raw).Split('\0')[0];
    lock (open) { if (open.ContainsKey(path)) return; }
    SafeFileHandle file = CreateFile(path, 0x80000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
    if (file.IsInvalid) { failed[path] = id + " cannot be opened, error " + Marshal.GetLastWin32Error(); return; }
    IntPtr data;
    if (!HidD_GetPreparsedData(file, out data)) { file.Close(); return; }
    ushort[] caps = new ushort[32];
    uint max = HidP_MaxUsageListLength(0, 9, data);
    if (HidP_GetCaps(data, caps) != Success || caps[2] == 0 || max == 0) { failed[path] = id + " has no buttons"; HidD_FreePreparsedData(data); file.Close(); return; }
    failed.Remove(path); uint known; if (!counts.TryGetValue(id, out known) || known < max) counts[id] = max;
    if (ReadNames && !names.ContainsKey(id)) {
      byte[] text = new byte[252]; string name = ""; try { if (HidD_GetProductString(file, text, 252)) name = Encoding.Unicode.GetString(text).Split('\0')[0].Replace('|', ' ').Trim(); } catch (Exception) { } // the name is only for display
      names[id] = name;
    }
    lock (open) open[path] = id;
    Thread t = new Thread(delegate() { Read(path, id, file, data, caps[2], max); }); t.IsBackground = true; t.Start();
  }

  static void Read(string path, string id, SafeFileHandle file, IntPtr data, int length, uint max) {
    byte[] report = new byte[length]; ushort[] usages = new ushort[max];
    Dictionary<byte, bool[]> states = new Dictionary<byte, bool[]>(); // separately for each report id
    uint read;
    while (ReadFile(file, report, (uint)length, out read, IntPtr.Zero) && read > 0) {
      uint count = max;
      if (HidP_GetUsages(0, 9, 0, usages, ref count, data, report, (uint)length) != Success) continue;
      bool[] now = new bool[1024];
      for (int i = 0; i < count; i++) if (usages[i] > 0 && usages[i] <= 1024) now[usages[i] - 1] = true;
      bool[] before;
      if (states.TryGetValue(report[0], out before)) for (int i = 0; i < 1024; i++) if (now[i] && !before[i]) Presses.Enqueue(id + ";" + i);
      states[report[0]] = now; lock (held) held[path + "|" + report[0]] = new KeyValuePair<string, bool[]>(id, now); // the first report is only the starting state
    }
    lock (open) open.Remove(path);
    lock (held) foreach (byte n in states.Keys) held.Remove(path + "|" + n);
    HidD_FreePreparsedData(data); file.Close();
  }

  // is the button "VID:PID;number" down right now? (a rotary in a fixed position mode holds the button of its position)
  public static bool Held(string press) {
    string[] p = press.Split(';'); int b; if (p.Length != 2 || !int.TryParse(p[1], out b) || b < 0 || b >= 1024) return false;
    bool known = false;
    lock (held) foreach (KeyValuePair<string, bool[]> h in held.Values) if (h.Key == p[0]) { known = true; if (h.Value[b]) return true; }
    if (known || b > 31) return false;
    foreach (int i in old.Keys) if (oldId[i] == p[0] && (old[i] & (1u << b)) != 0) return true;
    return false;
  }

  // fallback for devices that are not open through HID
  public static void Poll() {
    foreach (int i in new List<int>(old.Keys)) {
      bool hid; lock (open) hid = open.ContainsValue(oldId[i]);
      JoyInfo info = NewInfo(); if (joyGetPosEx((uint)i, ref info) != 0) { old.Remove(i); continue; }
      uint down = info.buttons & ~old[i]; old[i] = info.buttons;
      if (!hid) for (int b = 0; b < 32; b++) if ((down & (1u << b)) != 0) Presses.Enqueue(oldId[i] + ";" + b);
    }
  }
  // connected devices as "VID:PID|name|buttons|HID or winmm"
  public static string[] Devices() {
    List<string> l = new List<string>(), ids = new List<string>();
    lock (open) foreach (string id in open.Values) if (!ids.Contains(id)) { ids.Add(id); l.Add(id + "|" + Name(id) + "|" + counts[id] + "|HID"); }
    foreach (int i in old.Keys) if (!ids.Contains(oldId[i])) { ids.Add(oldId[i]); l.Add(oldId[i] + "|" + Name(oldId[i]) + "|32|winmm"); }
    return l.ToArray();
  }
  public static string Name(string id) { string n; return names.TryGetValue(id, out n) ? n : ""; }
  public static string[] Failed() { return new List<string>(failed.Values).ToArray(); }
}
}
'@
# When the reader cannot start (antivirus, Windows policy), everything else keeps working without wheel buttons.
$script:WheelOk = $true
function Stop-Wheel($e) {
  if (-not $script:WheelOk) { return }
  $script:WheelOk = $false
  Write-Host (T 'blocked') -ForegroundColor Red; Write-Host ("$e" -split "`n")[0]; Write-Host (T 'blockedkeys') -ForegroundColor Yellow
}
if (-not ('LC.Wheel' -as [type])) {
  try { Add-Type -TypeDefinition $source -ErrorAction Stop } catch { Stop-Wheel $_.Exception.Message }
}

$script:nextScan = [DateTime]::MinValue
# Returns new presses "VID:PID;number" of all devices; looks for new devices every 5 s
function Get-Presses {
  if (-not $script:WheelOk) { return }
  try {
    if ([DateTime]::UtcNow -gt $script:nextScan) { [LC.Wheel]::Scan(); $script:nextScan = [DateTime]::UtcNow.AddSeconds(5) }
    [LC.Wheel]::Poll()
    $p = $null; while ([LC.Wheel]::Presses.TryDequeue([ref]$p)) { $p }
  } catch { Stop-Wheel $_.Exception.Message }
}
function Test-Held($press) { return $script:WheelOk -and [LC.Wheel]::Held($press) }
function Get-Devices { if ($script:WheelOk) { [LC.Wheel]::Devices() } }
function Get-Failed { if ($script:WheelOk) { [LC.Wheel]::Failed() } }
function Get-DeviceName($id) { if ($script:WheelOk) { return [LC.Wheel]::Name($id) } else { return '' } }
