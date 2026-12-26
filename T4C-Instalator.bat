<# : T4C MC - Vanocni instalator (dvojklik). Batch cast jen spusti PowerShell s timto souborem.
@echo off
setlocal
chcp 65001 >nul
title T4C MC - Vanocni instalator
set "T4C_SELF=%~f0"
set "T4C_DIR=%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -Command ". ([ScriptBlock]::Create([IO.File]::ReadAllText($env:T4C_SELF, [Text.Encoding]::UTF8)))"
if errorlevel 1 (
  echo.
  echo Instalator skoncil s chybou. Podrobnosti jsou v souboru T4C-instalator.log
  pause
)
endlocal
exit /b
#>


# ============================================================================
#  T4C MC - Vánoční instalátor (PowerShell část)
#  Minecraft 1.20.1 + Forge 1.20.1-47.4.28. Bez admin práv, bez hesel a tokenů.
# ============================================================================
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch {}

$Cfg = @{
    McVersion    = '1.20.1'
    ForgeVersion = '47.4.28'
    ForgeId      = '1.20.1-forge-47.4.28'
    ForgeUrl     = 'https://maven.minecraftforge.net/net/minecraftforge/forge/1.20.1-47.4.28/forge-1.20.1-47.4.28-installer.jar'
    ForgeSha256  = 'd615397a6b2f1e99d4b454e2db2b4ca2e94be91d5e0243c8c7e023d965db39e7'
    JavaApi      = 'https://api.adoptium.net/v3/assets/latest/17/hotspot?architecture=x64&image_type=jre&os=windows&vendor=eclipse'
    ServerName   = 'T4C MC'
    ServerIp     = 'mc.polednik.xyz'
    MapUrl       = 'map.polednik.xyz'
    VoicePort    = '55017'
}
$Here = if ($env:T4C_DIR) { $env:T4C_DIR.TrimEnd('\') } else { (Get-Location).Path }


# --- C# pomocníci: ANSI v konzoli, servers.dat (NBT), modId z jaru ---------
if (-not ('T4CNbt' -as [type])) {
Add-Type -ReferencedAssemblies System.IO.Compression, System.IO.Compression.FileSystem -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

public class NbtTag { public byte Type; public string Name; public object Value; public byte ListType; }

public static class T4CNbt {
    static byte[] RB(BinaryReader r, int n) { byte[] b = r.ReadBytes(n); if (b.Length != n) throw new EndOfStreamException(); if (BitConverter.IsLittleEndian) Array.Reverse(b); return b; }
    static string RStr(BinaryReader r) { int len = BitConverter.ToUInt16(RB(r, 2), 0); return Encoding.UTF8.GetString(r.ReadBytes(len)); }
    static object RPayload(BinaryReader r, byte t, NbtTag owner) {
        switch (t) {
            case 1: return r.ReadSByte();
            case 2: return BitConverter.ToInt16(RB(r, 2), 0);
            case 3: return BitConverter.ToInt32(RB(r, 4), 0);
            case 4: return BitConverter.ToInt64(RB(r, 8), 0);
            case 5: return BitConverter.ToSingle(RB(r, 4), 0);
            case 6: return BitConverter.ToDouble(RB(r, 8), 0);
            case 7: { int n = BitConverter.ToInt32(RB(r, 4), 0); return r.ReadBytes(n); }
            case 8: return RStr(r);
            case 9: {
                byte lt = r.ReadByte(); int n = BitConverter.ToInt32(RB(r, 4), 0);
                var list = new List<NbtTag>();
                for (int i = 0; i < n; i++) { var c = new NbtTag(); c.Type = lt; c.Name = ""; c.Value = RPayload(r, lt, c); list.Add(c); }
                owner.ListType = lt; return list;
            }
            case 10: {
                var list = new List<NbtTag>();
                while (true) { byte ct = r.ReadByte(); if (ct == 0) break; var c = new NbtTag(); c.Type = ct; c.Name = RStr(r); c.Value = RPayload(r, ct, c); list.Add(c); }
                return list;
            }
            case 11: { int n = BitConverter.ToInt32(RB(r, 4), 0); var a = new int[n]; for (int i = 0; i < n; i++) a[i] = BitConverter.ToInt32(RB(r, 4), 0); return a; }
            case 12: { int n = BitConverter.ToInt32(RB(r, 4), 0); var a = new long[n]; for (int i = 0; i < n; i++) a[i] = BitConverter.ToInt64(RB(r, 8), 0); return a; }
        }
        throw new InvalidDataException("Neznamy NBT tag " + t);
    }
    static void WB(BinaryWriter w, byte[] b) { if (BitConverter.IsLittleEndian) Array.Reverse(b); w.Write(b); }
    static void WStr(BinaryWriter w, string s) { byte[] u = Encoding.UTF8.GetBytes(s); WB(w, BitConverter.GetBytes((ushort)u.Length)); w.Write(u); }
    static void WPayload(BinaryWriter w, NbtTag t) {
        switch (t.Type) {
            case 1: w.Write((sbyte)t.Value); break;
            case 2: WB(w, BitConverter.GetBytes((short)t.Value)); break;
            case 3: WB(w, BitConverter.GetBytes((int)t.Value)); break;
            case 4: WB(w, BitConverter.GetBytes((long)t.Value)); break;
            case 5: WB(w, BitConverter.GetBytes((float)t.Value)); break;
            case 6: WB(w, BitConverter.GetBytes((double)t.Value)); break;
            case 7: { var a = (byte[])t.Value; WB(w, BitConverter.GetBytes(a.Length)); w.Write(a); break; }
            case 8: WStr(w, (string)t.Value); break;
            case 9: { var l = (List<NbtTag>)t.Value; w.Write(t.ListType); WB(w, BitConverter.GetBytes(l.Count)); foreach (var c in l) WPayload(w, c); break; }
            case 10: { foreach (var c in (List<NbtTag>)t.Value) { w.Write(c.Type); WStr(w, c.Name); WPayload(w, c); } w.Write((byte)0); break; }
            case 11: { var a = (int[])t.Value; WB(w, BitConverter.GetBytes(a.Length)); foreach (var x in a) WB(w, BitConverter.GetBytes(x)); break; }
            case 12: { var a = (long[])t.Value; WB(w, BitConverter.GetBytes(a.Length)); foreach (var x in a) WB(w, BitConverter.GetBytes(x)); break; }
        }
    }
    static NbtTag S(string n, string v) { var t = new NbtTag(); t.Type = 8; t.Name = n; t.Value = v; return t; }

    // Vrati "created" / "added" / "exists". Existujici servery zustanou, puvodni soubor se zazalohuje.
    public static string AddServer(string path, string name, string ip) {
        bool existed = File.Exists(path) && new FileInfo(path).Length > 0;
        NbtTag root;
        if (existed) {
            using (var fs = File.OpenRead(path)) {
                Stream s = fs; int b1 = fs.ReadByte(), b2 = fs.ReadByte(); fs.Position = 0;
                if (b1 == 0x1f && b2 == 0x8b) s = new GZipStream(fs, CompressionMode.Decompress);
                var r = new BinaryReader(s);
                if (r.ReadByte() != 10) throw new InvalidDataException("servers.dat nema ocekavany format");
                root = new NbtTag(); root.Type = 10; root.Name = RStr(r); root.Value = RPayload(r, 10, root);
            }
        } else { root = new NbtTag(); root.Type = 10; root.Name = ""; root.Value = new List<NbtTag>(); }
        var top = (List<NbtTag>)root.Value;
        NbtTag servers = top.Find(x => x.Name == "servers" && x.Type == 9);
        if (servers == null) { servers = new NbtTag(); servers.Type = 9; servers.Name = "servers"; servers.ListType = 10; servers.Value = new List<NbtTag>(); top.Add(servers); }
        if (servers.ListType == 0) servers.ListType = 10;
        if (servers.ListType != 10) throw new InvalidDataException("servers.dat ma neocekavany seznam serveru");
        string host = ip.Split(':')[0].Trim().ToLowerInvariant();
        foreach (var s in (List<NbtTag>)servers.Value) {
            var ipTag = ((List<NbtTag>)s.Value).Find(x => x.Name == "ip" && x.Type == 8);
            if (ipTag != null && ((string)ipTag.Value).Trim().ToLowerInvariant().Split(':')[0] == host) return "exists";
        }
        var entry = new NbtTag(); entry.Type = 10; entry.Name = ""; entry.Value = new List<NbtTag> { S("name", name), S("ip", ip) };
        ((List<NbtTag>)servers.Value).Add(entry);
        string tmp = path + ".t4c-tmp";
        using (var fs = File.Create(tmp)) { var w = new BinaryWriter(fs); w.Write((byte)10); WStr(w, root.Name); WPayload(w, root); w.Flush(); }
        if (existed) File.Replace(tmp, path, path + ".t4c-zaloha"); else File.Move(tmp, path);
        return existed ? "added" : "created";
    }

    // Pro testy: seznam "jmeno|ip" ze servers.dat
    public static string[] ListServers(string path) {
        var res = new List<string>();
        using (var fs = File.OpenRead(path)) {
            var r = new BinaryReader(fs); r.ReadByte(); var root = new NbtTag(); root.Type = 10; root.Name = RStr(r); root.Value = RPayload(r, 10, root);
            var servers = ((List<NbtTag>)root.Value).Find(x => x.Name == "servers");
            if (servers != null) foreach (var s in (List<NbtTag>)servers.Value) {
                var l = (List<NbtTag>)s.Value; var n = l.Find(x => x.Name == "name"); var i = l.Find(x => x.Name == "ip");
                res.Add((n == null ? "" : (string)n.Value) + "|" + (i == null ? "" : (string)i.Value));
            }
        }
        return res.ToArray();
    }
}

public static class T4CJar {
    // modId(y) z META-INF/mods.toml, u Fabric jaru "fabric:<id>". Prazdne pole = nezname.
    public static string[] ModIds(string jar) {
        var ids = new List<string>();
        try {
            using (var z = ZipFile.OpenRead(jar)) {
                var e = z.GetEntry("META-INF/mods.toml");
                if (e != null) {
                    string t; using (var sr = new StreamReader(e.Open())) t = sr.ReadToEnd();
                    foreach (string blk in Regex.Split(t, @"\[\[")) {
                        if (!Regex.IsMatch(blk, @"^\s*mods\s*\]\]")) continue;
                        var m = Regex.Match(blk, "modId\\s*=\\s*\"([^\"]+)\"");
                        if (m.Success && !ids.Contains(m.Groups[1].Value)) ids.Add(m.Groups[1].Value);
                    }
                }
                var f = z.GetEntry("fabric.mod.json");
                if (ids.Count == 0 && f != null) {
                    string t; using (var sr = new StreamReader(f.Open())) t = sr.ReadToEnd();
                    var m = Regex.Match(t, "\"id\"\\s*:\\s*\"([^\"]+)\"");
                    if (m.Success) ids.Add("fabric:" + m.Groups[1].Value);
                }
            }
        } catch { }
        return ids.ToArray();
    }
}
'@
}
Add-Type -AssemblyName System.Windows.Forms, System.Drawing


# --- Animovaná konzole (C#): sníh, logo, ohňostroj, progress bary, stahování ---
if (-not ('T4CUI' -as [type])) {
Add-Type -ReferencedAssemblies System.Drawing, PresentationCore, WindowsBase, System.Xaml, System.Web.Extensions -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Net;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

public class T4CLane { public string Name = ""; public long Done, Total; public int State; }

// Animovaná konzole: pixelové plátno (půlbloky = 2 pixely na znak), diff výstup, vlastní vlákno.
public static class T4CUI {
    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll")] static extern bool GetConsoleMode(IntPtr h, out uint m);
    [DllImport("kernel32.dll")] static extern bool SetConsoleMode(IntPtr h, uint m);
    [DllImport("kernel32.dll")] static extern IntPtr GetConsoleWindow();
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder sb, int n);

    public const int M_INTRO = 0, M_MENU = 1, M_CHECK = 2, M_CONFIRM = 3, M_PROGRESS = 4, M_DONE = 5, M_ERROR = 6;
    static readonly object L = new object();
    static Thread th; static volatile bool run; static Stream so;
    public static bool Fancy, Lite, Running;
    static uint inMode0, outMode0; static bool modesSaved;

    static int W, H, PH;
    static int[] pix, sky;
    static char[] ch, oc; static int[] fg, bg, ofg, obg;
    static bool full = true;
    static double T, introT0;
    static readonly Random R = new Random(7);

    struct Flake { public double X, Y, V, A, F, P; public int Layer; }
    struct CFlake { public double X, Y, V, P; public char C; }
    struct Spark { public double X, Y, VX, VY, Life, Max, TY; public int C; public bool Rocket; }
    static Flake[] flakes = new Flake[0];
    static CFlake[] cflakes = new CFlake[0];
    static double[] ground = new double[0];
    static int[] starX = new int[0], starY = new int[0]; static double[] starP = new double[0];
    static List<Spark> sparks = new List<Spark>();
    static double nextRocket;

    static int mode = M_INTRO;
    static double panelA;
    static string pTitle = "", pHint = "", pHead = "", footer = "", subtitle = "";
    static string[] pInfo = new string[0], pItems = new string[0], pButtons = new string[0], pLines = new string[0];
    static bool[] pChk = new bool[0];
    static int pSel, pBtn, pCols = 2;
    static string[] steps = new string[0]; static int stepIdx = -1;
    static string task = ""; static double taskPct = -1, taskShown;
    static long bDone, bTotal; static int fDone, fTotal; static double speed, spT, spB;
    static T4CLane[] lanes = new T4CLane[0];
    static readonly List<string[]> logs = new List<string[]>();
    static Queue<ConsoleKey> script; static int scriptDelay = 650;

    static readonly int GOLD = C(255, 205, 80), CREAM = C(238, 232, 216), DIM = C(130, 142, 156), WHITE = C(255, 255, 255),
        PANELC = C(8, 16, 24), GREENC = C(90, 225, 125), REDC = C(240, 80, 80);

    // ---------- barvy ----------
    static int Cl(int v) { return v < 0 ? 0 : (v > 255 ? 255 : v); }
    static int C(int r, int g, int b) { return (Cl(r) << 16) | (Cl(g) << 8) | Cl(b); }
    static int Mix(int a, int b, double t) {
        if (t <= 0) return a; if (t >= 1) return b;
        int ar = a >> 16 & 255, ag = a >> 8 & 255, ab = a & 255, br = b >> 16 & 255, bgc = b >> 8 & 255, bb = b & 255;
        return C((int)(ar + (br - ar) * t + .5), (int)(ag + (bgc - ag) * t + .5), (int)(ab + (bb - ab) * t + .5));
    }
    static double Clamp01(double v) { return v < 0 ? 0 : (v > 1 ? 1 : v); }
    static void PSet(int x, int y, int c) { if (x < 0 || y < 0 || x >= W || y >= PH) return; pix[y * W + x] = c; }
    static void Blend(int x, int y, int c, double a) { if (x < 0 || y < 0 || x >= W || y >= PH || a <= 0) return; int i = y * W + x; pix[i] = Mix(pix[i], c, a); }
    static string G(string fancy, string plain) { return Fancy ? fancy : plain; }
    static double Bounce(double p) {
        if (p < 1 / 2.75) return 7.5625 * p * p;
        if (p < 2 / 2.75) { p -= 1.5 / 2.75; return 7.5625 * p * p + .75; }
        if (p < 2.5 / 2.75) { p -= 2.25 / 2.75; return 7.5625 * p * p + .9375; }
        p -= 2.625 / 2.75; return 7.5625 * p * p + .984375;
    }
    static double EaseOut(double p) { p = Clamp01(p); return 1 - (1 - p) * (1 - p) * (1 - p); }

    // ---------- logo (pixelový font, 10 px vysoký) ----------
    static readonly string[][] GL = {
        new[] { "##########", "##########", "   ####", "   ####", "   ####", "   ####", "   ####", "   ####", "   ####", "   ####" },
        new[] { "###   ###", "###   ###", "###   ###", "###   ###", "#########", "#########", "      ###", "      ###", "      ###", "      ###" },
        new[] { "  #######", " ########", "###", "###", "###", "###", "###", "###", " ########", "  #######" },
        new[] { "###     ###", "####   ####", "##### #####", "###########", "### ### ###", "###  #  ###", "###     ###", "###     ###", "###     ###", "###     ###" },
        new[] { "  #######", " ########", "###", "###", "###", "###", "###", "###", " ########", "  #######" } };
    static readonly int[] GX = { 0, 12, 23, 38, 51 };
    const int LOGOW = 61;

    static void Resize(int w, int h) {
        W = Math.Max(20, w); H = Math.Max(10, h); PH = H * 2; int n = W * H;
        pix = new int[W * PH]; sky = new int[PH];
        ch = new char[n]; fg = new int[n]; bg = new int[n]; oc = new char[n]; ofg = new int[n]; obg = new int[n];
        full = true;
        for (int y = 0; y < PH; y++) {
            double t = (double)y / PH;
            sky[y] = t < 0.6 ? Mix(C(4, 7, 24), C(13, 24, 52), t / 0.6) : Mix(C(13, 24, 52), C(24, 42, 62), (t - 0.6) / 0.4);
        }
        int nf = Math.Max(30, W * PH / (Lite ? 60 : 36)); flakes = new Flake[nf];
        for (int i = 0; i < nf; i++) flakes[i] = NewFlake(true);
        int nc = Math.Max(5, W / 8); cflakes = new CFlake[nc];
        for (int i = 0; i < nc; i++) cflakes[i] = NewCFlake(true);
        ground = new double[W];
        for (int x = 0; x < W; x++) ground[x] = 3 + 1.2 * Math.Sin(x * 0.13) + 0.8 * Math.Sin(x * 0.051 + 1);
        int ns = W / 3; starX = new int[ns]; starY = new int[ns]; starP = new double[ns];
        for (int i = 0; i < ns; i++) { starX[i] = R.Next(W); starY[i] = R.Next(Math.Max(1, (int)(PH * 0.42))); starP[i] = R.NextDouble() * 6.28; }
    }
    static Flake NewFlake(bool anyY) {
        Flake f = new Flake(); f.Layer = R.Next(3); f.X = R.NextDouble() * W; f.Y = anyY ? R.NextDouble() * PH : -2 - R.NextDouble() * 6;
        f.V = (f.Layer == 0 ? 4 : f.Layer == 1 ? 8 : 13) + R.NextDouble() * 4; f.A = 0.3 + R.NextDouble() * (1 + f.Layer);
        f.F = 0.5 + R.NextDouble() * 1.5; f.P = R.NextDouble() * 6.28; return f;
    }
    static CFlake NewCFlake(bool anyY) {
        CFlake f = new CFlake(); f.X = R.NextDouble() * W; f.Y = anyY ? R.NextDouble() * H : -1; f.V = 1.2 + R.NextDouble() * 1.8;
        f.P = R.NextDouble() * 6.28; f.C = R.Next(3) == 0 ? '*' : (R.Next(2) == 0 ? '·' : '•'); return f;
    }

    // ---------- simulace ----------
    static void Update(double dt) {
        T += dt;
        double wind = 2.5 * Math.Sin(T * 0.23) + 1.0 * Math.Sin(T * 0.61);
        for (int i = 0; i < flakes.Length; i++) {
            Flake f = flakes[i];
            f.Y += f.V * dt; f.X += wind * dt * (0.4 + f.Layer * 0.3);
            if (f.X < 0) f.X += W; if (f.X >= W) f.X -= W;
            int gx = (((int)Math.Round(f.X + f.A * Math.Sin(T * f.F + f.P))) % W + W) % W;
            if (f.Y >= PH - ground[gx]) {
                if (ground[gx] < 9) { ground[gx] += f.Layer == 2 ? 0.10 : 0.04; if (gx > 0) ground[gx - 1] += 0.02; if (gx < W - 1) ground[gx + 1] += 0.02; }
                f = NewFlake(false);
            }
            flakes[i] = f;
        }
        for (int i = 0; i < cflakes.Length; i++) {
            CFlake f = cflakes[i]; f.Y += f.V * dt; f.X += wind * dt * 0.3 + Math.Sin(T * 0.8 + f.P) * dt * 0.6;
            if (f.X < 0) f.X += W; if (f.X >= W) f.X -= W;
            if (f.Y >= H - 2) f = NewCFlake(false);
            cflakes[i] = f;
        }
        if (lanes.Length > 0 && bTotal > 0) taskPct = Clamp01((double)Interlocked.Read(ref bDone) / bTotal);
        double k = 1 - Math.Exp(-dt * 7);
        if (taskPct >= 0) taskShown += (taskPct - taskShown) * k;
        panelA += ((mode == M_INTRO ? 0 : 1) - panelA) * (1 - Math.Exp(-dt * 6));
        if (T - spT >= 0.5) {
            long b = Interlocked.Read(ref bDone); double s = Math.Max(0, (b - spB) / (T - spT));
            speed = speed <= 0 ? s : speed * 0.6 + s * 0.4; spT = T; spB = b;
        }
        if (mode == M_DONE && T >= nextRocket) {
            Spark r = new Spark(); r.Rocket = true; r.X = W * 0.08 + R.NextDouble() * W * 0.84; r.Y = Math.Min(PH - 4, 21);
            r.TY = 2 + R.NextDouble() * 12; r.VY = -Math.Sqrt(2 * 18 * Math.Max(4, r.Y - r.TY)); r.VX = (R.NextDouble() - 0.5) * 4;
            r.Life = r.Max = 9; r.C = GOLD; sparks.Add(r); nextRocket = T + 0.3 + R.NextDouble() * 0.8;
        }
        int[] pal = { C(255, 210, 90), C(255, 70, 80), C(90, 240, 130), C(240, 240, 255), C(255, 120, 220), C(90, 220, 255) };
        for (int i = sparks.Count - 1; i >= 0; i--) {
            Spark s = sparks[i];
            s.X += s.VX * dt; s.Y += s.VY * dt; s.Life -= dt;
            if (s.Rocket) {
                s.VY += 18 * dt;
                if (s.VY >= -2 || s.Y <= s.TY) {
                    int col = pal[R.Next(pal.Length)], n = 36 + R.Next(30);
                    for (int j = 0; j < n; j++) {
                        double ang = 6.2832 * j / n + R.NextDouble() * 0.2, sp = 12 + R.NextDouble() * 20;
                        Spark p = new Spark(); p.X = s.X; p.Y = s.Y; p.VX = Math.Cos(ang) * sp * 1.25; p.VY = Math.Sin(ang) * sp;
                        p.Life = p.Max = 1.2 + R.NextDouble() * 1.0; p.C = R.Next(5) == 0 ? WHITE : col; sparks.Add(p);
                    }
                    sparks.RemoveAt(i); continue;
                }
            } else { s.VY += 20 * dt; s.VX *= 1 - 0.9 * dt; s.VY *= 1 - 0.4 * dt; }
            if (s.Life <= 0) { sparks.RemoveAt(i); continue; }
            sparks[i] = s;
        }
    }

    // ---------- kreslení ----------
    static void Compose() {
        for (int y = 0; y < PH; y++) { int c = sky[y], o = y * W; for (int x = 0; x < W; x++) pix[o + x] = c; }
        if (!Lite) Aurora();
        for (int i = 0; i < starX.Length; i++) Blend(starX[i], starY[i], WHITE, Math.Round((0.2 + 0.4 * (0.5 + 0.5 * Math.Sin(T * 1.7 + starP[i]))) * 8) / 8);
        int logoX = (W - LOGOW) / 2, logoY = 2;
        bool trees = W >= 104 && H >= 24;
        if (trees) { Tree(logoX - 14, 1, 19, 0); Tree(logoX + LOGOW + 13, 1, 19, 1); }
        if (W >= LOGOW + 2) { Logo(logoX, logoY); Candy(logoX, logoY + 12); }
        foreach (Spark s in sparks) {
            double a = s.Rocket ? 1 : Clamp01(s.Life / s.Max);
            Blend((int)s.X, (int)s.Y, s.C, a);
            if (s.Rocket) { Blend((int)s.X, (int)s.Y + 1, GOLD, 0.5); Blend((int)s.X, (int)s.Y + 2, GOLD, 0.25); }
            else Blend((int)(s.X - s.VX * 0.05), (int)(s.Y - s.VY * 0.05), s.C, a * 0.35);
        }
        foreach (Flake f in flakes) {
            int x = (((int)Math.Round(f.X + f.A * Math.Sin(T * f.F + f.P))) % W + W) % W;
            int y0 = (int)Math.Floor(f.Y); double fr = f.Y - y0, br = f.Layer == 0 ? 0.35 : f.Layer == 1 ? 0.6 : 0.95;
            Blend(x, y0, WHITE, br * (1 - fr)); Blend(x, y0 + 1, WHITE, br * fr);
        }
        for (int x = 0; x < W; x++) {
            double gh = ground[x], top = PH - gh; int ty = (int)Math.Floor(top);
            for (int y = Math.Max(0, ty); y < PH; y++) {
                int c = Mix(C(236, 242, 252), C(160, 178, 206), Clamp01((y - top) / 9));
                if (y == ty) Blend(x, y, C(250, 252, 255), 1 - (top - ty)); else PSet(x, y, c);
            }
        }
        for (int cy = 0; cy < H; cy++) for (int x = 0; x < W; x++) {
            int top = pix[(2 * cy) * W + x], bot = pix[(2 * cy + 1) * W + x], i = cy * W + x;
            if (top == bot) { ch[i] = ' '; bg[i] = top; fg[i] = top; } else { ch[i] = '▀'; fg[i] = top; bg[i] = bot; }
        }
        Subtitle(logoX, 8);
        int pw = Math.Min(W - 4, 100), px0 = (W - pw) / 2;
        foreach (CFlake f in cflakes) {
            int x = (int)f.X, y = (int)f.Y;
            if (y < 0 || y >= H - 2 || x < 0 || x >= W) continue;
            if (y <= 8 && x >= logoX - 1 && x <= logoX + LOGOW + 1) continue;
            if (panelA > 0.1 && y >= PanelTop() && x >= px0 && x < px0 + pw) continue;
            int i = y * W + x; int b = CellBg(i); ch[i] = f.C; fg[i] = Mix(b, WHITE, 0.85); bg[i] = b;
        }
        if (W < 60 || H < 20) { Center(H / 2, "Zvětši prosím okno (aspoň 80 × 26)", GOLD); return; }
        Panel();
    }

    static void Aurora() {
        int maxY = Math.Min(PH, 26);
        for (int x = 0; x < W; x++) {
            double c1 = 8 + 3 * Math.Sin(x * 0.045 + T * 0.21) + 1.5 * Math.Sin(x * 0.13 - T * 0.37);
            double amp = 0.5 + 0.5 * Math.Sin(x * 0.027 + T * 0.15);
            for (int y = 0; y < maxY; y++) {
                double d = y - c1, a = Math.Exp(-d * d / (d < 0 ? 30 : 9)) * amp * 0.22;
                a = Math.Round(a * 20) / 20;
                if (a > 0) Blend(x, y, d < 0 ? C(110, 70, 200) : C(40, 220, 150), a);
            }
        }
    }

    static void Tree(int cx, int top, int h, int seed) {
        double grow = Clamp01((T - introT0 - 0.15) / 0.8);
        if (grow <= 0) return;
        int bodyTop = top + 3, bodyH = h - 6, tier = Math.Max(1, bodyH / 3);
        int[] baub = { C(235, 40, 50), C(255, 200, 60), C(70, 150, 255), C(255, 110, 200), C(240, 240, 255) };
        for (int r = 0; r <= bodyH; r++) {
            int ti = Math.Min(2, r / tier), w = r - ti * tier, hw = 1 + ti * 2 + (int)(w * 0.9), y = bodyTop + r;
            for (int dx = -hw; dx <= hw; dx++) {
                int c = Mix(C(72, 182, 92), C(10, 66, 32), (dx + hw) / (2.0 * hw + 0.01));
                if (w == 0 && ti > 0 && Math.Abs(dx) >= hw - 1) c = C(232, 238, 250);
                int hs = (r * 73 + (dx + 20) * 151 + seed * 97) & 1023;
                if (hs % 13 == 0 && Math.Abs(dx) < hw && r > 1) c = Mix(c, baub[(hs / 13 + (int)(T * 1.3)) % baub.Length], 0.65 + 0.35 * Math.Sin(T * 3 + hs));
                Blend(cx + dx, y, c, grow);
            }
        }
        for (int y = bodyTop + bodyH + 1; y <= top + h; y++) for (int dx = -1; dx <= 1; dx++) Blend(cx + dx, y, C(104, 64, 36), grow);
        double pulse = 0.6 + 0.4 * Math.Sin(T * 2.5 + seed * 2);
        for (int dy = -3; dy <= 3; dy++) for (int dx = -4; dx <= 4; dx++) {
            double d = Math.Sqrt(dx * dx + dy * dy); Blend(cx + dx, top + 1 + dy, C(255, 220, 120), Math.Max(0, 1 - d / 4) * 0.35 * pulse * grow);
        }
        int sc = Mix(GOLD, WHITE, pulse * 0.5);
        Blend(cx, top, sc, grow); Blend(cx - 1, top + 1, sc, grow); Blend(cx, top + 1, sc, grow); Blend(cx + 1, top + 1, sc, grow); Blend(cx, top + 2, sc, grow);
    }

    static void Logo(int X, int Y) {
        double it = T - introT0;
        double cyc = 4.5, ph = ((it - 2.0) % cyc + cyc) % cyc, shine = it < 2.0 ? 999 : (ph < 1.4 ? -12 + ph / 1.4 * (LOGOW + 24) : 999);
        for (int li = 0; li < GL.Length; li++) {
            double p = Clamp01((it - 0.1 - li * 0.12) / 0.75);
            if (p <= 0) continue;
            int off = (int)Math.Round(-(1 - Bounce(p)) * (Y + 14));
            string[] g = GL[li];
            bool gold = li < 3;
            int cTop = gold ? C(255, 238, 150) : C(255, 96, 96), cBot = gold ? C(232, 138, 22) : C(176, 18, 34);
            for (int gy = 0; gy < g.Length; gy++) for (int gx = 0; gx < g[gy].Length; gx++)
                if (g[gy][gx] == '#') PSet(X + GX[li] + gx + 1, Y + gy + off + 1, C(52, 6, 14));
            for (int gy = 0; gy < g.Length; gy++) for (int gx = 0; gx < g[gy].Length; gx++) {
                if (g[gy][gx] != '#') continue;
                int c = Mix(cTop, cBot, gy / 9.0);
                bool edge = gy == 0 || gx >= g[gy - 1].Length || g[gy - 1][gx] != '#';
                if (edge) c = Mix(c, WHITE, 0.3);
                double d = Math.Abs(GX[li] + gx + gy * 0.7 - shine);
                if (d < 4) c = Mix(c, WHITE, (1 - d / 4) * 0.85);
                PSet(X + GX[li] + gx, Y + gy + off, c);
            }
        }
    }

    static void Candy(int X, int y) {
        double p = EaseOut((T - introT0 - 1.0) / 0.6);
        if (p <= 0) return;
        int half = (int)(LOGOW / 2.0 * p), cx = X + LOGOW / 2, sh = (int)(T * 10);
        for (int x = cx - half; x <= cx + half; x++) for (int dy = 0; dy < 2; dy++) {
            int v = ((x + dy + sh) % 6 + 6) % 6;
            PSet(x, y + dy, v < 3 ? C(214, 28, 40) : C(246, 246, 246));
        }
    }

    static void Subtitle(int logoX, int row) {
        if (subtitle.Length == 0 || row >= H) return;
        int n = (int)Math.Max(0, (T - introT0 - 1.2) * 45); if (n <= 0) return;
        string s = subtitle.Length > W - 2 ? subtitle.Substring(0, W - 2) : subtitle;
        int x = (W - s.Length) / 2;
        for (int j = 0; j < s.Length && j < n; j++)
            Put(x + j, row, s[j].ToString(), Mix(CREAM, GOLD, 0.5 + 0.5 * Math.Sin(j * 0.25 - T * 2.5)));
    }

    static int CellBg(int i) { return ch[i] == '▀' ? Mix(fg[i], bg[i], 0.5) : bg[i]; }
    static void Put(int x, int y, string s, int c) {
        if (y < 0 || y >= H) return;
        for (int k = 0; k < s.Length; k++) {
            int xx = x + k; if (xx < 0 || xx >= W) continue;
            int i = y * W + xx; int b = CellBg(i); ch[i] = s[k]; fg[i] = c; bg[i] = b;
        }
    }
    static void Fill(int x, int y, int w, int c) { if (y < 0 || y >= H) return; for (int k = 0; k < w; k++) { int xx = x + k; if (xx < 0 || xx >= W) continue; int i = y * W + xx; ch[i] = ' '; bg[i] = c; fg[i] = c; } }
    static void Center(int y, string s, int c) { Put((W - s.Length) / 2, y, s, c); }
    static string Clip(string s, int n) { if (s == null) return ""; if (n <= 1) return ""; return s.Length <= n ? s : s.Substring(0, n - 1) + "…"; }
    static List<string> Wrap(string s, int w) {
        List<string> o = new List<string>();
        foreach (string para in (s ?? "").Replace("\r", "").Split('\n')) {
            string line = "";
            foreach (string word in para.Split(' ')) {
                if (line.Length == 0) line = word;
                else if (line.Length + 1 + word.Length <= w) line += " " + word;
                else { o.Add(line); line = word; }
                while (line.Length > w) { o.Add(line.Substring(0, w)); line = line.Substring(w); }
            }
            o.Add(line);
        }
        return o;
    }
    static void HiBar(int x, int y, int w) {
        if (y < 0 || y >= H) return;
        for (int k = 0; k < w; k++) { int xx = x + k; if (xx < 0 || xx >= W) continue; int i = y * W + xx; ch[i] = ' '; bg[i] = Mix(C(140, 16, 28), C(216, 66, 44), 0.5 + 0.5 * Math.Sin(k * 0.11 - T * 3.2)); }
    }

    // Panel roste podle obsahu; v malém okně vyjede přes logo, ať je vidět celý text.
    static int PanelTop() {
        int iw = Math.Min(W - 4, 100) - 6, need = 13;
        if (mode == M_DONE || mode == M_CONFIRM || mode == M_ERROR) {
            need = (mode == M_DONE && pHead.Length > 0 ? 2 : 0) + 6;
            foreach (string raw in pLines) need += Wrap(raw.TrimStart('!', '#', '~'), Math.Max(10, iw)).Count;
        }
        else if (mode == M_CHECK && pIds.Length > 0) need = 22;   // místo pro náhled z Modrinthu
        return Math.Max(1, Math.Min(10, H - 3 - need));
    }

    static void Panel() {
        if (panelA < 0.02) return;
        int pw = Math.Min(W - 4, 100), x0 = (W - pw) / 2, x1 = x0 + pw - 1, y0 = PanelTop(), y1 = H - 3;

        int bc = mode == M_ERROR ? C(235, 70, 70) : Mix(C(150, 112, 44), GOLD, 0.5 + 0.5 * Math.Sin(T * 1.6));
        for (int y = y0; y <= y1; y++) for (int x = x0; x <= x1; x++) { int i = y * W + x; int b = Mix(CellBg(i), PANELC, 0.87 * panelA); ch[i] = ' '; bg[i] = b; fg[i] = b; }
        for (int x = x0 + 1; x < x1; x++) { Put(x, y0, "─", bc); Put(x, y1, "─", bc); }
        for (int y = y0 + 1; y < y1; y++) { Put(x0, y, "│", bc); Put(x1, y, "│", bc); }
        Put(x0, y0, G("╭", "┌"), bc); Put(x1, y0, G("╮", "┐"), bc); Put(x0, y1, G("╰", "└"), bc); Put(x1, y1, G("╯", "┘"), bc);
        if (pTitle.Length > 0) Put(x0 + 2, y0, " " + Clip(pTitle, pw - 8) + " ", mode == M_ERROR ? REDC : GOLD);
        if (footer.Length > 0) { string f = " " + Clip(footer, pw - 8) + " "; Put(x1 - 1 - f.Length, y1, f, DIM); }
        if (panelA < 0.75) return;
        int ix = x0 + 3, iw = pw - 6, top = y0 + 2, bot = y1 - 1;
        if (mode == M_MENU) DrawMenu(ix, iw, top, bot);
        else if (mode == M_CHECK) DrawCheck(ix, iw, top, bot);
        else if (mode == M_PROGRESS) DrawProgress(ix, iw, top, bot);
        else if (mode == M_CONFIRM || mode == M_DONE || mode == M_ERROR) DrawDialog(ix, iw, top, bot);
    }

    static void DrawMenu(int ix, int iw, int y, int bot) {
        for (int k = 0; k < pInfo.Length && y < bot - 2; k++, y++) Put(ix, y, Clip(pInfo[k], iw), k == 0 ? CREAM : DIM);
        if (pInfo.Length > 0) y++;
        for (int k = 0; k < pItems.Length && y < bot - 1; k++, y++) {
            bool s = k == pSel;
            if (s) HiBar(ix - 1, y, iw + 2);
            Put(ix, y, (s ? G(" › ", " > ") : "   ") + Clip(pItems[k], iw - 4), s ? WHITE : CREAM);
        }
        Put(ix, bot, Clip(pHint, iw), DIM);
    }

    static void DrawCheck(int ix, int iw, int y, int bot) {
        for (int k = 0; k < pInfo.Length && y < bot - 2; k++, y++) Put(ix, y, Clip(pInfo[k], iw), DIM);
        if (pNotes.Length == pItems.Length && pSel >= 0 && pSel < pNotes.Length && y < bot - 2) Put(ix, y++, Clip(pNotes[pSel], iw), GOLD);
        if (pInfo.Length > 0) y++;
        int cols = iw >= 92 ? 3 : 2; pCols = cols; int cw = iw / cols;
        for (int k = 0; k < pItems.Length; k++) {
            int yy = y + k / cols, xx = ix + (k % cols) * cw;
            if (yy >= bot - 1) break;
            if (k == pSel) HiBar(xx - 1, yy, cw);
            Put(xx, yy, pChk[k] ? "[■]" : "[ ]", pChk[k] ? GREENC : DIM);
            string t = Clip(pItems[k], cw - 6); Put(xx + 4, yy, t, k == pSel ? WHITE : CREAM);
            if (t.EndsWith("+FPS")) Put(xx + 4 + t.Length - 4, yy, "+FPS", k == pSel ? WHITE : GREENC);
        }
        if (pIds.Length == pItems.Length && pSel >= 0 && pSel < pIds.Length)
            DrawPreview(ix, iw, y + (pItems.Length + cols - 1) / cols + 1, bot - 2, pIds[pSel]);
        Put(ix, bot, Clip(pHint, iw), DIM);
    }

    // Náhled modu pod seznamem: ikona (pixely z půlbloků), název, čísla, popis, kategorie, odkaz.
    static void DrawPreview(int ix, int iw, int y, int last, string id) {
        if (string.IsNullOrEmpty(id) || last - y < 3) return;
        int rule = Mix(PANELC, DIM, 0.45);
        for (int k = 0; k < iw; k++) Put(ix + k, y, "─", rule);
        Put(ix + 2, y, " Náhled z Modrinthu ", DIM);
        y++;
        int rows = last - y + 1, end = y + rows;
        MrMod m; mr.TryGetValue(id, out m);
        if (m == null) {
            Put(ix, y, Clip(mrState == 3 ? "Náhled se nepodařilo načíst (jsi online?). Instalaci to nevadí." : "Načítám z Modrinthu" + new string('.', 1 + (int)(T * 3) % 3), iw), DIM);
            return;
        }
        int isz = Math.Min(10, rows) * 2;
        if (m.Icon != null) Img(ix, y, Resample(m.Icon, m.IconW, m.IconH, isz, isz), isz, isz);
        else for (int r = 0; r < isz / 2; r++) Fill(ix, y + r, isz, C(24, 34, 46));
        int tx = ix + isz + 3, tw = ix + iw - tx;
        int ty = y;
        Put(tx, ty++, Clip(m.Title, tw), GOLD);
        Put(tx, ty++, Clip(Count(m.Downloads) + " stažení  ·  " + Count(m.Follows) + " sledujících", tw), DIM);
        if (rows >= 7) ty++;
        int tail = 1 + (m.Cats.Length > 0 && rows >= 6 ? 1 : 0);
        List<string> d = Wrap(m.Desc, tw);
        for (int k = 0; k < d.Count && ty < end - tail; k++) {
            string l = d[k];
            if (ty == end - tail - 1 && k < d.Count - 1) l = Clip(l + " …", tw);
            Put(tx, ty++, l, CREAM);
        }
        if (tail == 2) Put(tx, ty++, Clip(m.Cats, tw), DIM);
        if (ty < end) Put(tx, ty, Clip("modrinth.com/mod/" + m.Slug + "  ·  M otevře v prohlížeči", tw), DIM);
    }
    // Obrázek w × h px (h sudé) od znaku (x, y): jeden znak ▀ = dva pixely nad sebou, průhlednost se míchá s pozadím panelu.
    static void Img(int x, int y, int[] px, int w, int h) {
        for (int r = 0; r < h / 2; r++) {
            int yy = y + r; if (yy < 0 || yy >= H) continue;
            for (int c = 0; c < w; c++) {
                int xx = x + c; if (xx < 0 || xx >= W) continue;
                int i = yy * W + xx, b = CellBg(i);
                ch[i] = '▀'; fg[i] = Over(px[2 * r * w + c], b); bg[i] = Over(px[(2 * r + 1) * w + c], b);
            }
        }
    }
    static int Over(int argb, int b) { return Mix(b, argb & 0xFFFFFF, ((argb >> 24) & 255) / 255.0); }
    // Zmenšení průměrem plochy (váženo průhledností), ARGB.
    static int[] Resample(int[] src, int sw, int sh, int dw, int dh) {
        int[] o = new int[dw * dh];
        for (int y = 0; y < dh; y++) {
            int y0 = y * sh / dh, y1 = Math.Max(y0 + 1, (y + 1) * sh / dh);
            for (int x = 0; x < dw; x++) {
                int x0 = x * sw / dw, x1 = Math.Max(x0 + 1, (x + 1) * sw / dw);
                long r = 0, g = 0, b = 0, a = 0; int n = 0;
                for (int yy = y0; yy < y1; yy++) for (int xx = x0; xx < x1; xx++) {
                    int c = src[yy * sw + xx], ca = (c >> 24) & 255;
                    r += ((c >> 16) & 255) * ca; g += ((c >> 8) & 255) * ca; b += (c & 255) * ca; a += ca; n++;
                }
                o[y * dw + x] = a == 0 ? 0 : ((int)(a / n) << 24) | ((int)(r / a) << 16) | ((int)(g / a) << 8) | (int)(b / a);
            }
        }
        return o;
    }
    static string Count(long n) {
        CultureInfo cz = CultureInfo.GetCultureInfo("cs-CZ");
        if (n >= 1000000) return (n / 1e6).ToString(n >= 100000000 ? "0" : "0.#", cz) + " mil.";
        if (n >= 1000) return (n / 1e3).ToString(n >= 100000 ? "0" : "0.#", cz) + " tis.";
        return n.ToString(cz);
    }

    static void DrawDialog(int ix, int iw, int y, int bot) {
        if (mode == M_DONE && pHead.Length > 0) {
            string head = G("★  ", "*  ") + pHead + G("  ★", "  *");
            int hx = ix + (iw - head.Length) / 2;
            for (int j = 0; j < head.Length; j++) {
                double v = 0.5 + 0.5 * Math.Sin(j * 0.35 - T * 4);
                Put(hx + j, y, head[j].ToString(), v < 0.5 ? Mix(C(255, 90, 90), GOLD, v * 2) : Mix(GOLD, C(120, 240, 140), (v - 0.5) * 2));
            }
            y += 2;
        }
        int btnRow = bot - 1;
        foreach (string raw in pLines) {
            int col = mode == M_ERROR ? CREAM : CREAM; string s = raw;
            if (s.StartsWith("!")) { col = REDC; s = s.Substring(1); }
            else if (s.StartsWith("#")) { col = GOLD; s = s.Substring(1); }
            else if (s.StartsWith("~")) { col = DIM; s = s.Substring(1); }
            foreach (string l in Wrap(s, iw)) { if (y >= btnRow - 1) break; Put(ix, y++, l, col); }
        }
        int total = 0; foreach (string b in pButtons) total += b.Length + 6; total -= 2;
        int x = ix + Math.Max(0, (iw - total) / 2);
        for (int k = 0; k < pButtons.Length; k++) {
            string t = "  " + pButtons[k] + "  ";
            if (k == pBtn) HiBar(x, btnRow, t.Length); else Fill(x, btnRow, t.Length, C(36, 48, 60));
            Put(x, btnRow, t, k == pBtn ? WHITE : CREAM); x += t.Length + 2;
        }
        Put(ix, bot, Clip(pHint, iw), DIM);
    }

    static void Bar(int x, int y, int w, int rows, double f, bool ind) {
        int track = C(30, 40, 52), sh = (int)(T * 12);
        string parts = "▏▎▍▌▋▊▉";
        double fill = Clamp01(f) * w; int fulls = (int)fill; double rem = fill - fulls;
        for (int r = 0; r < rows; r++) {
            if (y + r < 0 || y + r >= H) continue;
            for (int cx = 0; cx < w; cx++) {
                int xx = x + cx; if (xx < 0 || xx >= W) continue;
                int i = (y + r) * W + xx;
                int grad = Mix(C(196, 26, 40), C(255, 198, 72), cx / (double)Math.Max(1, w - 1));
                if (ind) {
                    double pos = (Math.Sin(T * 1.7) * 0.5 + 0.5) * (w - 1), d = Math.Abs(cx - pos);
                    int c = Mix(track, grad, Math.Max(0, 1 - d / 10)); ch[i] = ' '; bg[i] = c; fg[i] = c; continue;
                }
                if ((((cx - r * 2 - sh) % 6) + 6) % 6 < 3) grad = Mix(grad, WHITE, 0.16);
                if (cx < fulls && fulls - cx <= 2) grad = Mix(grad, WHITE, 0.25 + 0.2 * Math.Sin(T * 8));
                if (cx < fulls) { ch[i] = ' '; bg[i] = grad; fg[i] = grad; }
                else if (cx == fulls && rem > 0.06) {
                    if (Fancy) { ch[i] = parts[Math.Min(6, Math.Max(0, (int)(rem * 8) - 1))]; fg[i] = grad; bg[i] = track; }
                    else if (rem >= 0.5) { ch[i] = '▌'; fg[i] = grad; bg[i] = track; }
                    else { ch[i] = ' '; bg[i] = track; fg[i] = track; }
                }
                else { ch[i] = ' '; bg[i] = track; fg[i] = track; }
            }
        }
    }

    static string MB(long b) { return (b / 1048576.0).ToString("0.0", CultureInfo.CurrentCulture); }

    static void DrawProgress(int ix, int iw, int y, int bot) {
        string spin = G("⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏", "|/-\\");
        int x = ix;
        for (int k = 0; k < steps.Length; k++) {
            string g; int c;
            if (k < stepIdx) { g = G("✓", "√"); c = GREENC; }
            else if (k == stepIdx) { g = spin[((int)(T * 12)) % spin.Length].ToString(); c = GOLD; }
            else { g = "·"; c = DIM; }
            string label = steps[k];
            if (k == stepIdx && fTotal > 0 && lanes.Length > 0) label += " " + fDone + "/" + fTotal;
            if (x + label.Length + 2 > ix + iw) break;
            Put(x, y, g, c); Put(x + 2, y, label, k == stepIdx ? WHITE : (k < stepIdx ? CREAM : DIM));
            x += label.Length + 6;
        }
        y += 2;
        if (y >= bot) return;
        string pct = taskPct >= 0 ? ((int)Math.Round(taskShown * 100)).ToString() + " %" : "";
        Put(ix, y, Clip(task, iw - pct.Length - 2), CREAM); Put(ix + iw - pct.Length, y, pct, GOLD);
        y++;
        Bar(ix, y, iw, 2, taskShown, taskPct < 0); y += 2;
        if (lanes.Length > 0 && bTotal > 0) {
            long d = Interlocked.Read(ref bDone);
            string st = MB(d) + " / " + MB(bTotal) + " MB";
            if (speed > 1024) {
                st += "   ·   " + MB((long)speed) + " MB/s";
                double eta = (bTotal - d) / speed; if (eta > 0 && eta < 36000) st += "   ·   zbývá " + ((int)eta / 60) + ":" + ((int)eta % 60).ToString("00");
            }
            Put(ix, y, Clip(st, iw), DIM);
        }
        y += 2;
        int nameW = Math.Max(10, iw - 32);
        for (int k = 0; k < lanes.Length && y < bot; k++, y++) {
            T4CLane ln = lanes[k];
            if (ln.State == 0 || string.IsNullOrEmpty(ln.Name)) { Put(ix, y, "·", DIM); continue; }
            Put(ix, y, spin[((int)(T * 12) + k * 3) % spin.Length].ToString(), ln.State == 3 ? GREENC : GOLD);
            Put(ix + 2, y, Clip(ln.Name, nameW), CREAM);
            int bx = ix + 3 + nameW;
            if (ln.State == 1) {
                double f = ln.Total > 0 ? (double)ln.Done / ln.Total : 0;
                Bar(bx, y, 20, 1, f, false); Put(bx + 22, y, ((int)(f * 100)).ToString().PadLeft(3) + " %", DIM);
            } else Put(bx, y, ln.State == 2 ? "ověřuji…" : "z mezipaměti " + G("✓", "√"), ln.State == 3 ? GREENC : DIM);
        }
        if (lanes.Length > 0) y++;
        int room = bot - y + 1;
        if (room > 0) {
            int start = Math.Max(0, logs.Count - room);
            for (int k = start; k < logs.Count; k++, y++) {
                string lv = logs[k][0]; int c = lv == "OK" ? GREENC : lv == "WARN" ? GOLD : lv == "ERROR" ? REDC : DIM;
                string g = lv == "OK" ? G("✓", "√") : lv == "WARN" ? "!" : lv == "ERROR" ? "x" : "·";
                Put(ix, y, g, c); Put(ix + 2, y, Clip(logs[k][1], iw - 2), Mix(c, DIM, 0.45));
            }
        }
    }

    // ---------- výstup do konzole ----------
    static string Diff() {
        StringBuilder sb = new StringBuilder(full ? W * H * 20 : 8192);
        if (full) sb.Append("\x1b[0m\x1b[2J");
        int cf = -1, cb = -1, cx = -1, cy = -1;
        for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
            int i = y * W + x; char c = ch[i];
            if (!full && c == oc[i] && bg[i] == obg[i] && (c == ' ' || fg[i] == ofg[i])) continue;
            if (x != cx || y != cy) sb.Append("\x1b[").Append(y + 1).Append(';').Append(x + 1).Append('H');
            if (bg[i] != cb) { cb = bg[i]; sb.Append("\x1b[48;2;").Append(cb >> 16 & 255).Append(';').Append(cb >> 8 & 255).Append(';').Append(cb & 255).Append('m'); }
            if (c != ' ' && fg[i] != cf) { cf = fg[i]; sb.Append("\x1b[38;2;").Append(cf >> 16 & 255).Append(';').Append(cf >> 8 & 255).Append(';').Append(cf & 255).Append('m'); }
            sb.Append(c); cx = x + 1; cy = y;
            oc[i] = c; ofg[i] = fg[i]; obg[i] = bg[i];
        }
        full = false;
        return sb.ToString();
    }
    static void Out(string s) { try { byte[] b = Encoding.UTF8.GetBytes(s); so.Write(b, 0, b.Length); so.Flush(); } catch { } }

    static void Loop() {
        Stopwatch sw = Stopwatch.StartNew(); double last = 0; int frameMs = Lite ? 33 : 20;
        while (run) {
            double now = sw.Elapsed.TotalSeconds, dt = Math.Min(0.1, now - last); last = now;
            int w = W, h = H; try { w = Console.WindowWidth; h = Console.WindowHeight; } catch { }
            string o;
            lock (L) { if (w != W || h != H) Resize(w, h); Update(dt); Compose(); o = Diff(); }
            if (o.Length > 0) Out(o);
            int sleep = frameMs - (int)((sw.Elapsed.TotalSeconds - now) * 1000);
            Thread.Sleep(Math.Max(1, sleep));
        }
    }

    public static void Start() {
        // Pseudokonzole = Windows Terminal (i při spuštění dvojklikem, kdy WT_SESSION chybí).
        bool pseudo = false;
        try { StringBuilder cn = new StringBuilder(64); GetClassName(GetConsoleWindow(), cn, 64); pseudo = cn.ToString() == "PseudoConsoleWindow"; } catch { }
        int build = 0;
        try { build = int.Parse((string)Microsoft.Win32.Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion", "CurrentBuildNumber", "0")); } catch { }
        Fancy = pseudo || build >= 22000 || Environment.GetEnvironmentVariable("WT_SESSION") != null;
        Lite = !pseudo && build < 22000;
        // Klasická konzole: zvětši okno (Windows Terminal velikost okna z programu měnit nenechá).
        if (!pseudo) {
            try {
                int w = Math.Min(112, Console.LargestWindowWidth), h = Math.Min(38, Console.LargestWindowHeight);
                if (Console.WindowWidth < w || Console.WindowHeight < h) {
                    w = Math.Max(w, Console.WindowWidth); h = Math.Max(h, Console.WindowHeight);
                    if (Console.BufferWidth < w) Console.BufferWidth = w;
                    if (Console.BufferHeight < h) Console.BufferHeight = h;
                    Console.SetWindowSize(w, h);
                }
            } catch { }
        }
        try {
            IntPtr ho = GetStdHandle(-11), hi = GetStdHandle(-10);
            if (GetConsoleMode(ho, out outMode0) && GetConsoleMode(hi, out inMode0)) {
                modesSaved = true;
                SetConsoleMode(ho, outMode0 | 0x4 | 0x1);
                SetConsoleMode(hi, (inMode0 | 0x80) & ~0x40u);   // vypne QuickEdit, ať kliknutí nezastaví animaci
            }
        } catch { }
        try { Console.TreatControlCAsInput = true; } catch { }
        so = Console.OpenStandardOutput();
        Out("\x1b[?1049h\x1b[?25l\x1b[?7l\x1b[2J");
        lock (L) {
            int w = 100, h = 30; try { w = Console.WindowWidth; h = Console.WindowHeight; } catch { }
            Resize(w, h); T = 0; introT0 = 0; mode = M_INTRO;
        }
        run = true; Running = true;
        th = new Thread(Loop); th.IsBackground = true; th.Start();
    }

    public static void Stop() {
        run = false; if (th != null) th.Join(1500);
        Out("\x1b[0m\x1b[?7h\x1b[?25h\x1b[?1049l");
        try { if (modesSaved) { SetConsoleMode(GetStdHandle(-11), outMode0); SetConsoleMode(GetStdHandle(-10), inMode0); } } catch { }
        try { Console.TreatControlCAsInput = false; } catch { }
        Running = false;
    }

    // ---------- vstup ----------
    public static void SetScript(string s, int delayMs) {
        script = new Queue<ConsoleKey>(); scriptDelay = delayMs;
        foreach (string p in s.Split(',')) { ConsoleKey k; if (Enum.TryParse(p.Trim(), true, out k)) script.Enqueue(k); }
    }
    static ConsoleKeyInfo Key() {
        while (true) {
            if (script != null) {
                Thread.Sleep(scriptDelay);
                ConsoleKey k = script.Count > 0 ? script.Dequeue() : ConsoleKey.Escape;
                return new ConsoleKeyInfo(k == ConsoleKey.Spacebar ? ' ' : '\0', k, false, false, false);
            }
            try { if (Console.KeyAvailable) return Console.ReadKey(true); } catch { Thread.Sleep(50); }
            Thread.Sleep(12);
        }
    }
    static bool IsQuit(ConsoleKeyInfo k) { return k.Key == ConsoleKey.Escape || (k.Key == ConsoleKey.C && (k.Modifiers & ConsoleModifiers.Control) != 0); }

    public static void WaitIntro() {
        while (Running) {
            double it; lock (L) it = T - introT0;
            if (it >= 2.3) break;
            if (script == null) { try { if (Console.KeyAvailable) { Console.ReadKey(true); lock (L) introT0 = T - 2.3; break; } } catch { } }
            Thread.Sleep(20);
        }
    }

    public static void SetMenu(string title, string[] info, string[] items, int sel) {
        lock (L) { mode = M_MENU; pTitle = title; pInfo = info ?? new string[0]; pItems = items; pSel = sel; pHint = "↑↓ výběr    Enter potvrdit    Esc zpět / konec"; }
    }
    public static int Menu(string title, string[] info, string[] items, int sel) {
        SetMenu(title, info, items, sel);
        while (true) {
            ConsoleKeyInfo k = Key();
            lock (L) {
                if (k.Key == ConsoleKey.UpArrow) pSel = (pSel - 1 + items.Length) % items.Length;
                else if (k.Key == ConsoleKey.DownArrow || k.Key == ConsoleKey.Tab) pSel = (pSel + 1) % items.Length;
                else if (k.Key == ConsoleKey.Enter) return pSel;
                else if (IsQuit(k)) return -1;
                else if (k.KeyChar >= '1' && k.KeyChar <= '9' && k.KeyChar - '1' < items.Length) { pSel = k.KeyChar - '1'; return pSel; }
            }
        }
    }

    public static void SetCheck(string title, string[] info, string[] labels, bool[] state, int sel) {
        lock (L) { mode = M_CHECK; pTitle = title; pInfo = info ?? new string[0]; pItems = labels; pChk = (bool[])state.Clone(); pSel = sel;
            pHint = pIds.Length > 0 ? "←↑↓→ pohyb   Mezerník zapnout/vypnout   A všechno   M Modrinth   Enter pokračovat   Esc zpět"
                                    : "←↑↓→ pohyb    Mezerník zapnout/vypnout    A všechno    Enter pokračovat    Esc zpět"; }
    }
    // req[i] = index modu, který i potřebuje (nebo -1)
    public static bool[] CheckList(string title, string[] info, string[] labels, string[] notes, bool[] state, int[] req) {
        lock (L) pNotes = notes ?? new string[0];
        SetCheck(title, info, labels, state, 0);
        try { return CheckLoop(labels.Length, req); } finally { lock (L) pIds = new string[0]; }
    }
    static bool[] CheckLoop(int n, int[] req) {
        while (true) {
            ConsoleKeyInfo k = Key();
            if (k.Key == ConsoleKey.M) {
                string url = null;
                lock (L) { MrMod m; if (pSel < pIds.Length && mr.TryGetValue(pIds[pSel] ?? "", out m) && m.Slug.Length > 0) url = "https://modrinth.com/mod/" + m.Slug; }
                if (url != null) try { Process.Start(url); } catch { }
                continue;
            }
            lock (L) {
                int cols = pCols;
                if (k.Key == ConsoleKey.RightArrow || k.Key == ConsoleKey.Tab) pSel = Math.Min(n - 1, pSel + 1);
                else if (k.Key == ConsoleKey.LeftArrow) pSel = Math.Max(0, pSel - 1);
                else if (k.Key == ConsoleKey.DownArrow) { if (pSel + cols < n) pSel += cols; }
                else if (k.Key == ConsoleKey.UpArrow) { if (pSel - cols >= 0) pSel -= cols; }
                else if (k.Key == ConsoleKey.Spacebar) Toggle(pSel, !pChk[pSel], req);
                else if (k.Key == ConsoleKey.A) { bool all = Array.TrueForAll(pChk, b => b); for (int i = 0; i < n; i++) pChk[i] = !all; }
                else if (k.Key == ConsoleKey.Enter) return (bool[])pChk.Clone();
                else if (IsQuit(k)) return null;
            }
        }
    }
    static void Toggle(int i, bool on, int[] req) {
        pChk[i] = on;
        if (req == null) return;
        if (on && req[i] >= 0) Toggle(req[i], true, req);
        if (!on) for (int j = 0; j < req.Length; j++) if (req[j] == i) Toggle(j, false, req);
    }

    // ---------- náhled modů z Modrinthu (stahuje se na pozadí, jednou za běh) ----------
    class MrMod { public string Title = "", Desc = "", Slug = "", Cats = ""; public long Downloads, Follows; public int[] Icon; public int IconW, IconH; }
    static readonly Dictionary<string, MrMod> mr = new Dictionary<string, MrMod>();
    static volatile int mrState;   // 0 nic, 1 načítám, 2 načteno, 3 chyba
    static string[] pIds = new string[0], pNotes = new string[0];
    public static string PreviewError = "";
    const string MR_UA = "polednik-xyz/t4c-mc-instalator (mc.polednik.xyz)";
    static readonly Dictionary<string, string> MrCat = new Dictionary<string, string> {
        { "adventure", "dobrodružství" }, { "utility", "užitečné" }, { "optimization", "optimalizace" }, { "storage", "inventář" },
        { "decoration", "vzhled" }, { "transportation", "cestování" }, { "library", "knihovna" }, { "food", "jídlo" },
        { "game-mechanics", "herní mechaniky" }, { "social", "hráči" }, { "management", "správa" }, { "equipment", "vybavení" },
        { "magic", "magie" }, { "mobs", "moby" }, { "technology", "technika" }, { "worldgen", "generování světa" } };

    // ids[i] = ID projektu na Modrinthu pro i-tou položku příštího CheckList (prázdné = bez náhledu).
    public static void Previews(string[] ids) {
        lock (L) pIds = ids ?? new string[0];
        if (mrState == 1 || mrState == 2) return;
        mrState = 1; PreviewError = "";
        string[] want = Array.FindAll(pIds, s => !string.IsNullOrEmpty(s));
        Thread t = new Thread(() => LoadPreviews(want)); t.IsBackground = true; t.SetApartmentState(ApartmentState.STA); t.Start();
    }
    static byte[] Get(string url) {
        HttpWebRequest req = (HttpWebRequest)WebRequest.Create(url);
        req.UserAgent = MR_UA; req.Timeout = 10000; req.ReadWriteTimeout = 10000;
        using (WebResponse resp = req.GetResponse()) using (Stream s = resp.GetResponseStream()) using (MemoryStream ms = new MemoryStream()) { s.CopyTo(ms); return ms.ToArray(); }
    }
    static string Str(Dictionary<string, object> p, string k) { object v; return p.TryGetValue(k, out v) && v != null ? v.ToString() : ""; }
    // Bez emoji a řídicích znaků (konzole je neumí zarovnat), mezery sloučené.
    static string Clean(string s) {
        StringBuilder b = new StringBuilder(); bool sp = false;
        foreach (char c in s ?? "") {
            if (char.IsSurrogate(c) || c == '️' || c == '‍') continue;
            bool ws = char.IsWhiteSpace(c) || char.IsControl(c);
            if (ws) { if (!sp && b.Length > 0) b.Append(' '); sp = true; } else { b.Append(c); sp = false; }
        }
        return b.ToString().Trim();
    }
    // Dekóduje PNG/JPEG/GIF/WebP (ikony na Modrinthu bývají WebP) přes WIC (WPF) do ARGB, velké obrázky hned zmenší.
    static int[] Decode(byte[] data, int maxW, out int w, out int h) {
        var dec = System.Windows.Media.Imaging.BitmapDecoder.Create(new MemoryStream(data), System.Windows.Media.Imaging.BitmapCreateOptions.None, System.Windows.Media.Imaging.BitmapCacheOption.OnLoad);
        var cv = new System.Windows.Media.Imaging.FormatConvertedBitmap(dec.Frames[0], System.Windows.Media.PixelFormats.Bgra32, null, 0);
        w = cv.PixelWidth; h = cv.PixelHeight; int[] px = new int[w * h]; cv.CopyPixels(px, w * 4, 0);
        if (w > maxW) { int nh = Math.Max(1, h * maxW / w); px = Resample(px, w, h, maxW, nh); w = maxW; h = nh; }
        return px;
    }
    static void LoadPreviews(string[] ids) {
        try {
            try { ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12; } catch { }
            string url = "https://api.modrinth.com/v2/projects?ids=" + Uri.EscapeDataString("[\"" + string.Join("\",\"", ids) + "\"]");
            var js = new System.Web.Script.Serialization.JavaScriptSerializer(); js.MaxJsonLength = int.MaxValue;
            object[] arr = (object[])js.DeserializeObject(Encoding.UTF8.GetString(Get(url)));
            List<MrMod> mods = new List<MrMod>(); List<string> icons = new List<string>();
            foreach (object o in arr) {
                Dictionary<string, object> p = o as Dictionary<string, object>; if (p == null) continue;
                MrMod m = new MrMod();
                m.Title = Clean(Str(p, "title")); m.Desc = Clean(Str(p, "description")); m.Slug = Str(p, "slug");
                long v; if (long.TryParse(Str(p, "downloads"), out v)) m.Downloads = v; if (long.TryParse(Str(p, "followers"), out v)) m.Follows = v;
                List<string> cats = new List<string>();
                object co; if (p.TryGetValue("categories", out co) && co is object[]) foreach (object c in (object[])co) { string s = c.ToString(), t; cats.Add(MrCat.TryGetValue(s, out t) ? t : s); }
                m.Cats = string.Join("  ·  ", cats);
                mods.Add(m); icons.Add(Str(p, "icon_url"));
                lock (L) mr[Str(p, "id")] = m;
            }
            mrState = 2;
            for (int i = 0; i < mods.Count; i++) {
                if (icons[i].Length == 0) continue;
                try {
                    int w, h; int[] px = Decode(Get(icons[i]), 64, out w, out h);
                    lock (L) { mods[i].Icon = px; mods[i].IconW = w; mods[i].IconH = h; }
                } catch (Exception e) { PreviewError = icons[i] + ": " + e.Message; }
            }
        } catch (Exception e) { PreviewError = e.Message; mrState = 3; }
    }

    public static void SetDialog(int m, string title, string head, string[] lines, string[] buttons, int sel, string hint) {
        lock (L) { mode = m; pTitle = title; pHead = head ?? ""; pLines = lines ?? new string[0]; pButtons = buttons; pBtn = sel; pHint = hint ?? ""; if (m == M_DONE) nextRocket = T; }
    }
    static int Buttons(int m, string title, string head, string[] lines, string[] buttons, int sel, int esc) {
        SetDialog(m, title, head, lines, buttons, sel, "←→ výběr    Enter potvrdit");
        while (true) {
            ConsoleKeyInfo k = Key();
            lock (L) {
                if (k.Key == ConsoleKey.LeftArrow || k.Key == ConsoleKey.UpArrow) pBtn = (pBtn - 1 + buttons.Length) % buttons.Length;
                else if (k.Key == ConsoleKey.RightArrow || k.Key == ConsoleKey.DownArrow || k.Key == ConsoleKey.Tab) pBtn = (pBtn + 1) % buttons.Length;
                else if (k.Key == ConsoleKey.Enter) return pBtn;
                else if (IsQuit(k)) return esc;
            }
        }
    }
    public static bool Confirm(string title, string[] lines, string yes, string no) { return Buttons(M_CONFIRM, title, "", lines, new[] { yes, no }, 0, 1) == 0; }
    public static void Message(string title, string[] lines) { Buttons(M_CONFIRM, title, "", lines, new[] { "OK" }, 0, 0); }
    public static int Done(string title, string head, string[] lines, string[] buttons) { return Buttons(M_DONE, title, head, lines, buttons, 0, buttons.Length - 1); }
    public static bool ShowError(string text) { return Buttons(M_ERROR, "Něco se pokazilo", "", new[] { text }, new[] { "Otevřít log", "Zpět" }, 0, 1) == 0; }

    // ---------- průběh ----------
    public static void SetFooter(string f) { lock (L) footer = f ?? ""; }
    public static void SetSubtitle(string s) { lock (L) subtitle = s ?? ""; }
    public static void BeginProgress(string title, string[] st) {
        lock (L) { mode = M_PROGRESS; pTitle = title; steps = st; stepIdx = 0; task = ""; taskPct = -1; taskShown = 0; lanes = new T4CLane[0]; bTotal = 0; fTotal = 0; }
    }
    public static void Step(string name) {
        lock (L) { int i = Array.IndexOf(steps, name); if (i >= 0) stepIdx = i; task = ""; taskPct = -1; taskShown = 0; lanes = new T4CLane[0]; bTotal = 0; fTotal = 0; }
    }
    public static void SetTask(string t, double pct) {
        lock (L) { task = t ?? ""; if (pct >= 0 && taskPct < 0) taskShown = 0; taskPct = pct >= 0 ? Clamp01(pct / 100.0) : -1; }
    }
    public static void Log(string level, string text) { lock (L) { logs.Add(new[] { level, text }); if (logs.Count > 80) logs.RemoveAt(0); } }
    public static void SetTime(double t, double intro) { lock (L) { T = t; introT0 = intro; } }
    public static void Demo(long done, long total, int fd, int ft, double spd, string[] names, double[] fr, int[] states) {
        lock (L) {
            Interlocked.Exchange(ref bDone, done); bTotal = total; fDone = fd; fTotal = ft; speed = spd; spB = done; spT = T + 1e9;
            lanes = new T4CLane[names.Length];
            for (int i = 0; i < names.Length; i++) { lanes[i] = new T4CLane(); lanes[i].Name = names[i]; lanes[i].Total = 1000; lanes[i].Done = (long)(fr[i] * 1000); lanes[i].State = states[i]; }
        }
    }

    // ---------- paralelní stahování s ověřením SHA-512 ----------
    public static string[] DownloadAll(string[] names, string[] urls, string[] sha, long[] sizes, string[] dests, int par) {
        int n = names.Length; long tot = 0; foreach (long s in sizes) tot += s;
        T4CLane[] ls = new T4CLane[Math.Max(1, Math.Min(par, n))];
        for (int i = 0; i < ls.Length; i++) ls[i] = new T4CLane();
        lock (L) { Interlocked.Exchange(ref bDone, 0); bTotal = Math.Max(1, tot); fDone = 0; fTotal = n; lanes = ls; spB = 0; spT = T; speed = 0; taskPct = 0; taskShown = 0; }
        try { ServicePointManager.SecurityProtocol |= (SecurityProtocolType)12288 | SecurityProtocolType.Tls12; } catch { try { ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12; } catch { } }   // TLS 1.3, kde ho systém umí
        ServicePointManager.DefaultConnectionLimit = Math.Max(ServicePointManager.DefaultConnectionLimit, par * 2);
        List<string> errs = new List<string>(); int next = -1;
        Thread[] ts = new Thread[ls.Length];
        for (int w = 0; w < ts.Length; w++) {
            T4CLane lane = ls[w];
            ts[w] = new Thread(() => {
                while (true) {
                    int i = Interlocked.Increment(ref next); if (i >= n) break;
                    string e = Fetch(lane, names[i], urls[i], sha[i], sizes[i], dests[i]);
                    if (e != null) lock (errs) errs.Add(e);
                    Interlocked.Increment(ref fDone);
                }
                lane.State = 0; lane.Name = "";
            });
            ts[w].IsBackground = true; ts[w].Start();
        }
        foreach (Thread t in ts) t.Join();
        lock (L) { taskPct = 1; }
        return errs.ToArray();
    }
    static string Hex(byte[] h) { StringBuilder s = new StringBuilder(h.Length * 2); foreach (byte b in h) s.Append(b.ToString("x2")); return s.ToString(); }
    static string Sha512File(string path, T4CLane lane) {
        using (FileStream fs = File.OpenRead(path)) using (SHA512 h = SHA512.Create()) {
            byte[] buf = new byte[1 << 16]; int r; lane.Total = fs.Length; lane.Done = 0;
            while ((r = fs.Read(buf, 0, buf.Length)) > 0) { h.TransformBlock(buf, 0, r, null, 0); lane.Done += r; }
            h.TransformFinalBlock(buf, 0, 0); return Hex(h.Hash);
        }
    }
    static string Fetch(T4CLane lane, string name, string url, string sha, long size, string dest) {
        lane.Name = name; lane.Total = size; lane.Done = 0;
        try {
            if (File.Exists(dest)) {
                lane.State = 2;
                if (string.Equals(Sha512File(dest, lane), sha, StringComparison.OrdinalIgnoreCase)) { lane.State = 3; Interlocked.Add(ref bDone, size); Thread.Sleep(40); return null; }
                File.Delete(dest);
            }
        } catch { }
        string err = null;
        for (int attempt = 1; attempt <= 3; attempt++) {
            lane.State = 1; lane.Done = 0; lane.Total = size; long got = 0; string part = dest + ".part";
            try {
                HttpWebRequest req = (HttpWebRequest)WebRequest.Create(url);
                req.UserAgent = "T4C-MC-Installer/2.0"; req.Timeout = 30000; req.ReadWriteTimeout = 60000;
                string hex;
                using (HttpWebResponse resp = (HttpWebResponse)req.GetResponse())
                using (Stream inp = resp.GetResponseStream())
                using (FileStream outp = File.Create(part))
                using (SHA512 h = SHA512.Create()) {
                    byte[] buf = new byte[1 << 16]; int r;
                    while ((r = inp.Read(buf, 0, buf.Length)) > 0) { outp.Write(buf, 0, r); h.TransformBlock(buf, 0, r, null, 0); got += r; lane.Done = got; Interlocked.Add(ref bDone, r); }
                    h.TransformFinalBlock(buf, 0, 0); hex = Hex(h.Hash);
                }
                if (!string.Equals(hex, sha, StringComparison.OrdinalIgnoreCase)) { File.Delete(part); throw new IOException("kontrolní součet nesedí"); }
                if (File.Exists(dest)) File.Delete(dest);
                File.Move(part, dest);
                return null;
            } catch (Exception e) {
                Interlocked.Add(ref bDone, -got); err = name + ": " + e.Message;
                try { if (File.Exists(part)) File.Delete(part); } catch { }
                Thread.Sleep(800 * attempt);
            }
        }
        return err;
    }

    // ---------- test: vykreslí scénu do PNG (bez konzole) ----------
    public static void Snapshot(string png, int cols, int rows, double seconds, bool fancy) {
        lock (L) {
            Fancy = fancy; Lite = !fancy;
            if (W != cols || H != rows || pix == null) Resize(cols, rows);
            int n = (int)(seconds * 30); for (int k = 0; k < n; k++) Update(1 / 30.0);
            Compose();
            int cw = 9, chh = 18;
            string fam = "Consolas"; foreach (FontFamily f in FontFamily.Families) if (f.Name == "Cascadia Mono") fam = f.Name;
            using (Bitmap bmp = new Bitmap(W * cw, H * chh))
            using (Graphics g = Graphics.FromImage(bmp))
            using (Font font = new Font(fam, 12f, GraphicsUnit.Pixel)) {
                g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
                string parts = "▏▎▍▌▋▊▉";
                for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
                    int i = y * W + x; char c = ch[i];
                    using (SolidBrush b = new SolidBrush(Color.FromArgb(bg[i] >> 16 & 255, bg[i] >> 8 & 255, bg[i] & 255))) g.FillRectangle(b, x * cw, y * chh, cw, chh);
                    if (c == ' ') continue;
                    using (SolidBrush f = new SolidBrush(Color.FromArgb(fg[i] >> 16 & 255, fg[i] >> 8 & 255, fg[i] & 255))) {
                        int pi = parts.IndexOf(c);
                        if (c == '▀') g.FillRectangle(f, x * cw, y * chh, cw, chh / 2);
                        else if (pi >= 0) g.FillRectangle(f, x * cw, y * chh, cw * (pi + 1) / 8, chh);
                        else g.DrawString(c.ToString(), font, f, x * cw - 2, y * chh + 1);
                    }
                }
                bmp.Save(png, ImageFormat.Png);
            }
        }
    }
}
'@
}

# --- Log ---------------------------------------------------------------------
$LogPath = Join-Path $Here 'T4C-instalator.log'
# %TEMP% bývá u jmen s diakritikou zkrácený na 8.3 (C:\Users\JI10BB~1), s tím cmdlety PowerShellu padají.
$WorkDir = Join-Path $env:LOCALAPPDATA 'T4C-MC\tmp'; [void][IO.Directory]::CreateDirectory($WorkDir)
if ($env:TEMP -match '~') { $env:TEMP = $WorkDir; $env:TMP = $WorkDir }
# Java 17 neumí běžet ze složky, jejíž cesta má znaky mimo ANSI kódovou stránku (např. 'ř' na anglických Windows):
# nenačte net.dll. U jmen s diakritikou proto Javu dáme do C:\Users\Public\T4C-MC\java.
$JavaDir = if ($env:LOCALAPPDATA -match '[^\x00-\x7F]') { Join-Path $env:PUBLIC 'T4C-MC\java' } else { Join-Path $env:LOCALAPPDATA 'T4C-MC\java' }
try { [IO.File]::AppendAllText($LogPath, '') } catch { $LogPath = Join-Path $WorkDir 'T4C-instalator.log' }
$Utf8 = New-Object Text.UTF8Encoding $false
$UI = $false

function Write-Log([string]$Text, [string]$Level = 'INFO') {
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Text
    try { [IO.File]::AppendAllText($LogPath, $line + "`r`n", $Utf8) } catch {}
    if ($UI) { [T4CUI]::Log($Level, $Text) } else { try { [Console]::WriteLine("[$Level] $Text") } catch {} }
}
$Progress = { param($p, $t) if ($UI) { [T4CUI]::SetTask($t, $p) } }
function Set-UIStep([string]$Name) { if ($UI) { [T4CUI]::Step($Name) } }

function Get-FriendlyError($err) {
    $ex = $err.Exception; while ($ex.InnerException -and $ex -is [Management.Automation.MethodInvocationException]) { $ex = $ex.InnerException }
    $m = $ex.Message
    if ($ex -is [UnauthorizedAccessException]) { return "Nemám oprávnění zapisovat do vybrané složky.`nZavři Minecraft i launcher, případně zvol jinou složku.`n`n($m)" }
    if ($ex -is [Net.WebException] -or $m -match 'remote name|vzdálen|timed out|vypršel') { return "Nepodařilo se stáhnout soubor z internetu.`nZkontroluj připojení a zkus to znovu.`n`n($m)" }
    if ($ex -is [IO.IOException] -and $m -match 'used by another process|používán jiným procesem') { return "Některý soubor je otevřený jiným programem.`nZavři Minecraft a launcher a zkus to znovu.`n`n($m)" }
    return $m
}


# --- Hledání souborů, Javy, Forge a launcheru -------------------------------

function Get-JavaMajor([string]$JavaExe) {
    $jh = Split-Path (Split-Path $JavaExe -Parent) -Parent
    $rel = Join-Path $jh 'release'
    $text = $null
    if (Test-Path -LiteralPath $rel) { $text = [IO.File]::ReadAllText($rel) }
    else {
        try {
            $psi = New-Object Diagnostics.ProcessStartInfo $JavaExe, '-version'
            $psi.UseShellExecute = $false; $psi.RedirectStandardError = $true; $psi.RedirectStandardOutput = $true; $psi.CreateNoWindow = $true
            $p = [Diagnostics.Process]::Start($psi); $text = $p.StandardError.ReadToEnd(); [void]$p.WaitForExit(5000)
        } catch { return 0 }
    }
    $m = [regex]::Match("$text", 'VERSION="?(\d+)(?:\.(\d+))?|version "(\d+)(?:\.(\d+))?')
    if (-not $m.Success) { return 0 }
    $maj = if ($m.Groups[1].Success) { [int]$m.Groups[1].Value } else { [int]$m.Groups[3].Value }
    if ($maj -eq 1) { $maj = if ($m.Groups[2].Success) { [int]$m.Groups[2].Value } else { [int]$m.Groups[4].Value } }
    return $maj
}

function Find-Java {
    $cand = New-Object Collections.Generic.List[string]
    if ($env:JAVA_HOME) { $cand.Add((Join-Path $env:JAVA_HOME 'bin\java.exe')) }
    Get-Command java.exe -All -ErrorAction SilentlyContinue | ForEach-Object { $cand.Add($_.Source) }
    $roots = @($JavaDir, "$env:APPDATA\.minecraft\runtime",
        "$env:LOCALAPPDATA\Packages\Microsoft.4297127D64EC6_8wekyb3d8bbwe\LocalCache\Local\runtime",
        "$env:APPDATA\PrismLauncher\java", "$env:ProgramFiles\Eclipse Adoptium", "$env:ProgramFiles\Java",
        "$env:ProgramFiles\Zulu", "$env:ProgramFiles\Microsoft", "$env:ProgramFiles\BellSoft", "$env:ProgramFiles\Amazon Corretto")
    foreach ($r in $roots) {
        if (Test-Path -LiteralPath $r) { Get-ChildItem -LiteralPath $r -Recurse -Depth 6 -Filter java.exe -ErrorAction SilentlyContinue | ForEach-Object { $cand.Add($_.FullName) } }
    }
    $best = $null
    foreach ($j in ($cand | Select-Object -Unique)) {
        if ($j -match '[^\x00-\x7F]' -or -not (Test-Path -LiteralPath $j)) { continue }   # Java v cestě s diakritikou Forge nespustí
        $maj = Get-JavaMajor $j
        if ($maj -ge 17 -and (-not $best -or $maj -lt $best.Major)) { $best = [pscustomobject]@{ Path = $j; Major = $maj } }
    }
    return $best
}

function Get-TargetInfo([string]$GameDir) {
    $mmc = Join-Path (Split-Path $GameDir -Parent) 'mmc-pack.json'
    if (Test-Path -LiteralPath $mmc) {
        $j = [IO.File]::ReadAllText($mmc)
        $ok = ($j -match '"net\.minecraftforge"') -and ($j -match ('"' + [regex]::Escape($Cfg.ForgeVersion) + '"')) -and ($j -match '"1\.20\.1"')
        $label = if ($ok) { "Prism Launcher – instance '$(Split-Path (Split-Path $GameDir -Parent) -Leaf)', Forge $($Cfg.ForgeVersion) je nastavený" } else { "Prism Launcher – instance NEMÁ Forge $($Cfg.ForgeVersion) (přidej ho v Prismu: Edit > Version > Install Forge)" }
        return [pscustomobject]@{ Kind = 'prism'; ForgeOk = $ok; Label = $label }
    }
    $vj = Join-Path $GameDir "versions\$($Cfg.ForgeId)\$($Cfg.ForgeId).json"
    $ok = Test-Path -LiteralPath $vj
    $label = if ($ok) { "Oficiální launcher – Forge $($Cfg.ForgeVersion) je nainstalovaný" } else { "Oficiální launcher – Forge $($Cfg.ForgeVersion) chybí (při instalaci ho nabídnu stáhnout)" }
    return [pscustomobject]@{ Kind = 'official'; ForgeOk = $ok; Label = $label }
}

function Get-TargetCandidates {
    $list = New-Object Collections.Generic.List[string]
    $inst = "$env:APPDATA\PrismLauncher\instances"
    if (Test-Path -LiteralPath $inst) {
        foreach ($d in Get-ChildItem -LiteralPath $inst -Directory -ErrorAction SilentlyContinue) {
            $mmc = Join-Path $d.FullName 'mmc-pack.json'
            if (-not (Test-Path -LiteralPath $mmc)) { continue }
            $j = [IO.File]::ReadAllText($mmc)
            if ($j -match '"net\.minecraftforge"' -and $j -match '"1\.20\.1"') {
                $gd = if (Test-Path -LiteralPath (Join-Path $d.FullName '.minecraft')) { Join-Path $d.FullName '.minecraft' } else { Join-Path $d.FullName 'minecraft' }
                if ($d.Name -match 'T4C') { $list.Insert(0, $gd) } else { $list.Add($gd) }
            }
        }
    }
    $list.Add((Join-Path $env:APPDATA '.minecraft'))
    return , $list.ToArray()
}

function Find-Launcher([string]$GameDir, [string]$Kind) {
    if ($Kind -eq 'prism') {
        $exe = @("$env:LOCALAPPDATA\Programs\PrismLauncher\prismlauncher.exe", "$env:ProgramFiles\PrismLauncher\prismlauncher.exe") | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if ($exe) { return [pscustomobject]@{ Name = 'Prism Launcher'; Exe = $exe; Args = '--launch "' + (Split-Path (Split-Path $GameDir -Parent) -Leaf) + '"' } }
        return $null
    }
    foreach ($e in @("${env:ProgramFiles(x86)}\Minecraft Launcher\MinecraftLauncher.exe", "$env:ProgramFiles\Minecraft Launcher\MinecraftLauncher.exe")) {
        if (Test-Path -LiteralPath $e) { return [pscustomobject]@{ Name = 'Minecraft Launcher'; Exe = $e; Args = '' } }
    }
    try {
        $pkg = Get-AppxPackage -Name 'Microsoft.4297127D64EC6' -ErrorAction Stop | Select-Object -First 1
        if ($pkg) { return [pscustomobject]@{ Name = 'Minecraft Launcher'; Exe = 'explorer.exe'; Args = "shell:AppsFolder\$($pkg.PackageFamilyName)!Minecraft" } }
    } catch {}
    return $null
}


# --- Stahování a rozbalování s progress barem -------------------------------
function Get-Download([string]$Url, [string]$Dest, [scriptblock]$Progress, [string]$What) {
    Write-Log "Stahuji $What z $Url"
    $req = [Net.HttpWebRequest]::Create($Url); $req.UserAgent = 'T4C-MC-Installer/1.0'; $req.Timeout = 30000; $req.ReadWriteTimeout = 60000
    $resp = $req.GetResponse()
    try {
        $len = $resp.ContentLength; $in = $resp.GetResponseStream(); $out = [IO.File]::Create($Dest)
        try {
            $buf = New-Object byte[] 262144; [long]$done = 0; $last = -1
            while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
                $out.Write($buf, 0, $n); $done += $n
                $pct = if ($len -gt 0) { [int](100 * $done / $len) } else { -1 }
                if ($pct -ne $last) { & $Progress $pct ("Stahuji $What... " + [Math]::Round($done / 1MB, 1) + ' MB'); $last = $pct }
            }
        } finally { $out.Dispose(); $in.Dispose() }
    } finally { $resp.Dispose() }
}

