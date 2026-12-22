#!/usr/bin/env bash
set -euo pipefail

systemctl enable NetworkManager.service
echo "LANG=en_US.UTF-8" > /etc/locale.conf

printf 'NAME="xfc os"\nPRETTY_NAME="xfc os 1.0"\nID="xfc-os"\nID_LIKE="opensuse-tumbleweed suse"\n' > /etc/os-release

mkdir -p /usr/local/bin /usr/share/wallpapers/xfc-os /etc/sudoers.d /etc/polkit-1/rules.d /etc/skel /home/live /etc/systemd/system/getty@tty1.service.d
echo "%wheel ALL=(ALL:ALL) NOPASSWD: ALL" > /etc/sudoers.d/10-wheel
echo 'polkit.addRule(function(a,s){if(s.isInGroup("wheel"))return polkit.Result.YES;});' > /etc/polkit-1/rules.d/49-xfc-wheel.rules

cat > /usr/local/bin/xfc-shell <<'EOF'
#!/usr/bin/env python3
import calendar, datetime, os, subprocess, gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GLib, Gtk

TF = os.path.expanduser("~/.config/xfc-os/theme")
BASE = b"""
button.flat { background:transparent; border:none; box-shadow:none; padding:4px 10px; transition:180ms ease; }
button.dock-btn { border-radius:12px; padding:8px 12px; font-weight:600; transition:180ms ease; }
button.dock-btn:hover { margin-top:-4px; margin-bottom:4px; }
.ld { font-size:20px; font-weight:600; } .lt { font-size:72px; font-weight:700; }
"""
LIGHT = BASE + b"""
window.app { background:#f4f6f9; color:#16202a; }
window.bar { background:rgba(242,245,250,.85); color:#16202a; }
window.dock { background:rgba(245,248,252,.8); border-radius:18px; }
window.w { background:rgba(248,250,253,.9); color:#16202a; border-radius:16px; }
window.wa { background:rgba(36,74,122,.88); color:#fff; border-radius:16px; }
window.lock { background:linear-gradient(160deg,#1b1536,#102a5c 55%,#0c4d7a); color:#fff; }
button.flat { color:#16202a; } button.dock-btn { background:#fff; color:#16202a; }
"""
DARK = BASE + b"""
window.app { background:#181c22; color:#e9eef5; }
window.bar { background:rgba(20,26,36,.86); color:#f5f7fa; }
window.dock { background:rgba(30,36,46,.82); border-radius:18px; }
window.w { background:rgba(30,36,46,.9); color:#e9eef5; border-radius:16px; }
window.wa { background:rgba(22,46,78,.92); color:#f5f7fa; border-radius:16px; }
window.lock { background:linear-gradient(160deg,#0d0f1d,#0b1b38 55%,#082e4a); color:#fff; }
button.flat { color:#f5f7fa; } button.dock-btn { background:#303844; color:#f5f7fa; }
"""

prov = Gtk.CssProvider()
get_theme = lambda: open(TF).read().strip() if os.path.exists(TF) else "light"
def set_theme(m):
    os.makedirs(os.path.dirname(TF), exist_ok=True)
    open(TF, "w").write(m)
    prov.load_from_data(DARK if m == "dark" else LIGHT)
    Gtk.Settings.get_default().set_property("gtk-application-prefer-dark-theme", m == "dark")

def anim(win, a, b, ms=180, done=None, y0=None, y1=None, x=0):
    n, s = max(1, ms // 16), {"i": 0}
    win.set_opacity(a)
    def step():
        s["i"] += 1
        t = min(1.0, s["i"] / n)
        e = 1 - (1 - t) ** 3
        win.set_opacity(a + (b - a) * e)
        if y0 is not None: win.move(x, round(y0 + (y1 - y0) * e))
        return (t < 1) or (done and done() and False)
    GLib.timeout_add(16, step)

def pin(win, hint, focus=False):
    win.set_decorated(False); win.set_type_hint(hint)
    win.set_skip_taskbar_hint(True); win.set_skip_pager_hint(True)
    win.set_accept_focus(focus); win.stick()
    win.connect("delete-event", lambda *_: True)

def open_app(name):
    if name == "Install": return subprocess.Popen(["sudo", "-E", "calamares"])
    win = Gtk.Window(title=name); win.set_default_size(500, 320)
    win.get_style_context().add_class("app")
    win.connect("delete-event", lambda *_: (anim(win, win.get_opacity(), 0, 140, win.destroy), True)[1])
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8, border_width=12)
    win.add(box)
    if name == "Finder":
        st = Gtk.ListStore(str)
        [st.append([x]) for x in sorted(os.listdir(os.path.expanduser("~")))]
        tv = Gtk.TreeView(model=st)
        tv.append_column(Gtk.TreeViewColumn("Home", Gtk.CellRendererText(), text=0))
        box.pack_start(tv, True, True, 0)
    elif name == "Notes":
        box.pack_start(Gtk.TextView(), True, True, 0)
    elif name == "Calculator":
        en, out = Gtk.Entry(), Gtk.Label(label="0")
        en.connect("activate", lambda e: out.set_text(str(eval(e.get_text(), {"__builtins__": {}}, {})) if set(e.get_text()) <= set("0123456789+-*/(). ") and e.get_text() else "Error"))
        box.pack_start(en, False, False, 0); box.pack_start(out, False, False, 0)
    elif name == "Terminal":
        en, tv = Gtk.Entry(placeholder_text="Command"), Gtk.TextView(editable=False)
        en.connect("activate", lambda e: tv.get_buffer().set_text((lambda r: r.stdout + r.stderr)(subprocess.run(e.get_text(), shell=True, capture_output=True, text=True))))
        box.pack_start(en, False, False, 0); box.pack_start(tv, True, True, 0)
    else:
        for label, m in (("Light Mode", "light"), ("Dark Mode", "dark")):
            b = Gtk.Button(label=label); b.connect("clicked", lambda _, mode=m: set_theme(mode))
            box.pack_start(b, False, False, 0)
    win.show_all(); anim(win, 0, 1)

