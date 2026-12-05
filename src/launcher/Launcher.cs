// Addon Mockery Forever launcher: Addon Mockery Forever.exe. Lists the addons in AddonMockeryForever\Addons, lets you tick the ones
// to load, starts the fake game (node addonmock.js <addons> --live) and opens its page in your
// browser. Closing the window stops the fake game. "Add an addon..." links an addon folder into
// Addons (a junction; the original stays where it is). Built by build.ps1 with Windows' own C#
// compiler (no downloads).
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Windows.Forms;

// A Windows job object that kills everything in it when the launcher goes away, even if the
// launcher crashes or is killed: the fake game never keeps its port after Addon Mockery Forever.exe is gone.
static class KillOnClose {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr a, string name);
    [DllImport("kernel32.dll")] static extern bool SetInformationJobObject(IntPtr job, int infoClass, IntPtr info, uint length);
    [DllImport("kernel32.dll")] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [StructLayout(LayoutKind.Sequential)] struct BasicLimits { public long PerProcessUserTimeLimit, PerJobUserTimeLimit; public uint LimitFlags; public UIntPtr MinimumWorkingSetSize, MaximumWorkingSetSize; public uint ActiveProcessLimit; public UIntPtr Affinity; public uint PriorityClass, SchedulingClass; }
    [StructLayout(LayoutKind.Sequential)] struct IoCounters { public ulong a, b, c, d, e, f; }
    [StructLayout(LayoutKind.Sequential)] struct ExtendedLimits { public BasicLimits Basic; public IoCounters Io; public UIntPtr ProcessMemoryLimit, JobMemoryLimit, PeakProcessMemoryUsed, PeakJobMemoryUsed; }
    static IntPtr job = IntPtr.Zero;
    public static void Add(Process p) {
        try {
            if (job == IntPtr.Zero) {
                job = CreateJobObject(IntPtr.Zero, null);
                var info = new ExtendedLimits();
                info.Basic.LimitFlags = 0x2000; // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
                int size = Marshal.SizeOf(typeof(ExtendedLimits));
                IntPtr ptr = Marshal.AllocHGlobal(size);
                Marshal.StructureToPtr(info, ptr, false);
                SetInformationJobObject(job, 9, ptr, (uint)size); // JobObjectExtendedLimitInformation
                Marshal.FreeHGlobal(ptr);
            }
            AssignProcessToJobObject(job, p.Handle);
        } catch { }
    }
}

static class Program {
    [STAThread]
    static void Main() {
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new LauncherForm());
    }
}

class LauncherForm : Form {
    readonly string root = AppDomain.CurrentDomain.BaseDirectory;
    string AddonsDir { get { return Path.Combine(root, "Addons"); } }
    string LastFile { get { return Path.Combine(root, "launcher-last.txt"); } }
    const int Port = 8766;
    // The address the game says it's on (the next free port if 8766 was taken).
    string Url = "http://127.0.0.1:" + Port + "/";

    readonly CheckedListBox list = new CheckedListBox();
    readonly Button startButton = new Button(), openButton = new Button(), addButton = new Button(), folderButton = new Button(), refreshButton = new Button();
    readonly TextBox log = new TextBox();
    readonly Label status = new Label();
    Process game;

    static readonly Color Bg = Color.FromArgb(20, 21, 26), Panel = Color.FromArgb(30, 31, 38), Gold = Color.FromArgb(255, 209, 0), Ink = Color.FromArgb(233, 228, 216);

