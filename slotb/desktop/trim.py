"""trim.py BASE ROOT : takes out of ROOT what the desktop never uses. Files that BASE (the small Alpine) has too are left alone.
First what is named below, then every library that no program or plugin left asks for. The list goes to ROOT/etc/desktop/trimmed;
on the Cube, "apk fix --reinstall PACKAGE" brings a package back whole."""
import fnmatch, os, re, subprocess, sys

base, root = sys.argv[1:]
DROP = """
usr/share/fonts/encodings/* usr/share/fonts/dejavu/*Condensed* usr/share/fonts/dejavu/*Oblique* usr/share/fonts/dejavu/*Italic*
usr/share/fonts/dejavu/*ExtraLight* usr/share/fonts/dejavu/*MathTeX*
usr/lib/spa-0.2/* usr/lib/pipewire-0.3/* usr/lib/pulseaudio/modules/* usr/lib/pulse-*/* usr/lib/wireplumber-0.5/* usr/share/pipewire/* usr/share/wireplumber/*
usr/share/mime/packages/* usr/lib/girepository-1.0/* usr/share/gir-1.0/* usr/share/iso-codes/* usr/share/xml/iso-codes/* usr/share/icu/* usr/lib/icu/*
usr/lib/gtk-3.0/*/printbackends/* usr/share/vala/* usr/share/bash-completion/* usr/share/zsh/* usr/share/fish/* usr/share/licenses/*
usr/bin/sndfile-* usr/bin/pw-* usr/bin/spa-* usr/bin/pa* usr/bin/pulseaudio usr/bin/esdcompat usr/bin/pipewire* usr/bin/wireplumber usr/bin/wp* usr/bin/roc-*
usr/bin/gtk3-* usr/bin/gtk-builder-tool usr/bin/gtk-query-settings usr/bin/cups* usr/bin/ipp* usr/bin/icu* usr/bin/gen* usr/bin/makeconv usr/bin/uconv usr/bin/derb
usr/bin/test-* usr/libexec/*/installed-tests/* usr/libexec/installed-tests/*
""".split()
WANTED = "labwc waybar foot pcmanfm netsurf-gtk3 mousepad wvkbd-mobintl swaybg grim wtype wlr-randr".split()

def files(top):
    for d, _, fs in os.walk(top):
        for f in fs: yield os.path.relpath(os.path.join(d, f), top)

def elf(p):
    if os.path.islink(p) or not os.path.isfile(p): return False
    with open(p, "rb") as f: return f.read(4) == b"\x7fELF"

def needs(p): # what it is linked to, and the names of libraries it may open by itself
    out = subprocess.run(["readelf", "-dW", p], capture_output=True, text=True).stdout
    s = set(re.findall(r"\(NEEDED\).*\[(.*)\]", out))
    with open(p, "rb") as f: s |= {m.decode() for m in re.findall(rb"lib[A-Za-z0-9_+.-]+\.so(?:\.[0-9]+)+", f.read())}
    return s

own = set(files(base)); gone = []; size = 0
def drop(f):
    global size
    p = os.path.join(root, f)
    if not os.path.islink(p): size += os.path.getsize(p)
    os.remove(p); gone.append(f)

for f in list(files(root)):
    if f not in own and any(fnmatch.fnmatch(f, d) for d in DROP): drop(f)
islib = lambda f: re.fullmatch(r"usr/lib/(?:pulseaudio/)?lib[^/]*\.so[^/]*", f) is not None
every = list(files(root)); libs = {}
for f in every:
    if islib(f): libs.setdefault(os.path.basename(f), f)
todo = [f for f in every if not (islib(f) and f not in own) and elf(os.path.join(root, f))]; seen = set(todo); keep = set()
while todo:
    f = todo.pop()
    for n in needs(os.path.join(root, f)):
        g = libs.get(n)
        while g and g not in keep: # and what a link points to
            keep.add(g); p = os.path.join(root, g)
            if os.path.islink(p): g = os.path.normpath(os.path.join(os.path.dirname(g), os.readlink(p))); continue
            if g not in seen: seen.add(g); todo.append(g)
for f in every:
    if islib(f) and f not in own and f not in keep: drop(f)
for w in WANTED: assert os.path.exists(os.path.join(root, "usr/bin", w)), w
os.makedirs(os.path.join(root, "etc/desktop"), exist_ok=True)
with open(os.path.join(root, "etc/desktop/trimmed"), "w") as f: f.write("\n".join(sorted(gone)) + "\n")
print(f"trimmed: {len(gone)} files, {size >> 20} MB")
