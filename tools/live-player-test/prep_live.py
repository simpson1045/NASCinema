"""Only in the test COPY: open the window off the desktop, 4K, never focused."""
from pathlib import Path
import re, shutil
A = Path(r"C:\Temp\nascinema-uitest\app")
assert "nascinema-uitest" in str(A)
shutil.copy(r"C:\Temp\nascinema-uitest\main_uitest.dart", A / "lib/main_uitest.dart")
m = A / "windows/runner/main.cpp"
t = m.read_text("utf-8")
t = t.replace("Point origin(10, 10)", "Point origin(9600, 9600)").replace("Size size(1280, 720)", "Size size(3072, 1728)")
m.write_text(t, "utf-8")
w = A / "windows/runner/win32_window.cpp"
t = w.read_text("utf-8")
i = t.index("HWND window = CreateWindow(")
print(t[i:i + 420])
t = t.replace("HWND window = CreateWindow(", "HWND window = CreateWindowEx(WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE,").replace("WS_OVERLAPPEDWINDOW", "WS_POPUP").replace("SW_SHOWNORMAL", "SW_SHOWNOACTIVATE")
w.write_text(t, "utf-8")
e = A / "lib/services/mpv/embed_window.dart"
t = e.read_text("utf-8")
i = t.index("void focusApp()")
print(t[i:i + 300])
t = t.replace("void focusApp() {", "void focusApp() {\n    return; // test copy\n    // ignore: dead_code", 1)
e.write_text(t, "utf-8")