    public LauncherForm() {
        Text = "Addon Mockery Forever";
        ClientSize = new Size(560, 520);
        MinimumSize = new Size(480, 420);
        BackColor = Bg; ForeColor = Ink;
        Font = new Font("Georgia", 10f);
        StartPosition = FormStartPosition.CenterScreen;
        try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

        var title = new Label { Text = "Addon Mockery Forever", Font = new Font("Georgia", 18f, FontStyle.Bold), ForeColor = Gold, AutoSize = true, Location = new Point(16, 12) };
        var sub = new Label { Text = "The fake WoW Forever game. Tick the addons to load, then Start.", AutoSize = true, ForeColor = Color.FromArgb(154, 148, 138), Location = new Point(18, 48) };

        list.Location = new Point(16, 76); list.Size = new Size(528, 200);
        list.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
        list.BackColor = Panel; list.ForeColor = Ink; list.BorderStyle = BorderStyle.FixedSingle; list.CheckOnClick = true;
        list.DoubleClick += (s, e) => { if (list.SelectedIndex >= 0) { for (int i = 0; i < list.Items.Count; i++) list.SetItemChecked(i, i == list.SelectedIndex); Start(); } };

        Style(startButton, "Start", 16, 286, 120); startButton.Click += (s, e) => { if (game == null) Start(); else Stop(); };
        Style(openButton, "Open page", 144, 286, 110); openButton.Click += (s, e) => OpenPage(); openButton.Enabled = false;
        Style(addButton, "Add an addon...", 262, 286, 140); addButton.Click += (s, e) => AddAddon();
        Style(folderButton, "Addons folder", 410, 286, 134); folderButton.Click += (s, e) => { Directory.CreateDirectory(AddonsDir); Process.Start("explorer.exe", AddonsDir); };
        folderButton.Anchor = AnchorStyles.Top | AnchorStyles.Right;
        Style(refreshButton, "Refresh list", 16, 322, 120); refreshButton.Click += (s, e) => LoadList();

        status.Location = new Point(144, 328); status.AutoSize = true; status.ForeColor = Color.FromArgb(154, 148, 138);
        status.Text = "Not running.";

        log.Location = new Point(16, 360); log.Size = new Size(528, 144);
        log.Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
        log.Multiline = true; log.ReadOnly = true; log.ScrollBars = ScrollBars.Vertical;
        log.BackColor = Color.FromArgb(8, 9, 11); log.ForeColor = Color.FromArgb(216, 210, 196); log.Font = new Font("Consolas", 9f); log.BorderStyle = BorderStyle.FixedSingle;

        // Free and open source: a link for anyone who wants to chip in.
        var donate = new LinkLabel { Text = "\u2665 Support Addon Mockery", AutoSize = true, Location = new Point(368, 8), LinkColor = Gold, ActiveLinkColor = Color.White, VisitedLinkColor = Gold, Font = new Font("Georgia", 10f, FontStyle.Bold) };
        donate.Anchor = AnchorStyles.Top | AnchorStyles.Right;
        donate.LinkClicked += (s, e) => { try { Process.Start(new ProcessStartInfo("https://donorbox.org/generalwrex") { UseShellExecute = true }); } catch { } };
        new ToolTip().SetToolTip(donate, "Addon Mockery Forever is free. If it saves you time, you can support it here.");
        // Help and chat: the Mortarworks Discord.
        var discord = new LinkLabel { Text = "Discord: help and chat", AutoSize = true, Location = new Point(370, 30), LinkColor = Gold, ActiveLinkColor = Color.White, VisitedLinkColor = Gold, Font = new Font("Georgia", 9f) };
        discord.Anchor = AnchorStyles.Top | AnchorStyles.Right;
        discord.LinkClicked += (s, e) => { try { Process.Start(new ProcessStartInfo("https://discord.gg/FcyJtQF74K") { UseShellExecute = true }); } catch { } };
        new ToolTip().SetToolTip(discord, "The Mortarworks Discord: Addon Mockery Forever has its own #help and #bugs.");
        Controls.AddRange(new Control[] { title, sub, list, startButton, openButton, addButton, folderButton, refreshButton, status, log, donate, discord });
        LoadList();
        FormClosing += (s, e) => Stop();
    }

    void Style(Button b, string text, int x, int y, int w) {
        b.Text = text; b.Location = new Point(x, y); b.Size = new Size(w, 30);
        b.FlatStyle = FlatStyle.Flat; b.BackColor = Color.FromArgb(58, 40, 20); b.ForeColor = Gold;
        b.FlatAppearance.BorderColor = Color.FromArgb(140, 106, 50);
    }

    class Entry {
        public string Name, Title, Version;
        public override string ToString() { return Title == Name ? Name + "  " + Version : Title + "  " + Version + "  (" + Name + ")"; }
    }

