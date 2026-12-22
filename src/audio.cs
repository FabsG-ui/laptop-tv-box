// Windows sound control for the TV box: volume level, mute, "is something playing", and keeping sound on the TV (HDMI).
using System;
using System.Runtime.InteropServices;

namespace TVAudio {
  [StructLayout(LayoutKind.Sequential)] public struct PKey { public Guid fmt; public int pid; }
  [StructLayout(LayoutKind.Explicit)] public struct PropVar { [FieldOffset(0)] public short vt; [FieldOffset(8)] public IntPtr p; [FieldOffset(16)] public IntPtr pad; }

  [ComImport, Guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IPropertyStore { int GetCount(out int c); int GetAt(int i, out PKey k); int GetValue(ref PKey k, out PropVar v); }

  [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDevice {
    int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
    int OpenPropertyStore(int access, out IPropertyStore s);
    int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
    int GetState(out int s);
  }
  [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDeviceCollection { int GetCount(out int c); int Item(int i, out IMMDevice d); }
  [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDeviceEnumerator {
    int EnumAudioEndpoints(int flow, int mask, out IMMDeviceCollection c);
    int GetDefaultAudioEndpoint(int flow, int role, out IMMDevice d);
  }
  [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator { }

  [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioEndpointVolume {
    int RegisterControlChangeNotify(IntPtr p); int UnregisterControlChangeNotify(IntPtr p); int GetChannelCount(out int c);
    int SetMasterVolumeLevel(float l, ref Guid g); int SetMasterVolumeLevelScalar(float l, ref Guid g);
    int GetMasterVolumeLevel(out float l); int GetMasterVolumeLevelScalar(out float l);
    int SetChannelVolumeLevel(int ch, float l, ref Guid g); int SetChannelVolumeLevelScalar(int ch, float l, ref Guid g);
    int GetChannelVolumeLevel(int ch, out float l); int GetChannelVolumeLevelScalar(int ch, out float l);
    int SetMute([MarshalAs(UnmanagedType.Bool)] bool m, ref Guid g); int GetMute([MarshalAs(UnmanagedType.Bool)] out bool m);
  }
  [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioMeterInformation { int GetPeakValue(out float p); }

  [ComImport, Guid("f8679f50-850a-41cf-9c72-430f290290c8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IPolicyConfig {
    int U1(); int U2(); int U3(); int U4(); int U5(); int U6(); int U7(); int U8(); int U9(); int U10();
    int SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string id, int role);
  }
  [ComImport, Guid("870af99c-171d-4f9e-af0d-e63df40c2bc9")] class PolicyConfigClient { }

  public static class Sound {
    static IMMDevice Default() { IMMDevice d; ((IMMDeviceEnumerator)new MMDeviceEnumerator()).GetDefaultAudioEndpoint(0, 1, out d); return d; }
    static IAudioEndpointVolume Vol() { var g = typeof(IAudioEndpointVolume).GUID; object o; Default().Activate(ref g, 23, IntPtr.Zero, out o); return (IAudioEndpointVolume)o; }
    public static int Level() { float l; Vol().GetMasterVolumeLevelScalar(out l); return (int)Math.Round(l * 100); }
    public static void SetLevel(int pct) { var g = Guid.Empty; Vol().SetMasterVolumeLevelScalar(Math.Max(0, Math.Min(100, pct)) / 100f, ref g); }
    public static bool Muted() { bool m; Vol().GetMute(out m); return m; }
    public static void SetMute(bool m) { var g = Guid.Empty; Vol().SetMute(m, ref g); }
    public static float Peak() { var g = typeof(IAudioMeterInformation).GUID; object o; Default().Activate(ref g, 23, IntPtr.Zero, out o); float p; ((IAudioMeterInformation)o).GetPeakValue(out p); return p; }

    static string Name(IMMDevice d) {
      IPropertyStore s; d.OpenPropertyStore(0, out s);
      var k = new PKey { fmt = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"), pid = 14 }; PropVar v; s.GetValue(ref k, out v);
      return v.vt == 31 ? Marshal.PtrToStringUni(v.p) : "";
    }
    public static string DefaultName() { return Name(Default()); }
    public static string[] Outputs() {
      IMMDeviceCollection c; ((IMMDeviceEnumerator)new MMDeviceEnumerator()).EnumAudioEndpoints(0, 1, out c);
      int n; c.GetCount(out n); var r = new string[n];
      for (int i = 0; i < n; i++) { IMMDevice d; c.Item(i, out d); r[i] = Name(d); }
      return r;
    }
    // If a TV/HDMI output is connected but sound goes elsewhere (e.g. the laptop speakers after the TV slept), move it back to the TV.
    public static string PreferTv(string pattern) {
      var rx = new System.Text.RegularExpressions.Regex(pattern, System.Text.RegularExpressions.RegexOptions.IgnoreCase);
      if (rx.IsMatch(DefaultName())) return null;
      IMMDeviceCollection c; ((IMMDeviceEnumerator)new MMDeviceEnumerator()).EnumAudioEndpoints(0, 1, out c);
      int n; c.GetCount(out n);
      for (int i = 0; i < n; i++) {
        IMMDevice d; c.Item(i, out d); var nm = Name(d);
        if (rx.IsMatch(nm)) { string id; d.GetId(out id); var pc = (IPolicyConfig)new PolicyConfigClient(); pc.SetDefaultEndpoint(id, 0); pc.SetDefaultEndpoint(id, 1); pc.SetDefaultEndpoint(id, 2); return nm; }
      }
      return null;
    }
  }
}