# Rozbalí vybrané položky zipu (seznam názvů) do složky; Flatten = jen název souboru.
function Expand-ZipEntries([string]$ZipPath, [string[]]$EntryNames, [string]$DestDir, [switch]$Flatten, [scriptblock]$Progress, [string]$What) {
    $z = [IO.Compression.ZipFile]::OpenRead($ZipPath)
    $written = New-Object Collections.Generic.List[string]
    try {
        $entries = if ($EntryNames) { @($z.Entries | Where-Object { $EntryNames -contains $_.FullName }) } else { @($z.Entries | Where-Object { $_.Name }) }
        [long]$total = 0; foreach ($e in $entries) { $total += $e.Length }; if ($total -le 0) { $total = 1 }
        [long]$done = 0; $buf = New-Object byte[] 262144; $last = -1
        foreach ($e in $entries) {
            $rel = if ($Flatten) { $e.Name } else { $e.FullName -replace '/', '\' }
            $dest = [IO.Path]::GetFullPath((Join-Path $DestDir $rel))
            if (-not $dest.StartsWith([IO.Path]::GetFullPath($DestDir), [StringComparison]::OrdinalIgnoreCase)) { throw "Podezřelá cesta v zipu: $($e.FullName)" }
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            $in = $e.Open(); $out = [IO.File]::Create($dest)
            try {
                while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
                    $out.Write($buf, 0, $n); $done += $n
                    $pct = [int](100 * $done / $total)
                    if ($pct -ne $last) { & $Progress $pct "$What – $($e.Name)"; $last = $pct }
                }
            } finally { $out.Dispose(); $in.Dispose() }
            $written.Add($dest)
        }
    } finally { $z.Dispose() }
    return , $written.ToArray()
}