    void LoadList() {
        var last = File.Exists(LastFile) ? File.ReadAllLines(LastFile).Where(l => l.Trim() != "").ToList() : new List<string>();
        list.Items.Clear();
        if (!Directory.Exists(AddonsDir)) Directory.CreateDirectory(AddonsDir);
        foreach (var dir in Directory.GetDirectories(AddonsDir).OrderBy(d => Path.GetFileName(d))) {
            string toc = null;
            try { toc = Directory.GetFiles(dir, "*.toc").FirstOrDefault(); } catch { }
            if (toc == null) continue;
            string text = File.ReadAllText(toc);
            Func<string, string> meta = k => { var m = Regex.Match(text, "^## " + k + @":\s*(.+)$", RegexOptions.Multiline); return m.Success ? m.Groups[1].Value.Trim() : ""; };
            var name = Path.GetFileName(dir);
            var e = new Entry { Name = name, Title = Regex.Replace(meta("Title"), @"\|c[0-9a-fA-F]{8}|\|r", ""), Version = meta("Version") };
            if (e.Title == "") e.Title = name;
            int i = list.Items.Add(e);
            if (last.Contains(name)) list.SetItemChecked(i, true);
        }
        if (list.Items.Count == 0) Log("No addons in " + AddonsDir + " yet. Use \"Add an addon...\".");
    }

