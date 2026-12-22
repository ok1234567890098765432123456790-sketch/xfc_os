#!/usr/bin/env bash
set -euo pipefail

systemctl enable NetworkManager.service
echo "LANG=en_US.UTF-8" > /etc/locale.conf

cat > /etc/os-release <<'EOF'
NAME="xfc os"
PRETTY_NAME="xfc os 1.0 (openSUSE Tumbleweed)"
ID="xfc-os"
ID_LIKE="opensuse-tumbleweed suse"
VERSION="1.0"
VERSION_ID="1.0"
ANSI_COLOR="0;36"
EOF

mkdir -p /usr/local/bin \
         /usr/share/wallpapers/xfc-os \
         /etc/sudoers.d \
         /etc/polkit-1/rules.d \
         /etc/skel \
         /home/live \
         /etc/systemd/system/getty@tty1.service.d

echo "%wheel ALL=(ALL:ALL) NOPASSWD: ALL" > /etc/sudoers.d/10-wheel

cat > /etc/polkit-1/rules.d/49-xfc-wheel.rules <<'EOF'
polkit.addRule(function(action, subject) {
  if (subject.isInGroup("wheel")) {
    return polkit.Result.YES;
  }
});
EOF

cat > /usr/local/bin/xfc-shell <<'EOF'
#!/usr/bin/env python3
import calendar
import datetime
import os
import subprocess
import gi

gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GLib, Gtk

WALL_LOCK = "/usr/share/wallpapers/xfc-os/lock.jpg"
WALL_DESK = "/usr/share/wallpapers/xfc-os/desktop.jpg"
THEME_FILE = os.path.expanduser("~/.config/xfc-os/theme")

CSS_LIGHT = b"""
window.app { background: #f4f6f9; color: #16202a; }
window.bar { background: rgba(242, 245, 250, 0.84); color: #16202a; font-size: 13px; }
window.dock { background: rgba(245, 248, 252, 0.78); border-radius: 18px; }
window.widget { background: rgba(248, 250, 253, 0.90); color: #16202a; border-radius: 16px; }
window.widget-accent { background: rgba(36, 74, 122, 0.88); color: #ffffff; border-radius: 16px; }
window.lock { background: linear-gradient(160deg, #1b1536, #102a5c 55%, #0c4d7a); color: #ffffff; }
button.flat { background: transparent; color: #16202a; border: none; box-shadow: none; padding: 4px 10px; }
button.dock-btn { background: rgba(255, 255, 255, 0.94); color: #16202a; border-radius: 12px; padding: 8px 12px; font-weight: 600; }
.lock-date { font-size: 20px; font-weight: 600; }
.lock-time { font-size: 72px; font-weight: 700; }
"""

CSS_DARK = b"""
window.app { background: #181c22; color: #e9eef5; }
window.bar { background: rgba(20, 26, 36, 0.86); color: #f5f7fa; font-size: 13px; }
window.dock { background: rgba(30, 36, 46, 0.80); border-radius: 18px; }
window.widget { background: rgba(30, 36, 46, 0.90); color: #e9eef5; border-radius: 16px; }
window.widget-accent { background: rgba(22, 46, 78, 0.92); color: #f5f7fa; border-radius: 16px; }
window.lock { background: linear-gradient(160deg, #0d0f1d, #0b1b38 55%, #082e4a); color: #ffffff; }
button.flat { background: transparent; color: #f5f7fa; border: none; box-shadow: none; padding: 4px 10px; }
button.dock-btn { background: rgba(48, 56, 68, 0.95); color: #f5f7fa; border-radius: 12px; padding: 8px 12px; font-weight: 600; }
.lock-date { font-size: 20px; font-weight: 600; }
.lock-time { font-size: 72px; font-weight: 700; }
"""

provider = Gtk.CssProvider()

def load_theme():
    try:
        with open(THEME_FILE, "r", encoding="utf-8") as f:
            val = f.read().strip()
            if val in ("light", "dark"):
                return val
    except OSError:
        pass
    return "light"

def apply_theme(mode):
    os.makedirs(os.path.dirname(THEME_FILE), exist_ok=True)
    with open(THEME_FILE, "w", encoding="utf-8") as f:
        f.write(mode)
    provider.load_from_data(CSS_DARK if mode == "dark" else CSS_LIGHT)
    settings = Gtk.Settings.get_default()
    if settings:
        settings.set_property("gtk-application-prefer-dark-theme", mode == "dark")

def set_wall(path):
    if os.path.exists(path):
        subprocess.Popen(["feh", "--bg-fill", path])

def calc(expr):
    if not expr or any(c not in "0123456789+-*/(). " for c in expr):
        return "Error"
    try:
        return str(eval(expr, {"__builtins__": {}}, {}))
    except Exception:
        return "Error"