def desktop():
    desk = "/usr/share/wallpapers/xfc-os/desktop.jpg"
    os.path.exists(desk) and subprocess.Popen(["feh", "--bg-fill", desk])
    scr = Gdk.Screen.get_default(); w, h = scr.get_width(), scr.get_height()
    bar = Gtk.Window(); pin(bar, Gdk.WindowTypeHint.DOCK); bar.get_style_context().add_class("bar")
    bar.set_default_size(w, 28); bar.move(0, 0)
    bb = Gtk.Box(spacing=6)
    for t in ("Finder", "File", "Edit", "View", "Go", "Window", "Help"):
        b = Gtk.Button(label=t); b.get_style_context().add_class("flat")
        t == "Finder" and b.connect("clicked", lambda _: open_app("Finder"))
        bb.pack_start(b, False, False, 0)
    clk = Gtk.Label(); bb.pack_end(clk, False, False, 10)
    bar.add(bb); bar.show_all(); anim(bar, 0, 1)
    now = datetime.datetime.now()
    for cls, x, txt in (("w", 24, calendar.month(now.year, now.month)), ("wa", 215, "Weather\n12°\nClear")):
        c = Gtk.Window(); pin(c, Gdk.WindowTypeHint.DESKTOP); c.get_style_context().add_class(cls); c.move(x, 48)
        c.add(Gtk.Label(label=txt, margin_top=12, margin_bottom=12, margin_start=14, margin_end=14))
        c.show_all(); anim(c, 0, 1, 240)
    dock = Gtk.Window(); pin(dock, Gdk.WindowTypeHint.DOCK); dock.get_style_context().add_class("dock")
    db = Gtk.Box(spacing=8, border_width=8)
    for a in ("Finder", "Notes", "Calculator", "Terminal", "Install", "Settings"):
        b = Gtk.Button(label=a); b.get_style_context().add_class("dock-btn")
        b.connect("clicked", lambda _, app=a: open_app(app)); db.pack_start(b, False, False, 0)
    dock.add(db); dock.show_all()
    dw, dh = dock.get_size(); x = (w - dw) // 2
    anim(dock, 0, 1, 240, y0=h + 10, y1=h - dh - 14, x=x)
    tick = lambda: (clk.set_text(datetime.datetime.now().strftime("%a %b %-d  %H:%M")), True)[1]
    tick(); GLib.timeout_add_seconds(15, tick)

Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), prov, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
set_theme(get_theme())
lock_wall = "/usr/share/wallpapers/xfc-os/lock.jpg"
os.path.exists(lock_wall) and subprocess.Popen(["feh", "--bg-fill", lock_wall])
scr = Gdk.Screen.get_default()
lock = Gtk.Window(); pin(lock, Gdk.WindowTypeHint.SPLASHSCREEN, True); lock.get_style_context().add_class("lock")
lock.set_default_size(scr.get_width(), scr.get_height()); lock.move(0, 0)
root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8, border_width=48)
now = datetime.datetime.now()
for txt, cls in ((now.strftime("%A, %B %-d"), "ld"), (now.strftime("%H:%M"), "lt")):
    lb = Gtk.Label(label=txt); lb.get_style_context().add_class(cls); root.pack_start(lb, False, False, 0)
pw = Gtk.Entry(visibility=False, placeholder_text="live — Enter Password", halign=Gtk.Align.CENTER)
pw.connect("activate", lambda e: e.get_text() in ("live", "") and anim(lock, 1, 0, 200, lambda: (lock.destroy(), desktop())))
root.pack_end(pw, False, False, 12); root.pack_end(Gtk.Label(label="live"), False, False, 0)
lock.add(root); lock.show_all(); anim(lock, 0, 1, 240)
Gtk.main()
EOF

printf '#!/usr/bin/env bash\nopenbox &\nexec /usr/local/bin/xfc-shell >/tmp/xfc-shell.log 2>&1\n' > /etc/skel/.xinitrc
printf '\n[[ -z "${DISPLAY:-}" && "$(tty || true)" == "/dev/tty1" ]] && exec startx -- -keeptty >/tmp/startx.log 2>&1\n' | tee -a /etc/skel/.bash_profile /etc/skel/.profile >/dev/null
printf '[Service]\nExecStart=\nExecStart=-%s --autologin live --noclear %%I $TERM\n' "$(command -v agetty)" > /etc/systemd/system/getty@tty1.service.d/autologin.conf

fc-cache -f || true
chmod +x /usr/local/bin/xfc-shell /etc/skel/.xinitrc
cp -a /etc/skel/. /home/live/
chown -R live:wheel /home/live