# --- Seznam modů -------------------------------------------------------------
# Stahují se z Modrinthu (cdn.modrinth.com), Expandability z CurseForge CDN (na Modrinthu pro Forge není).
# Každý soubor se ověří otiskem SHA-512.
# Skupina|soubor|velikost|sha512|url   B = základ, R = povinné, O = volitelné
$ModManifest = @'
B|[forge]ctov-3.4.14.jar|6772753|66c5846c0065afb1bad3001bccaa32f58cb8e608c3914d6611a20e30fd145dd0487a6255ee410b72cfee6f28f06c19dda4216459b230ded693c2772b2576b28e|https://cdn.modrinth.com/data/fgmhI8kH/versions/o7mg6MeV/%5Bforge%5Dctov-3.4.14.jar
B|alexsmobs-1.22.9.jar|26350793|b50280057926d750f9ffbf6a8df36deb37529356895f6bf59f25d272ecf69afccec65ec1a5c3a8bfad24f9475c15b93c5ec4666447b1fce26a90c41445bbfb04|https://cdn.modrinth.com/data/2cMuAZAp/versions/XoIASRVU/alexsmobs-1.22.9.jar
B|architectury-9.2.14-forge.jar|580602|cf67f2050cafa00f0bee42e6d7bef77fdb808ac4f71742f7b4d6d5c1e6ffb49561a5a252f332d2b78a9767bdb5faa284611790dba303fbdc736ae36d794f61c7|https://cdn.modrinth.com/data/lhGA9TYQ/versions/1MKTLiiG/architectury-9.2.14-forge.jar
B|bettercombat-forge-1.9.0+1.20.1.jar|1054339|0778902ce693ae56afd9a928e0629470095dff0324c6856fc45ee51a8efcfa622cc22edaa07ed40814d3b13851d62b27d144e9858e5209a6cf70fd3651f081e8|https://cdn.modrinth.com/data/5sy6g3kz/versions/rnhiaw3t/bettercombat-forge-1.9.0%2B1.20.1.jar
B|BiomesOPlenty-1.20.1-18.0.0.592.jar|21800460|cc8aab089379484994f45224804d60bce78020880cdf595f36e0f1514d0decc4faab450ac26f304703311515aa548b75b24d339008fc0cf383b7dd0da853a9fc|https://cdn.modrinth.com/data/HXF82T3G/versions/zAvWfIlG/BiomesOPlenty-1.20.1-18.0.0.592.jar
B|BOMD-Forge-1.20.1-1.1.2.jar|1753623|f67acaec9e34ec8b580aaf69f98c05067feff996156c7ee9c2d8372f8544dad73d9fe942a5c43db687caf47c1f0c8f3d3d318e5fb0c87bfcf702242218cf81ab|https://cdn.modrinth.com/data/hFUzfDsn/versions/2Kw4xPhp/BOMD-Forge-1.20.1-1.1.2.jar
B|CerbonsAPI-Forge-1.20.1-1.1.0.jar|241148|757e11d6bda175025b88688becd0e70fec8f00d50ee0861537968a79f1053853c4c8845ba62bb689b8734ec7f0c8c2f1029fb1daf897152337662bbc5b47c438|https://cdn.modrinth.com/data/GkIc6rRo/versions/XWZQbKsr/CerbonsAPI-Forge-1.20.1-1.1.0.jar
B|citadel-2.6.3-1.20.1.jar|3185275|42e3fa0ddefb1ebdbba4242d81caede834cd0bbd96e4e90b12b2157a5b07c68b625f64046de1f9e1ad4d6056d3536e17207be5f4b24960582052d713b13f22c0|https://cdn.modrinth.com/data/jJfV67b1/versions/lTAAe4sZ/citadel-2.6.3-1.20.1.jar
B|cloth-config-11.1.165-forge.jar|1182234|63b799f6a435851c623caabc9d5209716a81151e7f2f06ff5947dce7e74ffad9da9cf952c9256c23ec4e15e29dbd7d982cb0c8367b1e8ef319aeee496126ff9d|https://cdn.modrinth.com/data/9s6osm5g/versions/XDxq18VI/cloth-config-11.1.165-forge.jar
B|create-1.20.1-6.0.8.jar|19170905|5b51f5d31437d9bfbf221b67459abd87260d284874e1e23b7ed1d522b23a48059a3b1d2c1c541428da35dc6be15561b4f3c7f36aac6df3a0e8db6a278f6b0316|https://cdn.modrinth.com/data/LNytGWDc/versions/8amzvn9x/create-1.20.1-6.0.8.jar
B|createaddition-1.20.1-1.3.3.jar|1577313|a34f5c3b0226069d2882a3e23ba0e364a78bc5d26983b0cecea8d998718f454d3238ab7c5b4b3ef1749b6f2b26a4e427839c7c32468558fa7a8edb0edc727d10|https://cdn.modrinth.com/data/kU1G12Nn/versions/9LgyB6Yb/createaddition-1.20.1-1.3.3.jar
B|curios-forge-5.14.1+1.20.1.jar|398066|1373f95fd111c977db2f6adcef8e4eb486a2d926a3e17374692dee4ac3d65857de6446c16922b531aa5ace2c23c666a7fcc28c720b2917c1e04808d15648ba87|https://cdn.modrinth.com/data/vvuO3ImH/versions/IPQlZkz1/curios-forge-5.14.1%2B1.20.1.jar
B|ExplorersCompass-1.20.1-1.4.0-forge.jar|174387|cc95056c371c4588d7e5f26509f58118f2335faa6985832cb9df0814877ac8b0aee7910dc5d30953b8b3571d7b6a99d76871a22f55f8f415266185ce6ec2285e|https://cdn.modrinth.com/data/RV1qfVQ8/versions/7ZdJbCOx/ExplorersCompass-1.20.1-1.4.0-forge.jar
B|ferritecore-6.0.1-forge.jar|123034|a1960a7c03dc32d4ccaccaf28afdd9b078758bbd62d15a91d4039a83fa9397a098e89b69591f6bd5190254d9ee97e502504154b9aec764adb8c65f000b75ba2c|https://cdn.modrinth.com/data/uXXizFIs/versions/DG5Fn9Sz/ferritecore-6.0.1-forge.jar
B|fzzy_config-0.7.7+1.20.1+forge.jar|2397175|d082b2fcdd2411312f0ce096c35e6167c453f85c979c4273cc92cf246cd0855d825865d79d47933a1bf3f1caaaf17b5a9415d4cb58ace26582434843380e3c1d|https://cdn.modrinth.com/data/hYykXjDp/versions/53kg5uoF/fzzy_config-0.7.7%2B1.20.1%2Bforge.jar
B|geckolib-forge-1.20.1-4.8.6.jar|1045192|48492c749e3ef4ed12ee4211430e51b67c4aa05ac022fe18b498686769b430b2de925966b6739d6f277fa8c25dc92028892e4e4259d90f1816ce1415cd37113e|https://cdn.modrinth.com/data/8BmcQJ2H/versions/l8N3pwg6/geckolib-forge-1.20.1-4.8.6.jar
B|guardvillagers-1.20.1-1.6.20.jar|204837|3c5a61a5d12e186dbf9ee76c23ab123e425bcea0828f04c1b07cda31b153688af26b2922a8276dd0c251f3c4019eaca715d591901a80837e39c145fc5d8aa79a|https://cdn.modrinth.com/data/H1sntfo8/versions/MOpy8RE8/guardvillagers-1.20.1-1.6.20.jar
B|kotlinforforge-4.13.0-all.jar|8131545|1a49bac34deb37bb21f8238deb121ab0bcd3dd03c4232da7fb49d7f9e14823c622f70c782d32069b85528371c534ae81dbdc17be5a578a8fcc635709e1792f90|https://cdn.modrinth.com/data/ordsPcFz/versions/mgARHmaN/kotlinforforge-4.13.0-all.jar
B|L_Enders_Cataclysm-3.31.jar|73916104|0dccedd79e3e555f5a38075612d91aec23e1f6ca674e7637ea88c669095b44554385abb75826dfa5a0170585c6b3c3b6d9465bed049c0186d80f75d88f45c5e8|https://cdn.modrinth.com/data/46KJle7n/versions/C3H0azzB/L_Enders_Cataclysm-3.31.jar
B|lionfishapi-3.0.jar|101931|a7cf6c9bf27a77b45efe434a166f9c99efdb6db14e5d88ce8417c6364aea9d250a9f43627e9e0ac162e106517fccf51cebb5035852c8449fb7fb299a083770c4|https://cdn.modrinth.com/data/FoVacERa/versions/CPftDBcY/lionfishapi-3.0.jar
B|lithostitched-forge-1.20.1-1.4.12.jar|480788|bb96c8518cf0ccfa1210fee4f01ff38cbee09c3b7f82df330cef8fe4d2c8cfca19a1c7d36136fdd3f23804cb814317de99f907cd5880a8bf1229397e0b2ffc25|https://cdn.modrinth.com/data/XaDC71GB/versions/Uqt1Zm1l/lithostitched-forge-1.20.1-1.4.12.jar
B|modernfix-forge-5.28.9+mc1.20.1.jar|1045690|3030c924c9b059fe7154c06d4c6c061eb152c5c543207cdf1e884775aac34842b8c2d279abf13e97a077a2835b845efddc717f11d6f134c99d5335d120754026|https://cdn.modrinth.com/data/nmDcB62a/versions/bN1zN6sT/modernfix-forge-5.28.9%2Bmc1.20.1.jar
B|mowziesmobs-1.8.2.jar|36033850|c1c5f7b8cba4dbbe57f8eb7150bea94a72076ef4ae923adf7fe1147eef703e4fedc7914a12d51fb4152faccaad94c4053ce3ff21cca8905bf2da17de61db43b0|https://cdn.modrinth.com/data/BFbX9xcm/versions/acYEfsJa/mowziesmobs-1.8.2.jar
B|naturalist-5.0pre2+forge-1.20.1.jar|3793857|431f72f970c53827d2e69cda078d327dc538700b0bc2588c98cee47c81c923f6a8709a3d2520bfd8485e6a934c426839239809e5cad5541e1de6ea55726f6c5a|https://cdn.modrinth.com/data/F8BQNPWX/versions/LbtmTtvK/naturalist-5.0pre2%2Bforge-1.20.1.jar
B|NaturesCompass-1.20.1-1.12.0-forge.jar|227495|885671553f322c3125557343a66260b0723e6ad474d6786b1f252712162fee6175666f6ec640969dd9e0e09a26e95a69c3ab3626d78341644d3c0c86a244939c|https://cdn.modrinth.com/data/fPetb5Kh/versions/eRSDvCjN/NaturesCompass-1.20.1-1.12.0-forge.jar
B|player-animation-lib-forge-1.0.2-rc1+1.20.jar|181437|cb9f6a3aaa943823a85fdd716ddb3c7623af2b3520926c3a98d170c52d31908894808fb61c52bea39bae622dbab59d50b4bad56f7ca0533a9c3350d412c33729|https://cdn.modrinth.com/data/gedNE4y2/versions/xe2EVE6q/player-animation-lib-forge-1.0.2-rc1%2B1.20.jar
B|radium-mc1.20.1-0.12.4+git.26c9d8e.jar|713454|7b59c491d72801257c740626faab8c14ed580db28493c474147341531bca3de5ea822d4042d3786ae619449b6f6ffc1001a1cdc1b9276ec900e57ab17dd8989a|https://cdn.modrinth.com/data/2gvRmQXx/versions/n947JjJH/radium-mc1.20.1-0.12.4%2Bgit.26c9d8e.jar
B|simplyswords-forge-neoforge-1.70.2-1.20.1.jar|15765792|f4ba377dc5a3cfa99859933c45746f2c730e5fa2b7a0af40fc3b93a396fa3f671799231af0286e9766e5629a334105f1ede63668a3aa9fff72fbf5f97a76ac61|https://cdn.modrinth.com/data/bK3Ubu9p/versions/Na6e94J1/simplyswords-forge-neoforge-1.70.2-1.20.1.jar
B|SimplyTooltips-forge-0.1.5-1.20.1.jar|5418741|802790a630344de51c74f30e02ac1a2454b6dbc8450e7ea0101495a9196a7d320ad746b4a4628fa43f6e615b6bf15acd9574791c69c4ce5caea756e71dfc5895|https://cdn.modrinth.com/data/6avVoBVB/versions/s87jNabF/SimplyTooltips-forge-0.1.5-1.20.1.jar
B|Steam_Rails-1.7.4+forge-mc1.20.1.jar|17058058|ac3e619a2fb8d0a70a9b6efa48cee6212c642afbfa3271ad577a2f46427d109fda3025f4f2b6be818481706ee4e1076dcbcc8fe7e5083e06a58f18ee529de334|https://cdn.modrinth.com/data/ZzjhlDgM/versions/sWuWpSM1/Steam_Rails-1.7.4%2Bforge-mc1.20.1.jar
B|TerraBlender-forge-1.20.1-3.0.1.11.jar|107575|a784082052e229167f52f01a4ec5d0a7d94a27f2832f5df6918a99f5b680818c8d7c0116fd4897cdff044e9d2bc3129a13ba1454d1cd3ec9d851260d8c2c97fc|https://cdn.modrinth.com/data/kkmrDlKT/versions/IfcgopfA/TerraBlender-forge-1.20.1-3.0.1.11.jar
B|voicechat-forge-1.20.1-2.6.22.jar|4923439|23c8b3a593fe506af8d8e0edc0afb45349777d5cdea41ffc3fa99afc2e3b9bc7770bb9951f674017ea5b3c23e111b0c6031ebd61820c9a0b5191e3992d9c8798|https://cdn.modrinth.com/data/9eGKb6K1/versions/S11m0QIb/voicechat-forge-1.20.1-2.6.22.jar
O|appleskin-forge-mc1.20.1-2.5.1.jar|47428|3176f928fb6c60d27f5edb610ca4ab0236175404eebf32797a1ec6cdd794bb294a260231579578536d03571377e43c6181adc75d8dd2c0733f17fce4f7e636b9|https://cdn.modrinth.com/data/EsAfCjCV/versions/XdXDExVF/appleskin-forge-mc1.20.1-2.5.1.jar
O|embeddium-0.3.31+mc1.20.1.jar|1320675|ffbf2da4685260a4d5c14c621708bd20722563f084f042d3dfb0a7b87f048e39299648c854a93939129da0d23a15a91ec628560d601e76074b08e275f6e132e9|https://cdn.modrinth.com/data/sk9rgfiA/versions/UTbfe5d1/embeddium-0.3.31%2Bmc1.20.1.jar
O|entityculling-forge-1.12.3-mc1.20.1.jar|1532642|064a3b6f7bc625fe3dfe467eae4533cc7c53df4eacba53d81d945881900d906d1491875038cd1971806295d4150e0f44cfb70c7d982f3a86cb744771c0839ac3|https://cdn.modrinth.com/data/NNAgCjsB/versions/cpYS7AdN/entityculling-forge-1.12.3-mc1.20.1.jar
O|ImmediatelyFast-Forge-1.5.6+1.20.4.jar|532088|7fe3a5a42c72c220e4aad0f7e525d491fbc3efd90365c69dee45fe3bd68c84d3f12293200850aa919b599faf780d811c72b11b329aef1c1e9a6808bcf789a1a9|https://cdn.modrinth.com/data/5ZwdcRci/versions/6XSg01MA/ImmediatelyFast-Forge-1.5.6%2B1.20.4.jar
O|BadOptimizations-3.0.1-1.20.1.jar|444649|cd95bc7ec81455790d2e288d7f29c03e21d92d1646467cd4375653a175e3e8ae5144a9884f39784c8ce6bcb7ba07704edf2f8ca4dec7a1ea2e71f945b7f4fe3a|https://cdn.modrinth.com/data/g96Z4WVZ/versions/o0bSalN4/BadOptimizations-3.0.1-1.20.1.jar
O|colorwheel-forge-1.3.3+mc1.20.1.jar|1143108|5c18c96dac8a06c3527ffe22b5c956920039ee1c4b802773eb2d2d2832f1dd2cfc898914828961e67908cf477907f98d27ea597bd4ea7d64cd6719fa24331712|https://cdn.modrinth.com/data/BzHgFoGz/versions/L3RPouTA/colorwheel-forge-1.3.3%2Bmc1.20.1.jar
O|FallingTree-1.20.1-4.3.6.jar|401913|5379f6161037d94190b040639f077314f151035b804f432a0f9082271a9fddd630eeee4a599ce4ff26a1a6fa57eedfc7b25c551d2d68cd130823f18bd2145ad9|https://cdn.modrinth.com/data/Fb4jn8m6/versions/SLGqTNx5/FallingTree-1.20.1-4.3.6.jar
O|Jade-1.20.1-Forge-11.13.3.jar|553487|72025c4ad6d26522bafe3d5d6ac9d4702c006a868312cb34df8a7a2398a4618205839607b129c167fd176e58cb7655f08e3afbf1993925c80d4fcc559c45a037|https://cdn.modrinth.com/data/nvQzSEkH/versions/xJQHCmWJ/Jade-1.20.1-Forge-11.13.3.jar
O|MouseTweaks-forge-mc1.20.1-2.25.1.jar|76237|a3bb0272c0a1a3be9250dfee030bb8f86217fa6a32bd534be8c940fdd8c466c800c2df85874877983ced36ecfc28c8ced6c0d42107c1ab621385b4be9a7c65eb|https://cdn.modrinth.com/data/aC3cM3Vq/versions/7JVXOe3K/MouseTweaks-forge-mc1.20.1-2.25.1.jar
O|Neruina-2.1.1-forge+1.20.1.jar|3083386|8597526b68383230c44f8078dfa3755429ab1bcd5d5a349ffd590745bf23622b2694320f3b450ce6efa2bf68a6d5663bcb2549ddb6c6bc3f565cc101b76d3a6c|https://cdn.modrinth.com/data/1s5x833P/versions/3dEDxcSK/Neruina-2.1.1-forge%2B1.20.1.jar
O|oculus-mc1.20.1-1.8.0.jar|2851119|1bb4ac77400d6684347988ed298a692c2cb15cf7923693607eb8739b171a20fef7412259e9e157111d9ce21779badab386029956f7d2283a9e611722a373e9d5|https://cdn.modrinth.com/data/GchcoXML/versions/iQ1SwGc3/oculus-mc1.20.1-1.8.0.jar
O|open-parties-and-claims-forge-1.20.1-0.34.1.jar|2054971|18d31c97aa8cbc42f422fed4e7eae519dbd4dde21fde8e9d0faa3584b3fd64d4192db2be59fda62936692f7e724b4977093911da334aaa28dfbcfa70bbea0077|https://cdn.modrinth.com/data/gF3BGWvG/versions/guurXl3W/open-parties-and-claims-forge-1.20.1-0.34.1.jar
O|sound-physics-remastered-forge-1.20.1-1.5.1.jar|206984|5509a7b51ec1d57aae2af0a0200bda474539fcfe28303f3ff0158ba95b8e7a88ae023d8a9bd97d4626a6a8ce809506e19cdcb05b76e8be5bf8a0450c5d6a46b1|https://cdn.modrinth.com/data/qyVF9oeo/versions/x0sJ9PeR/sound-physics-remastered-forge-1.20.1-1.5.1.jar
R|supermartijn642configlib-1.1.8-forge-mc1.20.jar|206584|476595aacc7c66a0cf7bcd56143975122ea54ae4c5b61a232d3b0b9b1e3c013575efcc05de31a5d2c4e129542bfd8ae255a25d1486a4e08961cc4a303940fd19|https://cdn.modrinth.com/data/LN9BxssP/versions/ZKor79dR/supermartijn642configlib-1.1.8-forge-mc1.20.jar
O|xaerominimap-forge-1.20.1-26.6.0.jar|2196194|9c566a2b9537c37b438a38a060cc251187e6643e96522466c50c90c7fa747a4e4edc3a5fff0f31fb042e1eeefd047df2a57d1bbe6a3d741837cef8cdb6426a25|https://cdn.modrinth.com/data/1bokaNcj/versions/dB6E0CY9/xaerominimap-forge-1.20.1-26.6.0.jar
O|xaeroworldmap-forge-1.20.1-1.47.0.jar|1429424|a8c775ad1645cd3dc922072955fff65f7874bd6a1c99e6a61d370e7a9a5880e450ba61dafa6c719ad8f719fcff3b17ec6124b7f47288009547b4b136d81e5657|https://cdn.modrinth.com/data/NcUtCpym/versions/KtEupJvB/xaeroworldmap-forge-1.20.1-1.47.0.jar
R|artifacts-forge-9.5.20.jar|850972|d3d95d6ef25deed30038a61c087cdb73164c5383eeea78f826300f8a9c3e7c86ac58a67f30b2545c087017c4e8bcbe4d3a641d23fa0614dde646e1f5fd985fe0|https://cdn.modrinth.com/data/P0Mu4wcQ/versions/wvGxoBog/artifacts-forge-9.5.20.jar
R|bookofdragons-1.4.2-1.20.1.jar|13729098|47e1e70a084b21a2b25da1ae951b1edd5a4c7a977b97d42515f4373fd5b91bd65d72a9fdf77695c9e9cde4542ff909865328999f567a6b3c6ff5881bdd955301|https://cdn.modrinth.com/data/fJee0CPJ/versions/uJpUGHKB/bookofdragons-1.4.2-1.20.1.jar
R|carryon-forge-1.20.1-2.1.2.7.jar|439457|4f75afb703dd71c322d4e2e27d28d7ab4afeb0c242bcee6d1eb5fef59ee4347352f1ca55f1826743957d2e95a951ed13884356485b0a979b14010915079e2c29|https://cdn.modrinth.com/data/joEfVgkn/versions/edGQD16r/carryon-forge-1.20.1-2.1.2.7.jar
R|createdeco-2.0.3-1.20.1-forge.jar|3509013|50b7e9bb7b09d720160b2491528f2ab751ad2299541be75cc6941e6b6c3d2d40faff5c5fa07a1bea9e3f43b73146ef6e0fdf6a106e65246b9767dd81053766bf|https://cdn.modrinth.com/data/sMvUb4Rb/versions/e9gaSRMd/createdeco-2.0.3-1.20.1-forge.jar
R|crittersandcompanions-forge-1.20.1-2.7.2.jar|2113043|864204e07a07e501ef75de7fb3f8054c08920ba39fd3088b0f906fa266e43fb3a64b6671c530fc2c1c1118de74b62496ec691b16b3d07c2bb6a816cf8487b00e|https://cdn.modrinth.com/data/Yd4wb5wZ/versions/fGklnhZz/crittersandcompanions-forge-1.20.1-2.7.2.jar
R|emotecraft-for-MC1.20.1-2.2.7-b.build.50-forge.jar|680255|46ac9c5260232edd24f16d1724fe1acd0690f448927ba888add9d3a7a3a24fc6bec91ff171686ef7feb49f8ded40f9c7a53b25559ea8e9c60133dfdafde89e89|https://cdn.modrinth.com/data/pZ2wrerK/versions/2f5mEUPY/emotecraft-for-MC1.20.1-2.2.7-b.build.50-forge.jar
R|FarmersDelight-1.20.1-1.3.4.jar|3311051|932ae0ab95fa0755bb5a79fbf1d1e31d0e86f3c0f5186796ed06973a3019a618ee8c66a4eae5b901909aed6232abb2bd3b1ff0e1905f74fc70644fada94a80b5|https://cdn.modrinth.com/data/R2OftAxM/versions/SiIpcZzM/FarmersDelight-1.20.1-1.3.4.jar
R|faunaengine-1.3+1.20.1-forge.jar|3831061|6fa7826867aa4b116a8fea9cf22d0116675f9a27e04ad99600c4b21c3b7b7b3cdc72b00779daa5ad047fee293f5d065fd2382ca04bb9f01025974b46dbcc8063|https://cdn.modrinth.com/data/94WRYNtT/versions/98U2IeKC/faunaengine-1.3%2B1.20.1-forge.jar
R|FramedBlocks-9.4.3.jar|4251314|19a098bbf9ee7ee39f6b785bbce5f87b9dca58a491fa16eba2f38cfa106f37ee90c1ce56686a50adef8f5d3086e3c22a6127ed02bdf3f80d57297c8f7c1b49fc|https://cdn.modrinth.com/data/wbgfS34j/versions/lSiHA1qU/FramedBlocks-9.4.3.jar
R|hapi-forge-1.20.1-1.2.1.jar|1442616|692a475e1cfc16359321015f54ea18cc0ec6f515baff71c3bc20b46195a52cebc1adc1f2852fe6b11652941587ef8b7fd3487e7b3ad1440c7b88eb4e716af02d|https://cdn.modrinth.com/data/yv9f5EAG/versions/TgghJ7qM/hapi-forge-1.20.1-1.2.1.jar
R|hybrid_aquatic-forge-1.20.1-1.7.5.jar|6824578|171ea8e5f73901b73a8a3c5701047bf3035f04f148f7c19e503b02ecd3ee5ca468c4d1ec1e81aa167e816411b3a6ee2275b36d2a358858f4af0d8390a76a2af4|https://cdn.modrinth.com/data/HH4FjUqN/versions/E0Lnb2d7/hybrid_aquatic-forge-1.20.1-1.7.5.jar
R|lootr-forge-1.20-0.7.35.94.jar|463485|a04c6371376bfdac2b10cbb2bb9af7ded10ac26faaeb252b59aab2f02c2b2064c2c4ab665fb6ea218243e89d6f237d878c6951638bb948edead2c0a604dd023a|https://cdn.modrinth.com/data/EltpO5cN/versions/mWTXC1ZX/lootr-forge-1.20-0.7.35.94.jar
R|moonlight-1.20-2.16.39-forge.jar|1423451|972d18375a4d028e421d755c111d0a523787b831fabb3160d5c5eced0df9b863f2fb515582b6fc117995c2abf908e17eb6fd17e88cf62e0c8f6adcbd777a3f17|https://cdn.modrinth.com/data/twkfQtEc/versions/rF6052yd/moonlight-1.20-2.16.39-forge.jar
R|sophisticatedbackpacks-1.20.1-3.26.27.2293.jar|1350084|36f0ac4b20237f1e2fb5c5559f1cb2a528a45dc6e9e0a4ee8623ce1f435682083caff88cfdd223c11f2239c186a505f8d6b4ac7f35642aa48704f990a5a1abc8|https://cdn.modrinth.com/data/TyCTlI4b/versions/WVSWWqHW/sophisticatedbackpacks-1.20.1-3.26.27.2293.jar
R|sophisticatedbackpackscreateintegration-1.20.1-0.1.13.193.jar|97694|8b977ae2736842fc9ef4d0672c23626c639413bb216a4aca9425f52588389227e23223723df688e5d2f56fa1fff2c7bc19e06ad498dafd275672d8a3c8ed2a04|https://cdn.modrinth.com/data/s85zLEDe/versions/E16cU80t/sophisticatedbackpackscreateintegration-1.20.1-0.1.13.193.jar
R|sophisticatedcore-1.20.1-1.5.47.2523.jar|1811716|92fbb2ba92749d7fdf5a8aa16e282da0389e2ea1eed4f792ddbfa580d35637b8b6d17efc9586443893c1cdb83ab5ccc11aeb543c5bb3d4d485660f3f7b572b8a|https://cdn.modrinth.com/data/nmoqTijg/versions/dhjpc9g6/sophisticatedcore-1.20.1-1.5.47.2523.jar
R|sophisticatedstorage-1.20.1-1.5.29.2277.jar|2124668|f6157a64a364f44661e084f1c94a437b41dbb21a6a129378d94246ee10062833256cd48f23665780efbd521eda4cd1681007ca1d4bed96f1ac1809ec5f074c37|https://cdn.modrinth.com/data/hMlaZH8f/versions/i41v0lcg/sophisticatedstorage-1.20.1-1.5.29.2277.jar
R|supplementaries-1.20-3.1.45-forge.jar|13687393|c36348069266890b8476e515bd44a571c6632a406a61b2d2e4fc121fd47fdbb2127e28dbffc8dff0242b8e2dea1968e64c68a370408aee9d090b26070e767bdf|https://cdn.modrinth.com/data/fFEIiSDQ/versions/geO7x6Vi/supplementaries-1.20-3.1.45-forge.jar
R|tombstone-1.20.1-9.1.5.jar|2560746|57283c5dce944a4eaec4240a0d2bb33d5c6f009a5b6a7a7334f48c286aa17ecd794e7025ff87e61b5555ce29667eb2ad336d92e4235d1384e0172b485e23338a|https://cdn.modrinth.com/data/YT5K34AB/versions/nTAliy2r/tombstone-1.20.1-9.1.5.jar
R|yet_another_config_lib_v3-3.6.6+1.20.1-forge.jar|1105891|7fdd923ae94c1ada9bf0524f21cdfbb4f870ea93b26d02f369829585892fc5a2f61e60f43a6686ee611ff11bde8f123f178279e2de453c8fb320264153a0e8d9|https://cdn.modrinth.com/data/1eAoo2KR/versions/sCWgXDYQ/yet_another_config_lib_v3-3.6.6%2B1.20.1-forge.jar
R|YungsApi-1.20-Forge-4.0.6.jar|370524|7d83d94a90e55a712f6508485c044ff202916e9b9b9166b75177cb8f2eb919543bbbe1547d11c41cfd4763820f934235f47c0b26dd9e89bc1030954afa9fb889|https://cdn.modrinth.com/data/Ua7DFN59/versions/PJOYAmAs/YungsApi-1.20-Forge-4.0.6.jar
O|jei-1.20.1-forge-15.56.0.205.jar|1778129|1306fe15c81d54aa9ff8f3d9f04812c0d61ffaaae433c29621f926db8f8e2c898669ccdd99e025849859d38b7a2eac170c466390b467f4dfa77542b5dbdd1678|https://cdn.modrinth.com/data/u6dRKJwZ/versions/9jqubC9n/jei-1.20.1-forge-15.56.0.205.jar
R|expandability-9.0.4.jar|80765|1894912ec74d1379cbe86e0197955daadf3998f398abe8d01d5f8636e8035db87bc0c0f786c726426cd465ec9ecdcd89f62e5b5ceb23ac4f506632e84295e2ca|https://mediafilez.forgecdn.net/files/5301/414/expandability-9.0.4.jar
'@