    string FindNode() {
        foreach (var p in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(';')) {
            try { var n = Path.Combine(p.Trim(), "node.exe"); if (File.Exists(n)) return n; } catch { }
        }
        var pf = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "nodejs", "node.exe");
        return File.Exists(pf) ? pf : null;
    }

    void Start(bool openPage = true) {
        var picked = list.CheckedItems.Cast<Entry>().Select(e => e.Name).ToList();
        if (picked.Count == 0) { MessageBox.Show(this, "Tick at least one addon first.", "Addon Mockery Forever"); return; }
        var node = FindNode();
        if (node == null) { MessageBox.Show(this, "Node.js wasn't found. Install it from nodejs.org, then try again.", "Addon Mockery Forever"); return; }
        File.WriteAllLines(LastFile, picked);
        // --parent: the game also stops by itself if this window is gone.
        var args = "\"" + Path.Combine(root, "src", "addonmock.js") + "\" " + string.Join(" ", picked.Select(n => "\"" + n + "\"")) + " --live " + Port + (openPage ? " --open" : "") + " --parent " + Process.GetCurrentProcess().Id;
        var info = new ProcessStartInfo(node, args) { WorkingDirectory = root, UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
        try {
            game = Process.Start(info);
        } catch (Exception ex) { Log("Couldn't start: " + ex.Message); return; }
        KillOnClose.Add(game);
        game.EnableRaisingEvents = true;
        game.OutputDataReceived += (s, e) => {
            if (e.Data == null) return;
            Log(e.Data);
            var m = Regex.Match(e.Data, @"is running: (http://\S+)");
            if (m.Success) { Url = m.Groups[1].Value; BeginInvoke((Action)(() => status.Text = "Running at " + Url)); }
        };
        game.ErrorDataReceived += (s, e) => { if (e.Data != null) Log(e.Data); };
        var started = game;
        game.Exited += (s, e) => BeginInvoke((Action)(() => {
            if (game != started) return; // stopped by hand already
            game = null; SetRunning(false);
            // 75 = the page's "Restart Addon Mockery Forever": start it again, without another browser tab
            if (started.ExitCode == 75) { Log("Restarting..."); Start(false); }
            else Log("The fake game stopped.");
        }));
        game.BeginOutputReadLine(); game.BeginErrorReadLine();
        Log("Starting " + string.Join(", ", picked) + "...");
        SetRunning(true);
    }

    // Stop the fake game and wait until it's really gone, so its port is free again.
    void Stop() {
        if (game == null) return;
        var g = game;
        game = null;
        try { if (!g.HasExited) { g.Kill(); g.WaitForExit(3000); } } catch { }
        SetRunning(false);
        Log("Stopped; the port is free.");
    }

    void SetRunning(bool on) {
        startButton.Text = on ? "Stop" : "Start";
        openButton.Enabled = on;
        list.Enabled = !on;
        status.Text = on ? "Starting..." : "Not running.";
        if (!on) Url = "http://127.0.0.1:" + Port + "/";
    }

    void OpenPage() { try { Process.Start(Url); } catch (Exception ex) { Log(ex.Message); } }

    // WoW Forever's Interface\AddOns on this PC: where the registry says WoW is, then where the
    // addons already linked here really live, then the usual install folders. Null if none.
    string FindForeverAddOns() {
        var roots = new List<string>();
        foreach (var key in new[] { @"SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft", @"SOFTWARE\Blizzard Entertainment\World of Warcraft" }) {
            try {
                using (var k = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(key)) {
                    var p = k == null ? null : k.GetValue("InstallPath") as string;
                    if (!string.IsNullOrEmpty(p)) roots.Add(Path.GetDirectoryName(p.TrimEnd('\\', '/')));
                }
            } catch { }
        }
        try {
            foreach (var dir in Directory.GetDirectories(AddonsDir)) {
                var real = new DirectoryInfo(dir);
                // a junction's target: ...\_forever_\Interface\AddOns\<addon>
                var target = real.Attributes.HasFlag(FileAttributes.ReparsePoint) ? JunctionTarget(dir) : null;
                if (target != null) { var m = Regex.Match(target, @"^(.*?)\\_[a-z]+_\\Interface\\AddOns\\", RegexOptions.IgnoreCase); if (m.Success) roots.Add(m.Groups[1].Value); }
            }
        } catch { }
        foreach (var drive in DriveInfo.GetDrives().Where(d => d.DriveType == DriveType.Fixed)) {
            roots.Add(Path.Combine(drive.Name, "Program Files (x86)", "World of Warcraft"));
            roots.Add(Path.Combine(drive.Name, "Program Files", "World of Warcraft"));
            roots.Add(Path.Combine(drive.Name, "World of Warcraft"));
            roots.Add(Path.Combine(drive.Name, "Games", "World of Warcraft"));
        }
        foreach (var root in roots) {
            var addons = Path.Combine(root, "_forever_", "Interface", "AddOns");
            if (Directory.Exists(addons)) return addons;
        }
        return null;
    }

    // Where a junction points (cmd's dir shows it as "<JUNCTION> name [target]").
    static string JunctionTarget(string dir) {
        try {
            var info = new ProcessStartInfo("cmd.exe", "/c dir /al \"" + Path.GetDirectoryName(dir) + "\"") { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true };
            using (var p = Process.Start(info)) {
                var text = p.StandardOutput.ReadToEnd();
                var m = Regex.Match(text, Regex.Escape(Path.GetFileName(dir)) + @" \[(.+?)\]");
                return m.Success ? m.Groups[1].Value : null;
            }
        } catch { return null; }
    }

    void AddAddon() {
        using (var pick = new FolderBrowserDialog { Description = "Pick an addon folder (the one with the .toc). It gets linked into AddonMockeryForever\\Addons; the folder itself stays where it is." }) {
            var guess = FindForeverAddOns();
            if (guess != null) pick.SelectedPath = guess;
            if (pick.ShowDialog(this) != DialogResult.OK) return;
            var src = pick.SelectedPath;
            if (!Directory.GetFiles(src, "*.toc").Any()) { MessageBox.Show(this, "That folder has no .toc, so it isn't an addon.", "Addon Mockery Forever"); return; }
            var dest = Path.Combine(AddonsDir, Path.GetFileName(src));
            if (Directory.Exists(dest)) { MessageBox.Show(this, Path.GetFileName(src) + " is already in the list.", "Addon Mockery Forever"); return; }
            // A directory junction, like mklink /J: the addon is used where it is, never moved.
            var mk = new ProcessStartInfo("cmd.exe", "/c mklink /J \"" + dest + "\" \"" + src + "\"") { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
            using (var p = Process.Start(mk)) {
                Log(p.StandardOutput.ReadToEnd().Trim() + p.StandardError.ReadToEnd().Trim());
                p.WaitForExit();
            }
            LoadList();
        }
    }

    void Log(string line) {
        if (InvokeRequired) { BeginInvoke((Action)(() => Log(line))); return; }
        log.AppendText(line + Environment.NewLine);
    }
}