def open_app(name):
    if name == "Install":
        subprocess.Popen(["sudo", "-E", "calamares"])
        return
    win = Gtk.Window(title=name)
    win.get_style_context().add_class("app")
    win.set_default_size(520, 340)
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, border_width=14)
    win.add(box)
    if name == "Finder":
        home = os.path.expanduser("~")
        store = Gtk.ListStore(str)
        for item in sorted(os.listdir(home)):
            store.append([item])
        view = Gtk.TreeView(model=store)
        view.append_column(Gtk.TreeViewColumn(home, Gtk.CellRendererText(), text=0))
        box.pack_start(view, True, True, 0)
    elif name == "Notes":
        box.pack_start(Gtk.TextView(), True, True, 0)
    elif name == "Calculator":
        entry, out = Gtk.Entry(), Gtk.Label(label="0")
        entry.connect("activate", lambda e: out.set_text(calc(e.get_text())))
        box.pack_start(entry, False, False, 0)
        box.pack_start(out, False, False, 0)
    elif name == "Terminal":
        cmd, out = Gtk.Entry(placeholder_text="Enter command"), Gtk.TextView(editable=False)
        def run_cmd(e):
            res = subprocess.run(e.get_text(), shell=True, capture_output=True, text=True)
            out.get_buffer().set_text((res.stdout + res.stderr).strip())
        cmd.connect("activate", run_cmd)
        box.pack_start(cmd, False, False, 0)
        box.pack_start(out, True, True, 0)
    else:
        title = Gtk.Label(label="Appearance", xalign=0)
        status = Gtk.Label(label=f"Current theme: {load_theme().title()} Mode", xalign=0)
        row = Gtk.Box(spacing=10)
        btn_light = Gtk.Button(label="Light Mode")
        btn_dark = Gtk.Button(label="Dark Mode")

        def choose(mode):
            apply_theme(mode)
            status.set_text(f"Current theme: {mode.title()} Mode")

        btn_light.connect("clicked", lambda _: choose("light"))
        btn_dark.connect("clicked", lambda _: choose("dark"))
        row.pack_start(btn_light, False, False, 0)
        row.pack_start(btn_dark, False, False, 0)
        box.pack_start(title, False, False, 0)
        box.pack_start(row, False, False, 0)
        box.pack_start(status, False, False, 0)
        box.pack_end(Gtk.Label(label="xfc os 1.0 — openSUSE Tumbleweed", xalign=0), False, False, 0)
    win.show_all()

def start_desktop():
    set_wall(WALL_DESK)
    scr = Gdk.Screen.get_default()
    w, h = scr.get_width(), scr.get_height()

    bar = Gtk.Window(decorated=False)
    bar.get_style_context().add_class("bar")
    bar.set_default_size(w, 28)
    bar.move(0, 0)
    bbox = Gtk.Box(spacing=6)
    for label in ("Finder", "File", "Edit", "View", "Go", "Window", "Help"):
        b = Gtk.Button(label=label)
        b.get_style_context().add_class("flat")
        if label == "Finder":
            b.connect("clicked", lambda _: open_app("Finder"))
        bbox.pack_start(b, False, False, 0)
    clock = Gtk.Label()
    bbox.pack_end(clock, False, False, 10)
    bar.add(bbox)
    bar.show_all()

    now = datetime.datetime.now()
    for cls, x, text in (
        ("widget", 24, calendar.month(now.year, now.month)),
        ("widget-accent", 215, "Weather\n12°\nClear"),
    ):
        card = Gtk.Window(decorated=False)
        card.get_style_context().add_class(cls)
        card.move(x, 48)
        lbl = Gtk.Label(label=text, margin_top=12, margin_bottom=12, margin_start=14, margin_end=14)
        card.add(lbl)
        card.show_all()

    dock = Gtk.Window(decorated=False)
    dock.get_style_context().add_class("dock")
    dbox = Gtk.Box(spacing=8, border_width=8)
    for app in ("Finder", "Notes", "Calculator", "Terminal", "Install", "Settings"):
        b = Gtk.Button(label=app)
        b.get_style_context().add_class("dock-btn")
        b.connect("clicked", lambda _, a=app: open_app(a))
        dbox.pack_start(b, False, False, 0)
    dock.add(dbox)
    dock.show_all()
    dw, dh = dock.get_size()
    dock.move((w - dw) // 2, h - dh - 14)

    tick = lambda: (clock.set_text(datetime.datetime.now().strftime("%a %b %-d  %H:%M")), True)[1]
    tick()
    GLib.timeout_add_seconds(15, tick)

def show_lock():
    set_wall(WALL_LOCK)
    scr = Gdk.Screen.get_default()
    lock = Gtk.Window(decorated=False)
    lock.get_style_context().add_class("lock")
    lock.set_default_size(scr.get_width(), scr.get_height())
    lock.move(0, 0)
    root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8, border_width=48)
    now = datetime.datetime.now()
    for text, cls in ((now.strftime("%A, %B %-d"), "lock-date"), (now.strftime("%H:%M"), "lock-time")):
        lbl = Gtk.Label(label=text)
        lbl.get_style_context().add_class(cls)
        root.pack_start(lbl, False, False, 0)
    pw = Gtk.Entry(visibility=False, placeholder_text="live — Enter Password", halign=Gtk.Align.CENTER)
    pw.connect("activate", lambda e: e.get_text() in ("live", "") and (lock.destroy(), start_desktop()))
    root.pack_end(pw, False, False, 12)
    root.pack_end(Gtk.Label(label="live"), False, False, 0)
    lock.add(root)
    lock.show_all()

Gtk.StyleContext.add_provider_for_screen(
    Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
)
apply_theme(load_theme())
show_lock()
Gtk.main()
EOF

cat > /etc/skel/.xinitrc <<'EOF'
#!/usr/bin/env bash
openbox &
exec /usr/local/bin/xfc-shell
EOF

cat >> /etc/skel/.bash_profile <<'EOF'
if [[ -z "${DISPLAY:-}" && "$(tty || true)" == "/dev/tty1" ]]; then
  exec startx
fi
EOF

cat > /etc/systemd/system/getty@tty1.service.d/autologin.conf <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin live --noclear %I $TERM
EOF

chmod +x /usr/local/bin/xfc-shell /etc/skel/.xinitrc
cp -a /etc/skel/. /home/live/
chown -R live:wheel /home/live