# Volitelné mody: vzor souboru = popisek, co mod dělá. Pořadí tady = pořadí v nabídce, „+FPS“ se v ní zvýrazní.
$Pretty = [ordered]@{
    '^embeddium' = 'Embeddium +FPS', 'Rychlejší vykreslování světa. Základ, na FPS má největší vliv.'
    '^entityculling' = 'Entity Culling +FPS', 'Nekreslí moby a truhly, které máš schované za zdí.'
    '^ImmediatelyFast' = 'ImmediatelyFast +FPS', 'Rychleji kreslí moby, částice, texty a ukazatele na obrazovce.'
    '^BadOptimizations' = 'BadOptimizations +FPS', 'Nepočítá znovu světlo a barvu oblohy, když se nezměnily.'
    '^oculus' = 'Oculus (shadery)', 'Umožní zapnout shadery (FPS s nimi klesne). Potřebuje Embeddium.'
    '^colorwheel' = 'Colorwheel +FPS', 'Zrychlí stroje z Create, když hraješ se shadery. Potřebuje Oculus.'
    '^xaerominimap' = "Xaero's Minimap", 'Minimapa v rohu obrazovky.'
    '^xaeroworldmap' = "Xaero's World Map", 'Velká mapa všeho, co jsi prozkoumal.'
    '^jei-' = 'JEI (recepty)', 'Seznam všech předmětů a receptů vedle inventáře.'
    '^jade' = 'Jade (info o blocích)', 'Ukáže, na jaký blok nebo moba se díváš.'
    '^appleskin' = 'AppleSkin (jídlo)', 'Ukáže, kolik hladu ti jídlo doplní.'
    '^mouse-?tweaks' = 'Mouse Tweaks', 'Věci v inventáři přesouváš tažením myši a kolečkem.'
    '^sound-?physics' = 'Sound Physics', 'Ozvěna v jeskyních a tlumený zvuk za zdí.'
    '^fallingtree' = 'FallingTree (kácení)', 'Skácíš celý strom naráz.'
    '^neruina' = 'Neruina (proti pádům)', 'Když se rozbije mob nebo blok, vypne ho, místo aby spadla hra.'
    '^open-parties-and-claims' = 'Open Parties and Claims', 'Zabraná území a party.'
}

function Get-ModList {
    foreach ($l in ($ModManifest -split "`r?`n")) {
        if (-not $l.Trim()) { continue }
        $p = $l.Trim().Split('|')
        $label = $p[1]; $note = ''; $rank = 0
        foreach ($k in $Pretty.Keys) { if ($p[1] -match $k) { $label, $note = $Pretty[$k]; break }; $rank++ }
        [pscustomobject]@{ Group = $p[0]; File = $p[1]; Size = [long]$p[2]; Sha512 = $p[3]; Url = $p[4]; Label = $label; Note = $note; Rank = $rank }
    }
}

$CacheDir = if ($env:T4C_CACHE) { $env:T4C_CACHE } else { Join-Path $env:LOCALAPPDATA 'T4C-MC\cache\mods' }

# Stáhne mody do mezipaměti (4 souběžně, ověřuje SHA-512). Vrací tabulku soubor -> cesta.
function Get-ModFiles([object[]]$Items) {
    [void][IO.Directory]::CreateDirectory($CacheDir)
    $dl = @($Items)
    $paths = @{}
    if ($dl.Count) {
        $mb = [Math]::Round(($dl | Measure-Object Size -Sum).Sum / 1MB, 1)
        Write-Log "Stahuji $($dl.Count) modů ($mb MB), mezipaměť: $CacheDir"
        & $Progress 0 'Stahuji mody z Modrinthu'
        $dests = [string[]]@($dl | ForEach-Object { Join-Path $CacheDir $_.File })
        $errs = [T4CUI]::DownloadAll([string[]]@($dl.File), [string[]]@($dl.Url), [string[]]@($dl.Sha512), [long[]]@($dl.Size), $dests, 4)
        if ($errs.Count) {
            foreach ($e in $errs) { Write-Log "Stažení selhalo: $e" 'ERROR' }
            throw "Nepodařilo se stáhnout $($errs.Count) modů.`nZkontroluj připojení k internetu a zkus to znovu.`n`n$($errs[0])"
        }
        for ($i = 0; $i -lt $dl.Count; $i++) { $paths[$dl[$i].File] = $dests[$i] }
        Write-Log 'Mody staženy a ověřeny (SHA-512)' 'OK'
    }
    return $paths
}

# --- Java + Forge ----------------------------------------------------------
function Install-PortableJava([scriptblock]$Progress) {
    $info = (Invoke-RestMethod -Uri $Cfg.JavaApi -UseBasicParsing -Headers @{ 'User-Agent' = 'T4C-MC-Installer/1.0' })[0].binary.package
    $dir = $JavaDir; [void][IO.Directory]::CreateDirectory($dir)
    $zip = Join-Path $WorkDir 't4c-jre17.zip'
    Get-Download $info.link $zip $Progress 'Java 17'
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $info.checksum) { Remove-Item -LiteralPath $zip -Force; throw 'Stažená Java nemá správný kontrolní součet. Zkus to znovu.' }
    [void](Expand-ZipEntries $zip $null $dir -Progress $Progress -What 'Rozbaluji Javu 17')
    [IO.File]::Delete($zip)
    $java = Get-ChildItem -LiteralPath $dir -Recurse -Filter java.exe | Select-Object -First 1
    if (-not $java) { throw 'Javu se nepodařilo rozbalit.' }
    Write-Log "Java 17 nainstalována do $($java.FullName)" 'OK'
    return [pscustomobject]@{ Path = $java.FullName; Major = 17 }
}

function Install-Forge([string]$GameDir, [string]$JavaExe, [scriptblock]$Progress) {
    [void][IO.Directory]::CreateDirectory($GameDir)
    $lp = Join-Path $GameDir 'launcher_profiles.json'
    if (-not (Test-Path -LiteralPath $lp) -and -not (Test-Path -LiteralPath (Join-Path $GameDir 'launcher_profiles_microsoft_store.json'))) {
        [IO.File]::WriteAllText($lp, '{"profiles":{},"settings":{},"version":3}', $Utf8)
        Write-Log 'Vytvořen prázdný launcher_profiles.json (launcher zatím nebyl spuštěn)' 'WARN'
    }
    $jar = Join-Path $GameDir 't4c-forge-installer.jar'
    Get-Download $Cfg.ForgeUrl $jar $Progress "Forge $($Cfg.ForgeVersion)"
    if ((Get-FileHash -LiteralPath $jar -Algorithm SHA256).Hash -ne $Cfg.ForgeSha256) { Remove-Item -LiteralPath $jar -Force; throw 'Stažený Forge installer nemá správný kontrolní součet. Zkus to znovu.' }
    & $Progress -1 'Instaluji Forge (může to trvat pár minut)...'
    Write-Log "Spouštím Forge installer (--installClient) v $GameDir s Javou $JavaExe"
    # Relativní cesty + pracovní složka: obejde problémy Javy s diakritikou v argumentech.
    # Výstup Forge zachytíme sami do t4c-forge.log: vlastní log si Forge u cest s diakritikou ukládá jinam a ztratil by se.
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $env:ComSpec; $psi.Arguments = '/d /c ""' + $JavaExe + '" -jar t4c-forge-installer.jar --installClient . > t4c-forge.log 2>&1"'; $psi.WorkingDirectory = $GameDir
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $p = [Diagnostics.Process]::Start($psi)
    $flog = Join-Path $GameDir 't4c-forge.log'
    while (-not $p.HasExited) {
        Start-Sleep -Milliseconds 250
        $last = Get-LastLine $flog
        if ($last) { & $Progress -1 ('Forge: ' + $last) }
    }
    $p.WaitForExit()
    $ftext = ''
    if (Test-Path -LiteralPath $flog) {
        try { $ftext = [IO.File]::ReadAllText($flog) } catch {}
        try { [IO.File]::AppendAllText($LogPath, "----- Forge installer log -----`r`n" + $ftext + "`r`n----- konec Forge logu -----`r`n", $Utf8) } catch {}
        Remove-Item -LiteralPath $flog, "$jar.log", (Join-Path $GameDir 'installer.log') -Force -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath $jar -Force -ErrorAction SilentlyContinue
    $ok = Test-Path -LiteralPath (Join-Path $GameDir "versions\$($Cfg.ForgeId)\$($Cfg.ForgeId).json")
    if ($p.ExitCode -ne 0 -or -not $ok) {
        if ($ftext -match 'Failed to (download|establish connection)|ConnectException|SocketTimeout|UnknownHost|SSLHandshake') {
            throw "Forge nemohl stáhnout své knihovny (síť, firewall nebo antivirus).`nZkus to znovu, případně na chvíli vypni VPN nebo antivirus, nebo zkus jinou síť.`nPodrobnosti jsou v $LogPath"
        }
        throw "Instalace Forge se nepovedla (kód $($p.ExitCode)). Podrobnosti jsou v $LogPath"
    }
    Write-Log "Forge $($Cfg.ForgeId) nainstalován" 'OK'
}

# Zajistí profil s Forge v oficiálním launcheru: když chybí (Forge byl už dřív nainstalovaný, nebo ho launcher smazal),
# vytvoří 'T4C MC'. Paměť nastaví jen tam, kde ještě žádná -Xmx není.
function Set-ForgeProfileMemory([string]$GameDir) {
    $gb = 8; try { $gb = [Math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB) } catch {}
    $x = if ($gb -ge 16) { 6 } elseif ($gb -ge 12) { 5 } else { 4 }
    $jvm = "-Xmx${x}G -XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=50 -XX:+UnlockExperimentalVMOptions -XX:G1NewSizePercent=20 -XX:G1ReservePercent=20 -XX:G1HeapRegionSize=16M"
    $set = $false
    $files = @('launcher_profiles.json', 'launcher_profiles_microsoft_store.json' | Where-Object { Test-Path -LiteralPath (Join-Path $GameDir $_) })
    if (-not $files.Count) { [IO.File]::WriteAllText((Join-Path $GameDir 'launcher_profiles.json'), '{"profiles":{},"settings":{},"version":3}', $Utf8); $files = @('launcher_profiles.json') }
    foreach ($f in $files) {
        $p = Join-Path $GameDir $f
        $j = [IO.File]::ReadAllText($p) | ConvertFrom-Json
        $changed = $false
        if (-not $j.profiles) { $j | Add-Member -NotePropertyName profiles -NotePropertyValue ([pscustomobject]@{}) -Force }
        if (-not @($j.profiles.PSObject.Properties | Where-Object { $_.Value.lastVersionId -eq $Cfg.ForgeId }).Count) {
            $now = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
            $j.profiles | Add-Member -NotePropertyName 't4c-mc' -NotePropertyValue ([pscustomobject][ordered]@{ created = $now; icon = 'Furnace'; lastUsed = $now; lastVersionId = $Cfg.ForgeId; name = 'T4C MC'; type = 'custom' }) -Force
            Write-Log "Profil s Forge v ${f} chyběl: vytvořen profil 'T4C MC'" 'OK'; $changed = $true
        }
        $memSet = $false
        foreach ($prop in $j.profiles.PSObject.Properties) {
            $pr = $prop.Value
            if ($pr.lastVersionId -eq $Cfg.ForgeId -and -not ("$($pr.javaArgs)" -match '-Xmx')) {
                if ($pr.PSObject.Properties['javaArgs']) { $pr.javaArgs = $jvm } else { $pr | Add-Member -NotePropertyName javaArgs -NotePropertyValue $jvm }
                $changed = $true; $memSet = $true
            }
        }
        if ($changed) {
            Copy-Item -LiteralPath $p -Destination "$p.t4c-zaloha" -Force
            [IO.File]::WriteAllText($p, ($j | ConvertTo-Json -Depth 32), $Utf8)
        }
        if ($memSet) { Write-Log "Profil Forge v ${f}: nastavena paměť ${x} GB" 'OK'; $set = $true }
    }
    if ($set) { return $x } else { return 0 }
}

function Get-LastLine([string]$Path) {
    try {
        $fs = New-Object IO.FileStream($Path, 'Open', 'Read', 'ReadWrite')
        try { $n = [int][Math]::Min(4096, $fs.Length); [void]$fs.Seek(-$n, 'End'); $b = New-Object byte[] $n; [void]$fs.Read($b, 0, $n) } finally { $fs.Dispose() }
        $lines = @(([Text.Encoding]::UTF8.GetString($b) -split "`r?`n") | Where-Object { $_.Trim() })
        if ($lines.Count) { return $lines[-1].Trim() }
    } catch {}
    return $null
}

# --- Hlavní instalace (volá ji menu i testy) ---------------------------------
# full: záloha celé složky mods, pak základ + povinné + vybrané volitelné.
# optional: jen přidá $Optional a odsune $Remove do zálohy.
function Invoke-T4CInstall {
    param([string]$GameDir, [object[]]$Optional = @(), [object[]]$Remove = @(), [ValidateSet('full', 'optional')][string]$Mode)
    $items = @()
    if ($Mode -eq 'full') { $items += @(Get-ModList | Where-Object { $_.Group -eq 'B' -or $_.Group -eq 'R' }) }
    $items += @($Optional | Where-Object { $_ })

    $stamp = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
    $mods = Join-Path $GameDir 'mods'
    $sum = [ordered]@{ GameDir = $GameDir; Backup = $null; Base = 0; Required = 0; Optional = @(); Removed = @(); Moved = @(); Duplicates = @(); Server = ''; Total = 0 }
    $sum.Base = @($items | Where-Object { $_.Group -eq 'B' }).Count
    $sum.Required = @($items | Where-Object { $_.Group -eq 'R' }).Count

    # 1) Stáhnout vše dopředu: když stahování selže, složka mods zůstane nedotčená.
    Set-UIStep 'Stahování modů'
    $got = Get-ModFiles $items

    # 2) Záloha a kopírování
    Set-UIStep 'Instalace modů'
    [void][IO.Directory]::CreateDirectory($GameDir)
    $backupDir = Join-Path $GameDir "mods_backup_$stamp"
    $n = 2; while (Test-Path -LiteralPath $backupDir) { $backupDir = Join-Path $GameDir "mods_backup_${stamp}_$n"; $n++ }
    if ($Mode -eq 'full' -and (Test-Path -LiteralPath $mods) -and @(Get-ChildItem -LiteralPath $mods -Force).Count -gt 0) {
        [IO.Directory]::Move($mods, $backupDir)
        $sum.Backup = $backupDir
        Write-Log "Původní mody zazálohovány do $backupDir" 'OK'
    }
    [void][IO.Directory]::CreateDirectory($mods)

    foreach ($r in @($Remove | Where-Object { $_ })) {
        $p = Join-Path $mods $r.File
        if (Test-Path -LiteralPath $p) {
            [void][IO.Directory]::CreateDirectory($backupDir); Move-Item -LiteralPath $p -Destination $backupDir
            $sum.Removed += $r.Label; $sum.Backup = $backupDir
            Write-Log "Odebráno (přesunuto do zálohy): $($r.File)" 'OK'
        }
    }

    $new = New-Object Collections.Generic.List[string]
    $srcs = @($items | ForEach-Object { $got[$_.File] } | Where-Object { $_ })
    [long]$total = 0; foreach ($s in $srcs) { $total += (Get-Item -LiteralPath $s).Length }; if ($total -le 0) { $total = 1 }
    [long]$done = 0
    foreach ($src in $srcs) {
        $leaf = [IO.Path]::GetFileName($src); $dest = Join-Path $mods $leaf; $len = (Get-Item -LiteralPath $src).Length
        $same = $false
        if (Test-Path -LiteralPath $dest) {
            if ((Get-Item -LiteralPath $dest).Length -eq $len) { $same = $true; Write-Log "Už nainstalováno: $leaf" }
            else { [void][IO.Directory]::CreateDirectory($backupDir); Move-Item -LiteralPath $dest -Destination $backupDir; $sum.Moved += $leaf; $sum.Backup = $backupDir }
        }
        if (-not $same) { [IO.File]::Copy($src, $dest, $true) }
        $new.Add($dest); $done += $len
        & $Progress ([int](100 * $done / $total)) "Kopíruji $leaf"
    }
    if ($Mode -eq 'full') { Write-Log "Nainstalováno: $($sum.Base) základních a $($sum.Required) povinných modů" 'OK' }
    $sum.Optional = @($Optional | Where-Object { $_ } | ForEach-Object { $_.Label })
    if ($sum.Optional.Count) { Write-Log ('Volitelné mody: ' + ($sum.Optional -join ', ')) 'OK' }

    # 3) Duplicity: stejný modId ve dvou jarech
    & $Progress 100 'Kontroluji duplicity...'
    $newNames = @{}; foreach ($p in $new) { $newNames[[IO.Path]::GetFileName($p)] = $true }
    $byId = @{}
    foreach ($f in Get-ChildItem -LiteralPath $mods -Filter *.jar) {
        $ids = [T4CJar]::ModIds($f.FullName)
        foreach ($id in $ids) { if (-not $byId.ContainsKey($id)) { $byId[$id] = New-Object Collections.Generic.List[string] }; $byId[$id].Add($f.Name) }
    }
    foreach ($id in @($byId.Keys)) {
        $files = @($byId[$id] | Select-Object -Unique)
        if ($files.Count -lt 2) { continue }
        $old = @($files | Where-Object { -not $newNames.ContainsKey($_) })
        $fresh = @($files | Where-Object { $newNames.ContainsKey($_) })
        if ($fresh.Count -ge 1 -and $old.Count -ge 1) {
            [void][IO.Directory]::CreateDirectory($backupDir)
            foreach ($o in $old) { if (Test-Path -LiteralPath (Join-Path $mods $o)) { Move-Item -LiteralPath (Join-Path $mods $o) -Destination $backupDir; $sum.Moved += $o; Write-Log "Starší verze '$id' přesunuta do zálohy: $o" 'WARN' } }
            $sum.Backup = $backupDir
            $files = $fresh
        }
        if ($files.Count -ge 2) { $sum.Duplicates += "$id ($($files -join ', '))"; Write-Log "Duplicitní mod '$id': $($files -join ', ')" 'WARN' }
    }
    # 4) Server do seznamu
    if ($Mode -eq 'full') {
        Set-UIStep 'Server a nastavení'
        $r = [T4CNbt]::AddServer((Join-Path $GameDir 'servers.dat'), $Cfg.ServerName, $Cfg.ServerIp)
        $sum.Server = switch ($r) { 'exists' { 'už v seznamu byl' } 'added' { 'přidán do seznamu (ostatní servery zůstaly)' } default { 'přidán (nový seznam serverů)' } }
        Write-Log "Server $($Cfg.ServerName): $($sum.Server)" 'OK'
    }
    $sum.Total = @(Get-ChildItem -LiteralPath $mods -Filter *.jar).Count
    & $Progress 100 'Hotovo'
    Write-Log "Hotovo: $($sum.Total) modů ve $mods" 'OK'
    return [pscustomobject]$sum
}

function Get-PlayerInfo([string]$Kind) {
    $howto = if ($Kind -eq 'prism') { 'V Prism Launcheru spusť instanci.' } else { "V launcheru vyber instalaci s $($Cfg.ForgeId) ('T4C MC' nebo 'forge') a klikni na Hrát. Nevidíš ji? V záložce Instalace zaškrtni nahoře i modované verze." }
    @(
        '#JAK HRÁT'
        "1) $howto"
        "2) Multiplayer → $($Cfg.ServerName) ($($Cfg.ServerIp))"
        '3) Poprvé se zaregistruj:  /register <heslo> <heslo>   (aspoň 8 znaků)'
        '   Příště se přihlas:       /login <heslo>'
        '   Máš originální (koupený) účet? Můžeš použít /online'
        "Mapa světa: $($Cfg.MapUrl)    ·    Voice chat: klávesa V (UDP $($Cfg.VoicePort))"
    )
}

if ($env:T4C_NOGUI) { return }   # testovací režim: jen načíst funkce

# ============================================================================
#  Animované CLI
# ============================================================================
function Get-TargetLabel([string]$Dir) {
    $inst = Split-Path $Dir -Parent
    if ($inst -and (Test-Path -LiteralPath (Join-Path $inst 'mmc-pack.json'))) { return "Prism: $(Split-Path $inst -Leaf)   ($Dir)" }
    return "Oficiální launcher   ($Dir)"
}

function Invoke-Guarded([scriptblock]$Action) {
    try { return (& $Action) }
    catch {
        Write-Log ('Chyba: ' + $_.Exception.Message + "`r`n" + $_.ScriptStackTrace) 'ERROR'
        if ([T4CUI]::ShowError((Get-FriendlyError $_))) { Start-Process notepad.exe -ArgumentList "`"$LogPath`"" }
        return $null
    }
}

function Select-Optional([object[]]$Opt, [bool[]]$State, [string]$Info) {
    $files = @($Opt | ForEach-Object { $_.File }); $needs = @{ oculus = 'embeddium'; colorwheel = 'oculus' }
    $req = [int[]]@(foreach ($f in $files) { $n = $needs[($f -split '-')[0]]; if ($n) { [array]::IndexOf($files, @($files -match "^$n-")[0]) } else { -1 } })
    # Náhled z Modrinthu: ID projektu je v URL souboru (cdn.modrinth.com/data/<id>/...).
    [T4CUI]::Previews([string[]]@($Opt | ForEach-Object { if ($_.Url -match '^https://cdn\.modrinth\.com/data/([A-Za-z0-9]+)/') { $Matches[1] } else { '' } }))
    $res = [T4CUI]::CheckList('Volitelné mody', [string[]]@($Info), [string[]]@($Opt | ForEach-Object { $_.Label }), [string[]]@($Opt | ForEach-Object { $_.Note }), $State, $req)
    if ([T4CUI]::PreviewError) { Write-Log "Náhled z Modrinthu: $([T4CUI]::PreviewError)" 'WARN' }
    if ($null -eq $res) { return $null }
    return , $res
}

function Show-Done($Sum, [int]$MemGb, [string]$Head) {
    $ti = Get-TargetInfo $Sum.GameDir
    $lines = New-Object Collections.Generic.List[string]
    $lines.Add("#$($Sum.Total) modů ve složce $($Sum.GameDir)\mods")
    if ($Sum.Backup) { $lines.Add("Záloha původních modů: $(Split-Path $Sum.Backup -Leaf)") }
    if ($Sum.Removed.Count) { $lines.Add('Odebráno (je v záloze): ' + ($Sum.Removed -join ', ')) }
    if ($Sum.Server) { $lines.Add("Server $($Cfg.ServerName): $($Sum.Server)") }
    if ($MemGb) { $lines.Add("Paměť pro hru: $MemGb GB (profil s Forge)") }
    foreach ($d in $Sum.Duplicates) { $lines.Add("!Duplicitní mod: $d") }
    $lines.Add('')
    foreach ($l in (Get-PlayerInfo $ti.Kind)) { $lines.Add($l) }
    $launcher = Find-Launcher $Sum.GameDir $ti.Kind
    $btn = @(); if ($launcher) { $btn += 'Spustit hru' }; $btn += 'Otevřít složku', 'Menu', 'Konec'
    while ($true) {
        $i = [T4CUI]::Done('T4C MC', $Head, $lines.ToArray(), [string[]]$btn)
        switch ($btn[$i]) {
            'Spustit hru' {
                Write-Log "Spouštím $($launcher.Name)"
                if ($launcher.Args) { Start-Process -FilePath $launcher.Exe -ArgumentList $launcher.Args } else { Start-Process -FilePath $launcher.Exe }
                return 'exit'
            }
            'Otevřít složku' { Start-Process explorer.exe -ArgumentList "`"$($Sum.GameDir)`"" }
            'Menu' { return 'menu' }
            default { return 'exit' }
        }
    }
}

function Start-FullInstall {
    $opt = @(Get-ModList | Where-Object { $_.Group -eq 'O' } | Sort-Object Rank)
    $baseCount = @(Get-ModList | Where-Object { $_.Group -ne 'O' }).Count
    # Colorwheel je vypnutý: pomůže jen se shadery a má otevřená hlášení o blikání a pádech (docs/mody.md).
        $sel = Select-Optional $opt ([bool[]]@($opt | ForEach-Object { $_.File -notmatch '^colorwheel' })) "Základní a povinné mody ($baseCount) se instalují vždy. Tyhle jsou na tobě:"
    if ($null -eq $sel) { return 'menu' }
    $chosen = @(for ($i = 0; $i -lt $opt.Count; $i++) { if ($sel[$i]) { $opt[$i] } })

    $ti = Get-TargetInfo $Script:Target
    $doForge = $false; $needJava = $false
    if ($ti.Kind -eq 'prism' -and -not $ti.ForgeOk) {
        if (-not [T4CUI]::Confirm('Prism bez Forge', [string[]]@("Instance nemá Forge $($Cfg.ForgeVersion) pro Minecraft $($Cfg.McVersion).", "V Prismu: Edit → Version → Install Forge → $($Cfg.ForgeVersion).", '', 'Mody můžu nainstalovat i tak.'), 'Pokračovat', 'Zpět')) { return 'menu' }
    }
    if ($ti.Kind -eq 'official' -and -not $ti.ForgeOk) {
        $doForge = [T4CUI]::Confirm('Chybí Forge', [string[]]@("Ve složce není Forge $($Cfg.ForgeVersion) pro Minecraft $($Cfg.McVersion).", 'Stáhnu oficiální instalátor z maven.minecraftforge.net, ověřím jeho otisk SHA-256 a nainstaluji klienta.', '', '~Bez Forge se mody nenačtou.'), 'Stáhnout Forge', 'Přeskočit')
        if (-not $doForge) { Write-Log 'Instalace Forge přeskočena' 'WARN' }
        if ($doForge -and -not $Script:Java) {
            $needJava = [T4CUI]::Confirm('Chybí Java 17', [string[]]@('Forge installer potřebuje Javu 17 nebo novější a žádnou jsem nenašel.', "Stáhnu Eclipse Temurin 17 (JRE) do $JavaDir.", '~Nic se neinstaluje do systému a nejsou potřeba práva správce.'), 'Stáhnout Javu', 'Zrušit')
            if (-not $needJava) { return 'menu' }
        }
    }
    if ($ti.Kind -eq 'official') {
        while (Get-Process -Name MinecraftLauncher -ErrorAction SilentlyContinue) {
            if (-not [T4CUI]::Confirm('Zavři Minecraft Launcher', [string[]]@('Minecraft Launcher je spuštěný. Při zavření by přepsal seznam instalací a T4C MC by v něm chyběl.', '', 'Zavři ho (i ikonu u hodin) a pak pokračuj.'), 'Je zavřený', 'Zpět')) { return 'menu' }
        }
    }
    $steps = @(); if ($needJava) { $steps += 'Java 17' }; if ($doForge) { $steps += 'Forge' }
    $steps += 'Stahování modů', 'Instalace modů', 'Server a nastavení'
    [T4CUI]::BeginProgress('Instaluji T4C MC', [string[]]$steps)
    if ($needJava) { Set-UIStep 'Java 17'; $Script:Java = Install-PortableJava $Progress }
    if ($doForge) { Set-UIStep 'Forge'; Install-Forge $Script:Target $Script:Java.Path $Progress }
    $sum = Invoke-T4CInstall -GameDir $Script:Target -Optional $chosen -Mode full
    $mem = 0; if ((Get-TargetInfo $Script:Target).Kind -eq 'official') { $mem = Set-ForgeProfileMemory $Script:Target }
    return (Show-Done $sum $mem 'HOTOVO!  Veselé Vánoce a ať to šlape!')
}

function Start-OptionalChange {
    $opt = @(Get-ModList | Where-Object { $_.Group -eq 'O' } | Sort-Object Rank)
    $mods = Join-Path $Script:Target 'mods'
    $state = [bool[]]@($opt | ForEach-Object { Test-Path -LiteralPath (Join-Path $mods $_.File) })
    $sel = Select-Optional $opt $state 'Zaškrtnuté se doinstalují, odškrtnuté se přesunou do zálohy (nic se nemaže).'
    if ($null -eq $sel) { return 'menu' }
    $add = @(); $rem = @()
    for ($i = 0; $i -lt $opt.Count; $i++) {
        if ($sel[$i] -and -not $state[$i]) { $add += $opt[$i] } elseif (-not $sel[$i] -and $state[$i]) { $rem += $opt[$i] }
    }
    if (-not $add.Count -and -not $rem.Count) { [T4CUI]::Message('Beze změny', [string[]]@('Volitelné mody zůstávají tak, jak jsou.')); return 'menu' }
    [T4CUI]::BeginProgress('Upravuji volitelné mody', [string[]]@('Stahování modů', 'Instalace modů'))
    $sum = Invoke-T4CInstall -GameDir $Script:Target -Optional $add -Remove $rem -Mode optional
    return (Show-Done $sum 0 'Volitelné mody upraveny')
}

function Select-Target {
    $c = @(Get-TargetCandidates)
    $labels = [string[]](@($c | ForEach-Object { Get-TargetLabel $_ }) + 'Vybrat jinou složku…')
    $i = [T4CUI]::Menu('Kam instalovat?', [string[]]@('Nalezené instalace Minecraftu:'), $labels, 0)
    if ($i -lt 0) { return }
    if ($i -lt $c.Count) { $Script:Target = $c[$i]; Write-Log "Cílová složka: $($Script:Target)"; return }
    $owner = New-Object Windows.Forms.Form -Property @{ TopMost = $true; ShowInTaskbar = $false }
    $dlg = New-Object Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Vyber složku .minecraft (nebo složku minecraft v instanci Prismu)'
    $dlg.SelectedPath = $Script:Target
    try { if ($dlg.ShowDialog($owner) -eq [Windows.Forms.DialogResult]::OK) { $Script:Target = $dlg.SelectedPath; Write-Log "Cílová složka: $($Script:Target)" } }
    finally { $dlg.Dispose(); $owner.Dispose() }
}

$ExitCode = 0
try {
    [T4CUI]::SetSubtitle("VÁNOČNÍ INSTALÁTOR  ·  Minecraft $($Cfg.McVersion)  ·  Forge $($Cfg.ForgeVersion)")
    [T4CUI]::SetFooter("$($Cfg.ServerIp)  ·  mapa $($Cfg.MapUrl)  ·  voice chat V (UDP $($Cfg.VoicePort))")
    if ($env:T4C_KEYS) { [T4CUI]::SetScript($env:T4C_KEYS, 700) }
    [T4CUI]::Start()
    $UI = $true
    Write-Log "Start instalátoru ve složce: $Here"
    $Script:Java = Find-Java
    if ($Script:Java) { Write-Log "Java $($Script:Java.Major): $($Script:Java.Path)" 'OK' } else { Write-Log 'Java 17+ nenalezena (stáhne se, až bude potřeba)' 'WARN' }
    $Script:Target = if ($env:T4C_TARGET) { $env:T4C_TARGET } else { @(Get-TargetCandidates)[0] }
    [T4CUI]::WaitIntro()
    :main while ($true) {
        $ti = Get-TargetInfo $Script:Target
        $javaLine = if ($Script:Java) { "Java $($Script:Java.Major) nalezena" } else { 'Java 17 nenalezena – stáhnu ji, bude-li potřeba' }
        # Úprava volitelných modů jen tam, kde už T4C MC je (aspoň jeden základní mod ve složce mods).
        $installed = @(Get-ModList | Where-Object { $_.Group -eq 'B' -and (Test-Path -LiteralPath (Join-Path $Script:Target ('mods\' + $_.File))) }).Count -gt 0
        $items = @('Instalovat T4C MC'); if ($installed) { $items += 'Přidat / odebrat volitelné mody' }; $items += 'Změnit cílovou složku', 'Otevřít složku hry', 'Konec'
        $c = [T4CUI]::Menu('T4C MC – co chceš udělat?', [string[]]@("Cíl: $(Get-TargetLabel $Script:Target)", $ti.Label, $javaLine),
            [string[]]$items, 0)
        $r = $null
        switch ($(if ($c -ge 0) { $items[$c] })) {
            'Instalovat T4C MC' { $r = Invoke-Guarded { Start-FullInstall } }
            'Přidat / odebrat volitelné mody' { $r = Invoke-Guarded { Start-OptionalChange } }
            'Změnit cílovou složku' { Invoke-Guarded { Select-Target } | Out-Null }
            'Otevřít složku hry' { if (Test-Path -LiteralPath $Script:Target) { Start-Process explorer.exe -ArgumentList "`"$($Script:Target)`"" } }
            default { $r = 'exit' }
        }
        if ($r -eq 'exit') { break main }
    }
    Write-Log 'Instalátor ukončen'
} catch {
    $ExitCode = 1
    Write-Log ('Neočekávaná chyba: ' + $_.Exception.Message + "`r`n" + $_.ScriptStackTrace) 'ERROR'
    if ($UI) { try { if ([T4CUI]::ShowError((Get-FriendlyError $_))) { Start-Process notepad.exe -ArgumentList "`"$LogPath`"" } } catch {} }
} finally {
    if ($UI) { [T4CUI]::Stop(); $UI = $false }
}
exit $ExitCode
